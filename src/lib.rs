//! Anyon's manager: installs Mac apps, gives each one its own environment ("prefix") and starts it on the engine.
mod desktop;
mod icon;
mod lock;
mod mime;
pub mod session;

use anyhow::{anyhow, bail, Context, Result};
use lock::Lock;
use serde::{Deserialize, Serialize};
use session::Phase;
use std::fs;
use std::os::unix::fs::PermissionsExt;
use std::path::{Component, Path, PathBuf};
use std::process::{Command, Stdio};

// darlingserver/src/server.cpp binds this pathname directly in Linux's sockaddr_un.
const MAX_PREFIX: usize = 107 - "/.darlingserver.sock".len();

/// What the user's desktop session needs to pass to an app. Nothing else (tokens, keys, proxies) reaches it.
const ENV_ALLOWED: &[&str] = &[
    "HOME", "USER", "LOGNAME", "LANG", "LC_ALL", "LC_CTYPE", "TZ", "PATH", "DISPLAY", "WAYLAND_DISPLAY", "XAUTHORITY",
    "XDG_RUNTIME_DIR", "XDG_CONFIG_HOME", "XDG_SESSION_TYPE", "XDG_CURRENT_DESKTOP", "DBUS_SESSION_BUS_ADDRESS", "PULSE_SERVER",
    "PIPEWIRE_REMOTE", "PIPEWIRE_RUNTIME_DIR",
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

impl App {
    /// Why this PC cannot run the app at all, if it cannot.
    pub fn problem(&self) -> Option<String> {
        if self.archs.iter().any(|a| a == "x86_64") { return None }
        Some(if self.archs.iter().any(|a| a == "arm64") {
            format!("{} is made only for Macs with Apple silicon, and Anyon can't run those yet. If its website also offers an Intel or Universal version, add that one.", self.name)
        } else {
            format!("{} is made for very old Macs, and Anyon can't run those. Look for a newer version.", self.name)
        })
    }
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
    /// The XDG data folder whose app menu lists the installed apps.
    pub menu: Option<PathBuf>,
    /// The engine to use, when it is not one of those in `home`.
    pub engine: Option<PathBuf>,
}

/// Everything the window shows about one app.
#[derive(Debug, Clone, Serialize, PartialEq)]
pub struct AppState {
    #[serde(flatten)]
    pub app: App,
    pub icon: Option<PathBuf>,
    pub problem: Option<String>,
    pub phase: Phase,
    /// It has been running for a while without a window. Menu-bar apps do that, and so do apps that hang.
    pub no_window: bool,
    pub failure: Option<session::Failure>,
    /// Parts of macOS it was missing the last time it ran
    pub missing: Vec<String>,
    pub args: String,
    pub hide_nvidia: bool,
}

#[derive(Debug, Clone, Serialize, PartialEq)]
pub struct State {
    pub apps: Vec<AppState>,
    pub engine: bool,
    /// The file with the font that Mac apps get as the system font, for the window
    pub font: Option<PathBuf>,
    pub nvidia: bool,
}

/// The first, plainest line of an error. The rest belongs under "details".
pub fn plain_error(e: &anyhow::Error) -> String {
    let all = format!("{e:#}");
    if all.contains("No space left on device") || all.contains("ENOSPC") { return "The disk is full. Free some space and try again.".into() }
    let mut s = e.to_string();
    // a file's name keeps its own spelling
    if let Some(f) = s.get(..1).filter(|_| !s.split(' ').next().unwrap_or("").contains('.')) { s = f.to_uppercase() + &s[1..]; }
    if !s.ends_with(['.', '!', '?']) { s.push('.') }
    s
}

impl Anyon {
    pub fn open() -> Result<Self> {
        let var = |k: &str| std::env::var_os(k).filter(|v| !v.is_empty()).map(PathBuf::from);
        let user = var("HOME").context("HOME is not set")?.join(".local/share");
        // A library somewhere else is a separate one, for tests: it must not reach the user's real app menu
        let menu = var("ANYON_DESKTOP_DIR").or_else(|| Some(var("ANYON_HOME")?.join("desktop")))
            .or_else(|| var("XDG_DATA_HOME").filter(|p| p.is_absolute())).unwrap_or_else(|| user.clone());
        Self::at(var("ANYON_HOME").unwrap_or_else(|| user.join("anyon")), Some(menu), var("ANYON_ENGINE"))
    }

    fn at(home: PathBuf, menu: Option<PathBuf>, engine: Option<PathBuf>) -> Result<Self> {
        // The engine can start in a different directory from the manager.
        let home = std::path::absolute(home)?;
        let engine = engine.map(std::path::absolute).transpose()?;
        for d in ["apps", "prefixes", "tmp", "run", "logs"] {
            fs::create_dir_all(home.join(d)).with_context(|| format!("cannot create {}", home.join(d).display()))?;
        }
        Ok(Anyon { home, menu, engine })
    }

    /// The engine: $ANYON_ENGINE, else engines/current, else the newest one installed.
    pub fn engine(&self) -> Result<PathBuf> {
        if let Some(e) = &self.engine { return Ok(e.clone()) }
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
    /// Keep existing prefix names, including the old cutoff for shellspawn (now reached through a directory fd).
    pub fn prefix(&self, id: &str) -> PathBuf {
        let dir = self.home.join("prefixes");
        let full = dir.join(id);
        if full.as_os_str().len() + "/var/run/shellspawn.sock".len() <= 107 { return full }
        // Shorten only the readable part. In a deep library even the separator may not fit.
        let room = MAX_PREFIX.saturating_sub(dir.as_os_str().len() + 1);
        let hash = format!("{:016x}", checksum(id));
        if room <= hash.len() {
            // Keep bare ids shorter than the hash so they can't be mistaken for one.
            return if id.len() < hash.len() { full } else { dir.join(hash) }
        }
        let keep = 6.min(room - hash.len() - 1);
        let start: String = id.chars().filter(char::is_ascii_alphanumeric).take(keep).collect();
        dir.join(format!("{start}-{hash}"))
    }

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

    pub fn set_profile(&self, id: &str, p: &Profile) -> Result<()> {
        let (file, new) = (self.app_dir(id).join("profile.json"), self.app_dir(id).join("profile.json.new"));
        fs::write(&new, serde_json::to_vec_pretty(p)?).context("cannot save the settings")?;
        Ok(fs::rename(new, file)?)
    }

    pub fn state(&self) -> Result<State> {
        let now = std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH)?.as_secs();
        let apps = self.list()?.into_iter().map(|app| {
            let (s, p) = (self.session(&app.id), self.profile(&app.id).unwrap_or_default());
            AppState {
                icon: self.icon(&app), problem: app.problem(), phase: s.phase, failure: s.failure, missing: s.missing,
                no_window: s.phase == Phase::Starting && now.saturating_sub(s.since) >= 30,
                args: join_args(&p.args), hide_nvidia: p.hide_nvidia, app,
            }
        }).collect();
        let engine = self.engine().ok().filter(|e| e.join("bin/darling").exists());
        let font = engine.as_ref().map(|e| e.join("libexec/darling/usr/share/darling/fonts/Inter/InterVariable.ttf")).filter(|f| f.exists());
        Ok(State { apps, engine: engine.is_some(), font, nvidia: has_nvidia() })
    }

    /// The app's icon as a PNG, taken out of the bundle once. An empty file remembers that there is none.
    pub fn icon(&self, app: &App) -> Option<PathBuf> {
        let file = self.app_dir(&app.id).join("icon.png");
        if !file.exists() {
            let _ = fs::write(&file, icon::from_bundle(&self.app_dir(&app.id).join(&app.bundle)).unwrap_or_default());
        }
        fs::metadata(&file).is_ok_and(|m| m.len() > 0).then_some(file)
    }

    /// Writes every app's entry in the app menu again, for example after Anyon itself has moved.
    pub fn refresh_menu(&self) -> Result<()> {
        for a in self.list()? { self.add_to_menu(&a)? }
        Ok(())
    }

    /// Takes every app out of the app menu, for when Anyon is uninstalled. The apps stay.
    pub fn clear_menu(&self) -> Result<()> {
        if let Some(m) = &self.menu { for a in self.list()? { desktop::remove(m, &a.id) } }
        Ok(())
    }

    fn add_to_menu(&self, app: &App) -> Result<()> {
        let Some(menu) = &self.menu else { return Ok(()) };
        if app.problem().is_some() { desktop::remove(menu, &app.id); return Ok(()) }
        let png = self.icon(app).and_then(|f| fs::read(f).ok());
        desktop::add(menu, app, &self.app_dir(&app.id).join(&app.bundle), png.as_deref(), &std::env::current_exe()?)
    }

    /// Installs from a .dmg, a .zip or an .app folder. Installing again replaces the app and keeps its data.
    pub fn install(&self, source: &Path) -> Result<App> { self.install_with(source, &|_| ()) }

    /// The same, saying in a word or two what is happening.
    pub fn install_with(&self, source: &Path, step: &dyn Fn(&str)) -> Result<App> {
        let source = fs::canonicalize(source).with_context(|| format!("{} can't be opened", file_name(source)))?;
        let waiting = self.home.join("install.lock");
        let _one = match Lock::try_new(&waiting)? {
            Some(l) => l,
            None => { step("Waiting for another app to finish installing"); Lock::wait(&waiting)? }
        };
        self.sweep();
        step("Unpacking");
        let tmp = TempDir::new(&self.home.join("tmp"))?;
        let bundle = if source.is_dir() {
            if source.extension().map_or(true, |e| e != "app") { bail!("{} is not a Mac app. Anyon opens .dmg, .zip and .app files.", file_name(&source)) }
            source.clone()
        } else {
            unpack(&source, &tmp.0)?;
            find_bundle(&tmp.0, 4).ok_or_else(|| if holds_pkg(&tmp.0, 3) {
                anyhow!("{} holds an installer (.pkg), not an app. Anyon can't use those yet.", file_name(&source))
            } else {
                anyhow!("There is no Mac app inside {}.", file_name(&source))
            })?
        };
        let app = read_bundle(&bundle)?;
        step(&format!("Installing {}", app.name));
        let Some(_closed) = Lock::try_new(&self.run_lock(&app.id))? else { bail!("{} is open. Close it, then add it again.", app.name) };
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
        let _ = fs::remove_file(dir.join("icon.png"));
        self.forget_runs(&app.id);
        // The app works without its menu entry
        if let Err(e) = self.add_to_menu(&app) { eprintln!("anyon: cannot add {} to the app menu: {e:#}", app.name) }
        Ok(app)
    }

    /// Clears what a cancelled install left behind, unless another is running (which does the same when it starts).
    pub fn tidy(&self) -> Result<()> {
        if let Some(_one) = Lock::try_new(&self.home.join("install.lock"))? { self.sweep() }
        Ok(())
    }

    /// Clears what an interrupted install left behind. Call it only while holding the install lock.
    fn sweep(&self) {
        for e in fs::read_dir(self.home.join("tmp")).into_iter().flatten().flatten() {
            let name = e.file_name();
            let owner = name.to_str().and_then(|n| n.split('-').next()?.parse::<u32>().ok());
            if owner.is_some_and(|p| p != std::process::id() && !Path::new(&format!("/proc/{p}")).exists()) {
                let _ = Command::new("chmod").args(["-R", "u+rwX", "--"]).arg(e.path()).status();
                let _ = fs::remove_dir_all(e.path());
            }
        }
    }

    /// Removes the app. Its data (the prefix) goes too only when asked.
    pub fn remove(&self, app: &App, data_too: bool) -> Result<()> {
        self.stop(app)?;
        let Some(_closed) = Lock::try_new(&self.run_lock(&app.id))? else { bail!("{} is open. Close it first.", app.name) };
        fs::remove_dir_all(self.app_dir(&app.id)).context("The app's files can't be removed")?;
        if let Some(m) = &self.menu { desktop::remove(m, &app.id) }
        self.forget_runs(&app.id);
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
        let prefix = self.prefix(id);
        if prefix.as_os_str().len() > MAX_PREFIX {
            bail!("The path to the app's environment is too long. Use a shorter path for the Anyon library.")
        }
        let mut c = Command::new(self.engine()?.join("bin/darling"));
        c.env_clear();
        c.envs(std::env::vars_os().filter(|(k, _)| k.to_str().map_or(false, |k| ENV_ALLOWED.contains(&k))));
        c.env("DARLING_ROOTLESS", "1").env("DPREFIX", prefix);
        Ok(c)
    }

    /// The command that starts an app in its own environment, which it prepares first.
    /// `extra` are arguments for the program, `items` files and links for it to open.
    pub fn launch(&self, app: &App, extra: &[String], items: &[String]) -> Result<Command> {
        let profile = self.profile(&app.id)?;
        let prefix = self.prefix(&app.id);
        if !prefix.exists() {
            run(self.engine_command(&app.id)?.args(["prefix", "create"]).stdout(Stdio::null()))
                .context("cannot create the app's environment")?;
        }
        write_identity(&prefix, profile.hide_nvidia && has_nvidia())?;
        follow_theme(&prefix, desktop_is_dark())?;
        let bundle = self.app_dir(&app.id).join(&app.bundle);
        let mut c = self.engine_command(&app.id)?;
        // The app finds itself in /Applications, as on a Mac: apps that run from anywhere else ask to be moved there.
        c.env("DARLING_APPLICATION", &bundle);
        // Its notifications carry the app's icon and belong to its menu entry.
        c.env("DARLING_DESKTOP_ENTRY", desktop::stem(&app.id));
        if let Some(icon) = self.icon(app) { c.env("DARLING_DESKTOP_ICON", icon); }
        let program = bundle.join(&app.executable);
        // Darling passes its working directory to the guest. A plain launch can
        // load data beside the program. Raw arguments may name caller-relative files.
        if extra.is_empty() && profile.args.is_empty() {
            c.current_dir(program.parent().context("the app has no program directory")?);
        }
        c.envs(&profile.env).arg("exec").arg(program);
        c.args(&profile.args).args(extra);
        // The engine hands them over the way a Mac does, not as arguments, which many apps ignore.
        if !items.is_empty() { c.env("DARLING_OPEN", items.join("\n")); }
        // For development: a library to load into the app (tools/viewtree.sh)
        if let Some(library) = std::env::var_os("ANYON_INSERT_LIBRARY") {
            c.env("DYLD_INSERT_LIBRARIES", library);
        }
        Ok(c)
    }
}

/// FNV-1a: the same in every version, as it names files on disk.
fn checksum(s: &str) -> u64 { s.bytes().fold(0xcbf29ce484222325, |h, b| (h ^ b as u64).wrapping_mul(0x100000001b3)) }

fn file_name(p: &Path) -> String { p.file_name().unwrap_or(p.as_os_str()).to_string_lossy().into_owned() }

/// Arguments as one line of text, the way they are typed in a terminal, and back.
pub fn join_args(args: &[String]) -> String {
    shlex::try_join(args.iter().map(String::as_str)).unwrap_or_default()
}
pub fn split_args(line: &str) -> Result<Vec<String>> {
    shlex::split(line).context("A quotation mark is missing in the launch options.")
}

/// Whether the desktop is set to a dark theme, as the desktop portal says. No answer is light, like a new Mac.
fn desktop_is_dark() -> bool {
    let ask = |method: &str| {
        let out = Command::new("busctl").args(["--user", "--timeout=2", "--json=short", "call", "org.freedesktop.portal.Desktop",
            "/org/freedesktop/portal/desktop", "org.freedesktop.portal.Settings", method, "ss", "org.freedesktop.appearance", "color-scheme"])
            .stdin(Stdio::null()).stderr(Stdio::null()).output().ok().filter(|o| o.status.success())?;
        number_in(&serde_json::from_slice(&out.stdout).ok()?)
    };
    ask("ReadOne").or_else(|| ask("Read")) == Some(1) // Read is the older name and wraps its answer twice
}

fn number_in(v: &serde_json::Value) -> Option<i64> {
    match v {
        serde_json::Value::Number(n) => n.as_i64(),
        serde_json::Value::Array(a) => a.iter().find_map(number_in),
        serde_json::Value::Object(o) => o.get("data").and_then(number_in),
        _ => None,
    }
}

/// Dark mode for the app's environment, as the desktop has it now.
fn follow_theme(prefix: &Path, dark: bool) -> Result<()> {
    let Some(user) = std::env::var_os("USER") else { return Ok(()) };
    let file = prefix.join("Users").join(user).join("Library/Preferences/.GlobalPreferences.plist");
    let mut d = plist::Value::from_file(&file).ok().and_then(|v| v.into_dictionary()).unwrap_or_default();
    if d.get("AppleInterfaceStyle").is_some() == dark { return Ok(()) }
    if dark { d.insert("AppleInterfaceStyle".into(), "Dark".into()); } else { d.remove("AppleInterfaceStyle"); }
    fs::create_dir_all(file.parent().unwrap())?;
    plist::Value::Dictionary(d).to_file_binary(&file).context("cannot write the theme setting")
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

/// A program we unpack with: the download brings its own in ../tools, a build from source uses the system's.
fn helper(name: &str) -> PathBuf { std::env::current_exe().ok().and_then(|e| helper_beside(&e, name)).unwrap_or_else(|| name.into()) }
fn helper_beside(exe: &Path, name: &str) -> Option<PathBuf> {
    Some(exe.parent()?.parent()?.join("tools").join(name)).filter(|p| p.is_file())
}

fn unpack(file: &Path, to: &Path) -> Result<()> {
    use std::io::Read;
    let mut magic = [0u8; 4];
    fs::File::open(file)?.read_exact(&mut magic).context("the file is too short to be an app")?;
    // 7z drops the symbolic links that Mac frameworks need when it unpacks a zip, so zips go to bsdtar
    if &magic[..2] == b"PK" {
        return run(Command::new(helper("bsdtar")).arg("-xf").arg(file).arg("-C").arg(to)).context("This .zip file can't be opened. It may be damaged or only partly downloaded.");
    }
    let mut out = std::ffi::OsString::from("-o");
    out.push(to);
    let r = dies_with_us(Command::new(helper("7z")).args(["x", "-y", "-snld", "-sns-"]).arg(out).arg("--").arg(file))
        .stdin(Stdio::null()).stdout(Stdio::null()).stderr(Stdio::null()).status().context("7z is not installed")?;
    // 7z reports the "Applications" link in most disk images as an error, so the app itself decides
    if !r.success() && find_bundle(to, 4).is_none() && !holds_pkg(to, 3) {
        bail!("{} can't be opened. It is not a Mac app or disk image, or it is damaged.", file_name(file))
    }
    Ok(())
}

fn holds_pkg(dir: &Path, depth: u32) -> bool {
    fs::read_dir(dir).into_iter().flatten().flatten().any(|e| {
        let p = e.path();
        p.extension().is_some_and(|x| x == "pkg" || x == "mpkg")
            || depth > 0 && e.file_type().is_ok_and(|t| t.is_dir()) && holds_pkg(&p, depth - 1)
    })
}

/// Unpacking stops at once when Anyon does, so cancelling leaves nothing running.
fn dies_with_us(c: &mut Command) -> &mut Command {
    use std::os::unix::process::CommandExt;
    unsafe { c.pre_exec(|| { libc::prctl(libc::PR_SET_PDEATHSIG, libc::SIGKILL); Ok(()) }) }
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
        if !matches!((c.next(), c.next()), (Some(Component::Normal(_)), None)) || part.starts_with('-') || part.contains(char::is_control) { bail!("the app has an unsafe name: {part}") }
    }
    let executable = Path::new("Contents/MacOS").join(exe);
    let archs = bundle_archs(bundle, &executable).context("the app's program cannot be read")?;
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

/// Whether the file begins with a Unix `#!` interpreter line (a launcher script).
fn is_script(file: &Path) -> bool {
    use std::io::Read;
    let mut b = [0u8; 256];
    let Ok(mut f) = fs::File::open(file) else { return false };
    let Ok(n) = f.read(&mut b) else { return false };
    let line = b[..n].split(|c| *c == b'\n').next().unwrap_or(&[]);
    line.starts_with(b"#!") && !line.contains(&0)
        && std::str::from_utf8(&line[2..]).is_ok_and(|s| !s.trim().is_empty())
}

/// The processor types a bundle's program supports. When CFBundleExecutable is a `#!` launcher
/// script (which sets up the environment or working directory and runs a sibling binary), inspect
/// the Mach-O executables beside it in Contents/MacOS.
fn bundle_archs(bundle: &Path, executable: &Path) -> Result<Vec<String>> {
    let path = bundle.join(executable);
    match macho_archs(&path) {
        Ok(archs) => Ok(archs),
        Err(_) if is_script(&path) => {
            let mut archs = vec![];
            let dir = path.parent().unwrap_or(bundle);
            let mut entries: Vec<_> = fs::read_dir(dir).into_iter().flatten().flatten().map(|e| e.path()).collect();
            entries.sort();
            for p in entries {
                if p == path || !p.is_file() || matches!(p.extension().and_then(|x| x.to_str()), Some("dylib" | "so")) {
                    continue;
                }
                if let Ok(found) = macho_archs(&p) {
                    for a in found {
                        if !archs.contains(&a) { archs.push(a); }
                    }
                }
            }
            if archs.is_empty() { archs.push("x86_64".into()); }
            Ok(archs)
        }
        Err(e) => Err(e),
    }
}

/// Disk images lose the "executable" permission when unpacked, so give it back to every Mach-O program and script.
fn make_runnable(bundle: &Path, app: &App) -> Result<()> {
    run(Command::new("chmod").args(["-R", "u+rwX", "--"]).arg(bundle))?;
    fn walk(d: &Path) -> Result<()> {
        for e in fs::read_dir(d)?.flatten() {
            let t = e.file_type()?;
            if t.is_dir() { walk(&e.path())? } else if t.is_file() && (macho_archs(&e.path()).is_ok() || is_script(&e.path())) {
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
    let out = dies_with_us(c).stdin(Stdio::null()).stderr(Stdio::piped()).spawn().with_context(|| format!("cannot start {name}"))?.wait_with_output()?;
    if !out.status.success() { bail!("{name} failed: {}", String::from_utf8_lossy(&out.stderr).trim()) }
    Ok(())
}

pub(crate) struct TempDir(PathBuf);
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
    pub fn bundle(root: &Path, id: &str, exe: &str) -> PathBuf {
        let b = root.join("Demo.app");
        fs::create_dir_all(b.join("Contents/MacOS")).unwrap();
        let mut d = plist::Dictionary::new();
        for (k, v) in [("CFBundleIdentifier", id), ("CFBundleExecutable", exe), ("CFBundleName", "Demo"), ("CFBundleShortVersionString", "1.2")] { d.insert(k.into(), v.into()); }
        plist::Value::Dictionary(d).to_file_xml(b.join("Contents/Info.plist")).unwrap();
        fs::write(b.join("Contents/MacOS/demo"), [0xcf, 0xfa, 0xed, 0xfe, 7, 0, 0, 1]).unwrap();
        b
    }
    pub fn anyon() -> (TempDir, Anyon) {
        let t = TempDir::new(&std::env::temp_dir()).unwrap();
        let a = Anyon::at(t.0.join("home"), Some(t.0.join("menu")), Some("/nonexistent".into())).unwrap();
        (t, a)
    }
    #[test]
    fn unpacks_with_the_programs_of_the_download() {
        let t = TempDir::new(&std::env::temp_dir()).unwrap();
        let exe = t.0.join("bin/anyon");
        assert_eq!(helper_beside(&exe, "7z"), None);
        fs::create_dir_all(t.0.join("tools")).unwrap();
        fs::write(t.0.join("tools/7z"), "").unwrap();
        assert_eq!(helper_beside(&exe, "7z"), Some(t.0.join("tools/7z")));
        assert_eq!(helper_beside(&exe, "bsdtar"), None);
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
        for (id, exe) in [("../../evil", "demo"), ("ok", "../../../bin/sh"), ("/abs", "demo"), ("..", "demo"), ("-x", "demo"), ("a\nb", "demo")] {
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
    #[test]
    fn menu_entry_and_icon_come_and_go_with_the_app() {
        let (t, a) = anyon();
        let b = bundle(&t.0, "org.example.demo", "demo");
        fs::create_dir_all(b.join("Contents/Resources")).unwrap();
        fs::write(b.join("Contents/Resources/AppIcon.icns"), icon::tests::icns_of(&[(b"ic08", icon::tests::png(256))])).unwrap();
        let app = a.install(&b).unwrap();
        let (entry, png) = (t.0.join("menu/applications/anyon-org.example.demo.desktop"), t.0.join("menu/icons/hicolor/256x256/apps/anyon-org.example.demo.png"));
        let text = fs::read_to_string(&entry).unwrap();
        assert!(text.contains("\nName=Demo\n") && text.contains("\nIcon=anyon-org.example.demo\n") && text.contains(" run --from-menu \"org.example.demo\" %U\n"), "{text}");
        assert!(png.exists() && a.state().unwrap().apps[0].icon.is_some());
        a.remove(&app, false).unwrap();
        assert!(!entry.exists() && !png.exists());
    }
    #[test]
    fn apple_silicon_only_apps_are_named_as_such_and_kept_out_of_the_menu() {
        let (t, a) = anyon();
        let b = bundle(&t.0, "org.example.demo", "demo");
        fs::write(b.join("Contents/MacOS/demo"), [0xcf, 0xfa, 0xed, 0xfe, 0x0c, 0, 0, 1]).unwrap();
        let app = a.install(&b).unwrap();
        assert!(app.problem().unwrap().contains("Apple silicon"));
        assert!(!t.0.join("menu/applications").exists());
        assert!(a.run(&app, &[], &[], true).unwrap_err().to_string().contains("Apple silicon"));
    }
    #[test]
    fn a_second_install_waits_for_the_first() {
        let (t, a) = anyon();
        let b = bundle(&t.0, "org.example.demo", "demo");
        let first = Lock::wait(&a.home.join("install.lock")).unwrap();
        let steps = std::sync::Mutex::new(vec![]);
        std::thread::scope(|s| {
            let second = s.spawn(|| a.install_with(&b, &|m| steps.lock().unwrap().push(m.to_owned())));
            std::thread::sleep(std::time::Duration::from_millis(300));
            assert!(!second.is_finished() && a.list().unwrap().is_empty());
            drop(first);
            second.join().unwrap().unwrap();
        });
        assert!(steps.lock().unwrap()[0].starts_with("Waiting"));
        assert_eq!(a.list().unwrap().len(), 1);
    }
    #[test]
    fn long_ids_still_fit_the_engines_socket_paths() {
        let a = Anyon { home: "/home/someone/.local/share/anyon".into(), menu: None, engine: None };
        assert!(a.prefix("org.example.demo").ends_with("org.example.demo"));
        let (x, y) = (a.prefix(&format!("com.{}.one", "x".repeat(90))), a.prefix(&format!("com.{}.two", "x".repeat(90))));
        assert!(x != y && x.as_os_str().len() + 24 <= 107, "{x:?}");
    }
    #[test]
    fn deep_libraries_leave_room_for_the_server_socket() {
        let (_t, mut a) = anyon();
        let id = "org.example.long.application";
        let base = Path::new("/café");
        let used = base.join("prefixes/x/.darlingserver.sock").as_os_str().len();
        for room in (16..=23).rev() {
            a.home = base.join("x".repeat(107 - used - room));
            let p = a.prefix(id);
            assert_ne!(p, a.prefix("org.example.other"));
            let hash = format!("{:016x}", checksum(id));
            assert!(p.file_name().unwrap().to_str().unwrap().ends_with(&hash));
            if room == 23 { assert!(p.ends_with(format!("orgexa-{hash}"))); }
            if room == 16 {
                assert_ne!(p, a.prefix(&hash));
                assert!(a.prefix("org.example.app").ends_with("org.example.app"));
            }
            let socket = p.join(".darlingserver.sock");
            assert_eq!(socket.as_os_str().len(), 107);
            std::os::unix::net::SocketAddr::from_pathname(&socket).unwrap_or_else(|e| panic!("{socket:?}: {e}"));
        }
    }
    #[test]
    fn an_impossibly_long_library_path_is_reported_before_launch() {
        let (t, mut a) = anyon();
        a.home = t.0.join("x".repeat(85));
        let error = a.engine_command("org.example.demo").err().expect("path too long");
        assert!(plain_error(&error).contains("shorter"), "{error}");
    }
    #[test]
    fn leftovers_of_a_killed_install_are_cleared() {
        let (_t, a) = anyon();
        let (dead, alive) = (a.home.join("tmp/4194999-1"), a.home.join("tmp/1-1"));
        for d in [&dead, &alive] { fs::create_dir(d).unwrap(); }
        a.tidy().unwrap();
        assert!(!dead.exists() && alive.exists());
    }
    #[test]
    fn says_plainly_why_a_file_is_no_app() {
        let (t, a) = anyon();
        let e = |name: &str, data: &[u8]| { let f = t.0.join(name); fs::write(&f, data).unwrap(); plain_error(&a.install(&f).unwrap_err()) };
        assert!(e("notes.txt", b"just some text").starts_with("notes.txt can't be opened."), "{}", e("notes.txt", b"just some text"));
        assert!(e("broken.zip", b"PK\x03\x04garbage").contains("damaged"));
        assert!(e("empty.dmg", b"").contains("too short"));
        assert_eq!(fs::read_dir(a.home.join("tmp")).unwrap().count(), 0);
    }
    #[test]
    fn launch_options_survive_quoting() {
        let args = vec!["--a b".to_string(), "c'd".into(), "".into()];
        assert_eq!(split_args(&join_args(&args)).unwrap(), args);
        assert!(split_args("\"open").is_err());
        let (t, a) = anyon();
        let app = a.install(&bundle(&t.0, "org.example.demo", "demo")).unwrap();
        let p = Profile { args, hide_nvidia: false, ..Default::default() };
        a.set_profile(&app.id, &p).unwrap();
        a.install(&t.0.join("Demo.app")).unwrap(); // an update keeps the settings
        assert_eq!(a.profile(&app.id).unwrap(), p);
    }
    #[test]
    fn script_bundle_executables_install_and_detect_sibling_architectures() {
        let (t, a) = anyon();
        let b = bundle(&t.0, "org.example.scripted", "run_app");
        let macos = b.join("Contents/MacOS");
        fs::write(macos.join("run_app"), b"#!/bin/bash\ncd \"$(dirname \"$0\")\"\nexec ./demo\n").unwrap();
        let helper = b.join("Contents/helper.sh");
        fs::write(&helper, b"#!/bin/sh\necho hi\n").unwrap();
        fs::set_permissions(&helper, fs::Permissions::from_mode(0o644)).unwrap();

        let app = a.install(&b).unwrap();
        assert_eq!(app.executable, PathBuf::from("Contents/MacOS/run_app"));
        assert_eq!(app.archs, vec!["x86_64".to_string()]);
        assert!(app.problem().is_none());
        let installed_helper = a.home.join("apps/org.example.scripted/Demo.app/Contents/helper.sh");
        assert_ne!(fs::metadata(&installed_helper).unwrap().permissions().mode() & 0o100, 0);

        // An Apple-silicon-only binary behind a shell launcher is still caught as arm64-only.
        fs::write(macos.join("demo"), [0xcf, 0xfa, 0xed, 0xfe, 0x0c, 0, 0, 1]).unwrap();
        fs::write(macos.join("libextra_x64.dylib"), [0xcf, 0xfa, 0xed, 0xfe, 7, 0, 0, 1]).unwrap();
        let arm = a.install(&b).unwrap();
        assert_eq!(arm.archs, vec!["arm64".to_string()]);
        assert!(arm.problem().unwrap().contains("Apple silicon"));

        // Plain non-script text is still rejected.
        fs::write(macos.join("run_app"), b"not a script or binary\n").unwrap();
        assert!(a.install(&b).is_err());
    }
}
