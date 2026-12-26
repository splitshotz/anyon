//! Anyon's manager: installs Mac apps, gives each one its own environment ("prefix") and starts it on the engine.
use anyhow::{anyhow, bail, Context, Result};
use serde::{Deserialize, Serialize};
use std::fs;
use std::os::unix::fs::PermissionsExt;
use std::path::{Component, Path, PathBuf};
use std::process::{Command, Stdio};

/// What the user's desktop session needs to pass to an app. Nothing else (tokens, keys, proxies) reaches it.
const ENV_ALLOWED: &[&str] = &[
    "HOME", "USER", "LOGNAME", "LANG", "LC_ALL", "LC_CTYPE", "TZ", "PATH", "DISPLAY", "WAYLAND_DISPLAY", "XAUTHORITY",
    "XDG_RUNTIME_DIR", "XDG_SESSION_TYPE", "XDG_CURRENT_DESKTOP", "DBUS_SESSION_BUS_ADDRESS", "PULSE_SERVER",
    "VK_DRIVER_FILES", "VK_ICD_FILENAMES", "MANGOHUD", "XMODIFIERS",
];

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
pub struct App {
    pub id: String,
    pub name: String,
    pub version: String,
    pub min_macos: String,
    /// Path of the bundle's executable, relative to the bundle.
    pub executable: PathBuf,
    pub bundle: String,
    pub archs: Vec<String>,
}

/// Per-app settings. Everything has a default, so a profile only lists what differs.
#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
#[serde(default)]
pub struct Profile {
    pub args: Vec<String>,
    pub env: std::collections::BTreeMap<String, String>,
    /// Report an NVIDIA card as the AMD kind Intel Macs shipped with. Chromium and others refuse Metal on NVIDIA.
    pub hide_nvidia: bool,
}
impl Default for Profile {
    fn default() -> Self {
        Profile { args: vec![], env: Default::default(), hide_nvidia: true }
    }
}

pub struct Anyon {
    pub home: PathBuf,
}

impl Anyon {
    pub fn open() -> Result<Self> {
        let home = match std::env::var_os("ANYON_HOME") {
            Some(h) => PathBuf::from(h),
            None => PathBuf::from(std::env::var_os("HOME").context("HOME is not set")?).join(".local/share/anyon"),
        };
        for d in ["apps", "prefixes", "tmp"] {
            fs::create_dir_all(home.join(d)).with_context(|| format!("cannot create {}", home.join(d).display()))?;
        }
        Ok(Anyon { home })
    }

    /// The engine: $ANYON_ENGINE, else engines/current, else the newest one installed.
    pub fn engine(&self) -> Result<PathBuf> {
        if let Some(e) = std::env::var_os("ANYON_ENGINE") {
            return Ok(e.into());
        }
        let dir = self.home.join("engines");
        let current = dir.join("current");
        if current.join("bin/darling").exists() {
            return Ok(fs::canonicalize(current)?);
        }
        let mut found: Vec<_> = fs::read_dir(&dir).into_iter().flatten().flatten().map(|e| e.path())
            .filter(|p| p.join("bin/darling").exists()).collect();
        found.sort();
        found.pop().ok_or_else(|| anyhow!("no engine is installed in {}", dir.display()))
    }

    fn app_dir(&self, id: &str) -> PathBuf { self.home.join("apps").join(id) }
    pub fn prefix(&self, id: &str) -> PathBuf { self.home.join("prefixes").join(id) }

    pub fn list(&self) -> Result<Vec<App>> {
        let mut apps: Vec<App> = fs::read_dir(self.home.join("apps"))?.flatten()
            .filter_map(|e| serde_json::from_slice(&fs::read(e.path().join("app.json")).ok()?).ok()).collect();
        apps.sort_by_key(|a| a.name.to_lowercase());
        Ok(apps)
    }

    /// Finds an installed app by id, name or file name (LÖVE is also "love"), ignoring case.
    pub fn find(&self, which: &str) -> Result<App> {
        let w = which.to_lowercase();
        self.list()?.into_iter().find(|a| {
            [a.id.as_str(), a.name.as_str(), a.bundle.trim_end_matches(".app")].iter().any(|n| n.to_lowercase() == w)
        })
            .ok_or_else(|| anyhow!("\"{which}\" is not installed"))
    }

    pub fn profile(&self, id: &str) -> Result<Profile> {
        match fs::read(self.app_dir(id).join("profile.json")) {
            Ok(b) => serde_json::from_slice(&b).context("this app's profile.json is not valid"),
            Err(_) => Ok(Profile::default()),
        }
    }

    /// Installs from a .dmg, a .zip or an .app folder. Installing again replaces the app and keeps its data.
    pub fn install(&self, source: &Path) -> Result<App> {
        let source = fs::canonicalize(source).with_context(|| format!("cannot open {}", source.display()))?;
        let tmp = TempDir::new(&self.home.join("tmp"))?;
        let bundle = if source.is_dir() {
            if source.extension().map_or(true, |e| e != "app") { bail!("{} is not a Mac app", source.display()) }
            source.clone()
        } else {
            unpack(&source, &tmp.0)?;
            find_bundle(&tmp.0, 4).ok_or_else(|| anyhow!("there is no Mac app inside {}", source.display()))?
        };
        let app = read_bundle(&bundle)?;
        let dir = self.app_dir(&app.id);
        fs::create_dir_all(&dir)?;
        let staged = tmp.0.join("staged");
        if source.is_dir() {
            // reflink where the file system can, so that a large app costs no space
            run(Command::new("cp").args(["-a", "--reflink=auto", "--"]).arg(&bundle).arg(&staged))?;
        } else {
            fs::rename(&bundle, &staged)?;
        }
        make_runnable(&staged, &app)?;
        let target = dir.join(&app.bundle);
        let old = tmp.0.join("old");
        if target.exists() { fs::rename(&target, &old)?; }
        if let Err(e) = fs::rename(&staged, &target) {
            if old.exists() { let _ = fs::rename(&old, &target); }
            return Err(e).context("cannot put the app in place");
        }
        fs::write(dir.join("app.json"), serde_json::to_vec_pretty(&app)?)?;
        Ok(app)
    }

    /// Removes the app. Its data (the prefix) goes too only when asked.
    pub fn remove(&self, app: &App, data_too: bool) -> Result<()> {
        let _ = self.engine_command(&app.id).and_then(|mut c| Ok(c.arg("shutdown").stdout(Stdio::null()).stderr(Stdio::null()).status()?));
        fs::remove_dir_all(self.app_dir(&app.id))?;
        let prefix = self.prefix(&app.id);
        if data_too {
            // The engine keeps a second folder next to the prefix, with a part that even its owner cannot open
            let mut work = prefix.clone().into_os_string();
            work.push(".workdir");
            for d in [prefix, PathBuf::from(work)] {
                if d.exists() {
                    run(Command::new("chmod").args(["-R", "u+rwX", "--"]).arg(&d))?;
                    fs::remove_dir_all(&d).context("cannot remove the app's data")?;
                }
            }
        }
        Ok(())
    }

    fn engine_command(&self, id: &str) -> Result<Command> {
        let mut c = Command::new(self.engine()?.join("bin/darling"));
        c.env_clear();
        c.envs(std::env::vars_os().filter(|(k, _)| k.to_str().map_or(false, |k| ENV_ALLOWED.contains(&k))));
        c.env("DARLING_ROOTLESS", "1").env("DPREFIX", self.prefix(id));
        Ok(c)
    }

    /// The command that starts an app in its own environment, which it prepares first.
    pub fn launch(&self, app: &App, extra: &[String]) -> Result<Command> {
        let profile = self.profile(&app.id)?;
        let prefix = self.prefix(&app.id);
        if !prefix.exists() {
            run(self.engine_command(&app.id)?.args(["prefix", "create"]).stdout(Stdio::null()))
                .context("cannot create the app's environment")?;
        }
        write_identity(&prefix, profile.hide_nvidia && has_nvidia())?;
        let mut c = self.engine_command(&app.id)?;
        c.envs(&profile.env).arg("exec").arg(self.app_dir(&app.id).join(&app.bundle).join(&app.executable));
        c.args(&profile.args).args(extra);
        Ok(c)
    }
}

/// Tells the engine's Metal which GPU to report (see GPUVendorID in our Metal layer).
fn write_identity(prefix: &Path, as_amd: bool) -> Result<()> {
    let file = prefix.join("Library/Preferences/org.darlinghq.platform.plist");
    let mut d = plist::Value::from_file(&file).ok().and_then(|v| v.into_dictionary()).unwrap_or_default();
    let before = d.clone();
    for k in ["GPUName", "GPUVendorID", "GPUDeviceID"] { d.remove(k); }
    if as_amd {
        // Radeon RX 6900 XT: supported by macOS on Intel Macs
        d.insert("GPUName".into(), "AMD Radeon RX 6900 XT".into());
        d.insert("GPUVendorID".into(), 0x1002i64.into());
        d.insert("GPUDeviceID".into(), 0x73bfi64.into());
    }
    if d != before {
        fs::create_dir_all(file.parent().unwrap())?;
        plist::Value::Dictionary(d).to_file_xml(&file).context("cannot write the GPU settings")?;
    }
    Ok(())
}

/// The driver's own directory: present exactly when an NVIDIA card is driven by NVIDIA's driver.
fn has_nvidia() -> bool { Path::new("/proc/driver/nvidia/gpus").exists() }

fn unpack(file: &Path, to: &Path) -> Result<()> {
    use std::io::Read;
    let mut magic = [0u8; 4];
    fs::File::open(file)?.read_exact(&mut magic).context("the file is too short to be an app")?;
    // 7z drops the symbolic links that Mac frameworks need when it unpacks a zip, so zips go to bsdtar
    if &magic[..2] == b"PK" {
        return run(Command::new("bsdtar").arg("-xf").arg(file).arg("-C").arg(to));
    }
    let mut out = std::ffi::OsString::from("-o");
    out.push(to);
    let r = Command::new("7z").args(["x", "-y", "-snld", "-sns-"]).arg(out).arg("--").arg(file)
        .stdin(Stdio::null()).stdout(Stdio::null()).stderr(Stdio::null()).status().context("7z is not installed")?;
    // 7z reports the "Applications" link in most disk images as an error, so the app itself decides
    if !r.success() && find_bundle(to, 4).is_none() { bail!("{} is not a Mac app or disk image", file.display()) }
    Ok(())
}

fn find_bundle(dir: &Path, depth: u32) -> Option<PathBuf> {
    let mut entries: Vec<_> = fs::read_dir(dir).ok()?.flatten().filter(|e| e.file_type().map_or(false, |t| t.is_dir()))
        .map(|e| e.path()).filter(|p| p.file_name().map_or(true, |n| n != "__MACOSX")).collect();
    entries.sort();
    entries.iter().find(|p| p.extension().map_or(false, |e| e == "app") && p.join("Contents/Info.plist").is_file()).cloned()
        .or_else(|| if depth == 0 { None } else {
            entries.iter().filter(|p| p.extension().map_or(true, |e| e != "app")).find_map(|p| find_bundle(p, depth - 1))
        })
}

fn read_bundle(bundle: &Path) -> Result<App> {
    let info = plist::Value::from_file(bundle.join("Contents/Info.plist")).context("the app's Info.plist cannot be read")?;
    let info = info.as_dictionary().context("the app's Info.plist is not valid")?;
    let get = |k: &str| info.get(k).and_then(|v| v.as_string()).filter(|s| !s.is_empty()).map(str::to_owned);
    let folder = bundle.file_name().and_then(|n| n.to_str()).context("the app's name is not valid text")?.to_owned();
    let stem = folder.trim_end_matches(".app").to_owned();
    let exe = get("CFBundleExecutable").unwrap_or_else(|| stem.clone());
    let id = get("CFBundleIdentifier").unwrap_or_else(|| stem.clone());
    // Both come from the app and become paths: they must stay single, ordinary names
    for part in [&exe, &id] {
        let mut c = Path::new(part).components();
        if !matches!((c.next(), c.next()), (Some(Component::Normal(_)), None)) { bail!("the app has an unsafe name: {part}") }
    }
    let executable = Path::new("Contents/MacOS").join(exe);
    let archs = macho_archs(&bundle.join(&executable)).context("the app's program cannot be read")?;
    Ok(App {
        id, archs, executable, bundle: folder,
        name: get("CFBundleDisplayName").or_else(|| get("CFBundleName")).unwrap_or(stem),
        version: get("CFBundleShortVersionString").or_else(|| get("CFBundleVersion")).unwrap_or_default(),
        min_macos: get("LSMinimumSystemVersion").unwrap_or_default(),
    })
}

/// The processor types a Mach-O program was built for.
fn macho_archs(file: &Path) -> Result<Vec<String>> {
    use std::io::Read;
    let mut b = vec![];
    fs::File::open(file)?.take(4096).read_to_end(&mut b)?;
    let word = |o: usize, big: bool| b.get(o..o + 4).map(|x| { let x = x.try_into().unwrap(); if big { u32::from_be_bytes(x) } else { u32::from_le_bytes(x) } });
    let name = |c: u32| match c { 0x0100_0007 => "x86_64".into(), 0x0100_000c => "arm64".into(), 7 => "i386".into(), 18 => "ppc".into(), n => format!("unknown-{n:#x}") };
    let fat = word(0, true);
    if fat == Some(0xcafe_babe) || fat == Some(0xcafe_babf) {
        let (count, step) = (word(4, true).unwrap_or(0).min(32) as usize, if fat == Some(0xcafe_babe) { 20 } else { 32 });
        return Ok((0..count).filter_map(|i| word(8 + i * step, true)).map(name).collect());
    }
    match word(0, false) {
        Some(0xfeed_facf) | Some(0xfeed_face) => Ok(vec![name(word(4, false).context("truncated program")?)]),
        _ => bail!("{} is not a Mac program", file.display()),
    }
}

/// Disk images lose the "executable" permission when unpacked, so give it back to every Mach-O program.
fn make_runnable(bundle: &Path, app: &App) -> Result<()> {
    run(Command::new("chmod").args(["-R", "u+rwX", "--"]).arg(bundle))?;
    fn walk(d: &Path) -> Result<()> {
        for e in fs::read_dir(d)?.flatten() {
            let t = e.file_type()?;
            if t.is_dir() { walk(&e.path())? } else if t.is_file() && macho_archs(&e.path()).is_ok() {
                let m = e.metadata()?.permissions().mode();
                if m & 0o100 == 0 { fs::set_permissions(e.path(), fs::Permissions::from_mode(m | 0o755))? }
            }
        }
        Ok(())
    }
    walk(bundle)?;
    let exe = bundle.join(&app.executable);
    fs::set_permissions(&exe, fs::Permissions::from_mode(0o755)).with_context(|| format!("cannot prepare {}", exe.display()))
}

fn run(c: &mut Command) -> Result<()> {
    let name = c.get_program().to_string_lossy().into_owned();
    let out = c.stdin(Stdio::null()).stderr(Stdio::piped()).spawn().with_context(|| format!("cannot start {name}"))?.wait_with_output()?;
    if !out.status.success() { bail!("{name} failed: {}", String::from_utf8_lossy(&out.stderr).trim()) }
    Ok(())
}

struct TempDir(PathBuf);
impl TempDir {
    fn new(parent: &Path) -> Result<Self> {
        let n = std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH)?.as_nanos();
        let p = parent.join(format!("{}-{n}", std::process::id()));
        fs::create_dir(&p)?;
        Ok(TempDir(p))
    }
}
impl Drop for TempDir {
    fn drop(&mut self) { let _ = fs::remove_dir_all(&self.0); }
}

#[cfg(test)]
mod tests {
    use super::*;
    fn bundle(root: &Path, id: &str, exe: &str) -> PathBuf {
        let b = root.join("Demo.app");
        fs::create_dir_all(b.join("Contents/MacOS")).unwrap();
        let mut d = plist::Dictionary::new();
        for (k, v) in [("CFBundleIdentifier", id), ("CFBundleExecutable", exe), ("CFBundleName", "Demo"), ("CFBundleShortVersionString", "1.2")] { d.insert(k.into(), v.into()); }
        plist::Value::Dictionary(d).to_file_xml(b.join("Contents/Info.plist")).unwrap();
        fs::write(b.join("Contents/MacOS/demo"), [0xcf, 0xfa, 0xed, 0xfe, 7, 0, 0, 1]).unwrap();
        b
    }
    fn anyon() -> (TempDir, Anyon) {
        let t = TempDir::new(&std::env::temp_dir()).unwrap();
        let a = Anyon { home: t.0.join("home") };
        for d in ["apps", "prefixes", "tmp"] { fs::create_dir_all(a.home.join(d)).unwrap(); }
        (t, a)
    }
    #[test]
    fn installs_lists_and_removes_keeping_data() {
        let (t, a) = anyon();
        let app = a.install(&bundle(&t.0, "org.example.demo", "demo")).unwrap();
        assert_eq!((app.name.as_str(), app.version.as_str(), app.archs.clone()), ("Demo", "1.2", vec!["x86_64".to_string()]));
        a.install(&t.0.join("Demo.app")).unwrap(); // again: replaces
        assert_eq!(a.list().unwrap(), vec![app.clone()]);
        for n in ["demo", "ORG.example.demo", "Demo"] { assert_eq!(a.find(n).unwrap(), app); }
        fs::create_dir_all(a.prefix(&app.id)).unwrap();
        a.remove(&app, false).unwrap();
        assert!(a.list().unwrap().is_empty() && a.prefix(&app.id).exists());
        assert_eq!(fs::read_dir(a.home.join("tmp")).unwrap().count(), 0);

        let app = a.install(&t.0.join("Demo.app")).unwrap();
        let locked = a.home.join("prefixes/org.example.demo.workdir/work");
        fs::create_dir_all(&locked).unwrap();
        fs::set_permissions(&locked, fs::Permissions::from_mode(0)).unwrap();
        a.remove(&app, true).unwrap();
        assert_eq!(fs::read_dir(a.home.join("prefixes")).unwrap().count(), 0);
    }
    #[test]
    fn refuses_names_that_escape_the_library() {
        let (t, a) = anyon();
        for (id, exe) in [("../../evil", "demo"), ("ok", "../../../bin/sh"), ("/abs", "demo"), ("..", "demo")] {
            assert!(a.install(&bundle(&t.0, id, exe)).is_err(), "{id} {exe}");
        }
        assert!(a.list().unwrap().is_empty());
    }
    #[test]
    fn gpu_identity_is_reversible_and_keeps_other_settings() {
        let (t, _) = anyon();
        let f = t.0.join("Library/Preferences/org.darlinghq.platform.plist");
        fs::create_dir_all(f.parent().unwrap()).unwrap();
        let mut d = plist::Dictionary::new(); d.insert("PreferredGPU".into(), "1".into());
        plist::Value::Dictionary(d.clone()).to_file_xml(&f).unwrap();
        write_identity(&t.0, true).unwrap();
        let v = plist::Value::from_file(&f).unwrap().into_dictionary().unwrap();
        assert_eq!(v.get("GPUVendorID").unwrap().as_signed_integer(), Some(0x1002));
        write_identity(&t.0, false).unwrap();
        assert_eq!(plist::Value::from_file(&f).unwrap().into_dictionary().unwrap(), d);
    }
}
