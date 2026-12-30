//! One run of an app: start it, know what it is doing, keep its log, stop it, and say in plain words what went wrong.
use crate::lock::Lock;
use crate::{Anyon, App};
use anyhow::{bail, Context, Result};
use serde::{Deserialize, Serialize};
use std::fs;
use std::io::{Read, Seek, SeekFrom};
use std::os::unix::process::ExitStatusExt;
use std::path::{Path, PathBuf};
use std::process::Stdio;
use std::sync::atomic::{AtomicBool, Ordering};
use std::time::{Duration, Instant, SystemTime, UNIX_EPOCH};

const LOG_LIMIT: u64 = 16 << 20;
const TICK: Duration = Duration::from_millis(100);

#[derive(Debug, Clone, Copy, PartialEq, Serialize, Deserialize, Default)]
#[serde(rename_all = "lowercase")]
pub enum Phase {
    #[default]
    Stopped,
    /// Creating the app's environment, the first time only.
    Preparing,
    /// The program runs but has not shown a window.
    Starting,
    Running,
    Stopping,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Failure {
    pub title: String,
    pub message: String,
    pub when: u64,
}

/// What the last or current run is doing. Only the process that holds the app's lock writes it.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, Default)]
#[serde(default)]
pub struct Session {
    pub phase: Phase,
    pub since: u64,
    pub failure: Option<Failure>,
    /// Parts of macOS the app asks for and the engine does not have. It runs without them.
    pub missing: Vec<String>,
}

static SIGNALLED: AtomicBool = AtomicBool::new(false);
extern "C" fn on_signal(_: i32) { SIGNALLED.store(true, Ordering::Relaxed) }

fn now() -> u64 { SystemTime::now().duration_since(UNIX_EPOCH).map_or(0, |d| d.as_secs()) }

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
enum AppProcess {
    System,
    Helper,
    Main,
}

fn classify_process(cmdline: &[u8], app_exec: &str, bundle_prefix: &str, host_exec: &str, host_bundle: &str) -> AppProcess {
    let raw = cmdline.split(|&b| b == 0).next().unwrap_or(cmdline);
    let argv0 = String::from_utf8_lossy(raw);
    if argv0 == app_exec || argv0 == host_exec {
        AppProcess::Main
    } else if argv0.starts_with(bundle_prefix) || argv0.starts_with(host_bundle) {
        AppProcess::Helper
    } else if argv0.contains(".app/Contents/MacOS/") && !argv0.starts_with("/System/Library/") {
        AppProcess::Helper
    } else {
        AppProcess::System
    }
}

fn prefix_pids(prefix: &Path) -> Vec<u32> {
    let Some(server) = fs::read_to_string(prefix.join(".init.pid")).ok().and_then(|t| t.trim().parse::<u32>().ok()) else { return vec![] };
    let mut parents = std::collections::HashMap::<u32, Vec<u32>>::new();
    let mut alive = std::collections::HashSet::<u32>::new();
    for e in fs::read_dir("/proc").into_iter().flatten().flatten() {
        let Some(pid) = e.file_name().to_str().and_then(|n| n.parse::<u32>().ok()) else { continue };
        let stat = fs::read_to_string(e.path().join("stat")).unwrap_or_default();
        // the name in brackets may hold spaces and brackets itself
        let mut fields = stat.rsplit(')').next().into_iter().flat_map(str::split_whitespace);
        if matches!(fields.next(), Some("Z" | "X")) { continue }
        if let Some(pp) = fields.next().and_then(|s| s.parse().ok()) {
            alive.insert(pid);
            parents.entry(pp).or_default().push(pid);
        }
    }
    let mut out = vec![];
    let mut todo = vec![server];
    while let Some(p) = todo.pop() {
        if alive.contains(&p) { out.push(p); }
        todo.extend(parents.remove(&p).into_iter().flatten());
    }
    out
}

impl Anyon {
    fn run_file(&self, id: &str, kind: &str) -> PathBuf { self.home.join("run").join(format!("{id}.{kind}")) }
    pub(crate) fn run_lock(&self, id: &str) -> PathBuf { self.run_file(id, "lock") }
    pub fn log_file(&self, id: &str) -> PathBuf { self.home.join("logs").join(format!("{id}.log")) }

    pub fn session(&self, id: &str) -> Session {
        let mut s: Session = fs::read(self.run_file(id, "json")).ok().and_then(|b| serde_json::from_slice(&b).ok()).unwrap_or_default();
        if !Lock::is_held(&self.run_lock(id)) { s.phase = Phase::Stopped }
        else if s.phase == Phase::Stopped { s = Session { phase: Phase::Starting, since: s.since, ..Session::default() } }
        s
    }

    fn save(&self, id: &str, s: &Session) -> Result<()> {
        let (file, new) = (self.run_file(id, "json"), self.run_file(id, "json.new"));
        fs::write(&new, serde_json::to_vec(s)?)?;
        Ok(fs::rename(new, file)?)
    }

    pub(crate) fn forget_runs(&self, id: &str) {
        for f in [self.run_file(id, "json"), self.run_file(id, "stop"), self.log_file(id), self.log_file(id).with_extension("log.old")] { let _ = fs::remove_file(f); }
    }

    /// Starts the app and stays until it has ended and its environment is shut down. With `to_log`, everything it prints goes to
    /// its log file instead of this process's output. Returns the app's exit code.
    pub fn run(&self, app: &App, extra: &[String], items: &[String], to_log: bool) -> Result<i32> {
        if let (Some(p), None) = (app.problem(), std::env::var_os("ANYON_TRY_ANYWAY")) { bail!("{p}") }
        let _lock = self.claim(app)?;
        let _ = fs::remove_file(self.run_file(&app.id, "stop"));
        for s in [libc::SIGTERM, libc::SIGINT, libc::SIGHUP] { unsafe { libc::signal(s, on_signal as extern "C" fn(i32) as libc::sighandler_t); } }
        let mut s = Session { phase: if self.prefix(&app.id).exists() { Phase::Starting } else { Phase::Preparing }, since: now(), ..Session::default() };
        self.save(&app.id, &s)?;
        let log = self.log_file(&app.id);
        if to_log && log.exists() { fs::rename(&log, log.with_extension("log.old"))? }
        let end = self.supervise(app, extra, items, to_log.then_some(log.as_path()), &mut s);
        if let Err(e) = &end {
            if to_log { let _ = fs::write(&log, format!("{e:#}\n")); }
            s.failure = Some(Failure { title: format!("{} didn't start", app.name), message: crate::plain_error(e), when: now() });
        }
        s.phase = Phase::Stopped;
        self.save(&app.id, &s)?;
        end
    }

    pub fn is_open(&self, id: &str) -> bool { Lock::is_held(&self.run_lock(id)) && self.session(id).phase != Phase::Stopping }

    /// Asks an app that is open to show itself, or to open files and links (from `item`).
    pub fn ask(&self, app: &App, items: &[String]) -> Result<()> {
        // It hears nothing before it has started
        let give_up = Instant::now() + Duration::from_secs(30);
        while self.session(&app.id).phase != Phase::Running && Instant::now() < give_up && self.is_open(&app.id) { std::thread::sleep(TICK) }
        let end = self.engine_command(&app.id)?.args(["shell", "/usr/bin/open", "-a"]).arg(Path::new("/Applications").join(&app.bundle)).args(items)
            .stdin(Stdio::null()).stdout(Stdio::null()).stderr(Stdio::null()).status().context("The engine could not be started.")?;
        if !end.success() { bail!("{} is open, but did not answer.", app.name) }
        Ok(())
    }

    /// Waits for an app that is still closing, refuses one that is open.
    fn claim(&self, app: &App) -> Result<Lock> {
        let give_up = Instant::now() + Duration::from_secs(30);
        loop {
            if let Some(l) = Lock::try_new(&self.run_lock(&app.id))? { return Ok(l) }
            if self.session(&app.id).phase != Phase::Stopping || Instant::now() > give_up { bail!("{} is already open.", app.name) }
            std::thread::sleep(TICK);
        }
    }

    fn supervise(&self, app: &App, extra: &[String], items: &[String], log: Option<&Path>, s: &mut Session) -> Result<i32> {
        let mut c = self.launch(app, extra, items)?;
        if let Some(log) = log {
            let f = fs::OpenOptions::new().create(true).append(true).open(log).context("cannot write the app's log")?;
            c.stdin(Stdio::null()).stdout(f.try_clone()?).stderr(f);
        }
        s.phase = Phase::Starting;
        self.save(&app.id, s)?;
        let started = Instant::now();
        let mut child = c.spawn().context("The engine could not be started.")?;
        let (mut windowed, mut stopped, mut tick) = (false, false, 0u32);
        let status = loop {
            if let Some(st) = child.try_wait()? { break st }
            if !stopped && (SIGNALLED.load(Ordering::Relaxed) || self.run_file(&app.id, "stop").exists()) {
                stopped = true;
                s.phase = Phase::Stopping;
                self.save(&app.id, s)?;
                self.shutdown(&app.id);
                let _ = child.kill();
                continue;
            }
            // menu-bar apps never show one: look less often after a while
            if !windowed && tick % (if started.elapsed().as_secs() < 30 { 3 } else { 30 }) == 0 && self.has_window(&app.id) {
                windowed = true;
                s.phase = Phase::Running;
                s.missing = log.map(missing_in).unwrap_or_default();
                self.save(&app.id, s)?;
            }
            if let (Some(log), 0) = (log, tick % 50) {
                // The app appends, so after emptying the file it goes on writing at the start
                if fs::metadata(log).is_ok_and(|m| m.len() > LOG_LIMIT) { let _ = fs::OpenOptions::new().write(true).open(log).and_then(|f| f.set_len(0)); }
            }
            tick = tick.wrapping_add(1);
            std::thread::sleep(TICK);
        };
        stopped |= SIGNALLED.load(Ordering::Relaxed);
        // Self-updating apps (e.g. Firefox, Sparkle) spawn an updater/helper and exit the initial process with 0.
        // Keep the prefix alive while any app or updater process remains, instead of shutting down launchservicesd mid-handoff.
        if !stopped && status.success() {
            let mut saw_helper = false;
            let mut helper_since: Option<Instant> = None;
            let mut handoff_deadline: Option<Instant> = None;
            loop {
                if SIGNALLED.load(Ordering::Relaxed) || self.run_file(&app.id, "stop").exists() {
                    stopped = true;
                    s.phase = Phase::Stopping;
                    self.save(&app.id, s)?;
                    self.shutdown(&app.id);
                    break;
                }
                match self.prefix_app_state(app) {
                    AppProcess::Main => {
                        saw_helper = false;
                        helper_since = None;
                        handoff_deadline = None;
                        if !windowed && tick % (if started.elapsed().as_secs() < 30 { 3 } else { 30 }) == 0 && self.has_window(&app.id) {
                            windowed = true;
                            s.phase = Phase::Running;
                            s.missing = log.map(missing_in).unwrap_or_default();
                            self.save(&app.id, s)?;
                        }
                    }
                    AppProcess::Helper => {
                        saw_helper = true;
                        handoff_deadline = None;
                        let since = *helper_since.get_or_insert_with(Instant::now);
                        if since.elapsed() >= Duration::from_secs(120) { break }
                    }
                    AppProcess::System => {
                        if !saw_helper { break }
                        let deadline = *handoff_deadline.get_or_insert_with(|| Instant::now() + Duration::from_millis(1500));
                        if Instant::now() >= deadline { break }
                    }
                }
                if let (Some(log), 0) = (log, tick % 50) {
                    if fs::metadata(log).is_ok_and(|m| m.len() > LOG_LIMIT) { let _ = fs::OpenOptions::new().write(true).open(log).and_then(|f| f.set_len(0)); }
                }
                tick = tick.wrapping_add(1);
                std::thread::sleep(TICK);
            }
        }
        stopped |= SIGNALLED.load(Ordering::Relaxed);
        let code = status.code().unwrap_or_else(|| 128 + status.signal().unwrap_or(0));
        // its helpers may have asked for more since
        if let Some(log) = log { for m in missing_in(log) { if !s.missing.contains(&m) { s.missing.push(m) } } }
        if !stopped {
            let mut text = log.map(|l| tail(l, 256 << 10)).unwrap_or_default();
            if let (Some(log), true) = (log, text.trim().is_empty()) {
                text = format!("{} ended after {:.1} seconds with code {code} and printed nothing.\n", app.name, started.elapsed().as_secs_f32());
                let _ = fs::write(log, &text);
            }
            s.failure = explain(&app.name, code, windowed, started.elapsed(), &text, &s.missing);
            s.phase = Phase::Stopping;
            self.save(&app.id, s)?;
            // Its background services would otherwise stay in memory after the app has closed
            self.shutdown(&app.id);
        }
        let _ = fs::remove_file(self.run_file(&app.id, "stop"));
        Ok(if stopped { 0 } else { code })
    }

    fn shutdown(&self, id: &str) {
        if !self.prefix(id).exists() { return }
        let _ = self.engine_command(id).and_then(|mut c| Ok(c.arg("shutdown").stdin(Stdio::null()).stdout(Stdio::null()).stderr(Stdio::null()).status()?));
    }

    /// Stops this app only: each one has its own environment, and nothing outside that is touched.
    pub fn stop(&self, app: &App) -> Result<()> {
        let lock = self.run_lock(&app.id);
        if Lock::is_held(&lock) {
            fs::write(self.run_file(&app.id, "stop"), "")?;
            let give_up = Instant::now() + Duration::from_secs(40);
            while Lock::is_held(&lock) {
                if Instant::now() > give_up { bail!("{} did not stop.", app.name) }
                std::thread::sleep(TICK);
            }
        }
        self.shutdown(&app.id); // also when whatever started it is gone
        Ok(())
    }

    /// Estimate whether the app has shown a window from the resources its processes have mapped.
    /// Desktops offer no common way to ask about other programs' windows.
    fn has_window(&self, id: &str) -> bool {
        prefix_pids(&self.prefix(id)).into_iter().any(|p| fs::read(format!("/proc/{p}/maps")).is_ok_and(|m| shows_window(&m)))
    }

    fn prefix_app_state(&self, app: &App) -> AppProcess {
        let app_bundle = Path::new("/Applications").join(&app.bundle);
        let app_exec = app_bundle.join(&app.executable).to_string_lossy().into_owned();
        let bundle_prefix = format!("{}/", app_bundle.to_string_lossy());
        let host_bundle_path = self.app_dir(&app.id).join(&app.bundle);
        let host_exec = host_bundle_path.join(&app.executable).to_string_lossy().into_owned();
        let host_bundle = format!("{}/", host_bundle_path.to_string_lossy());
        let mut state = AppProcess::System;
        for p in prefix_pids(&self.prefix(&app.id)) {
            if let Ok(cmd) = fs::read(format!("/proc/{p}/cmdline")) {
                match classify_process(&cmd, &app_exec, &bundle_prefix, &host_exec, &host_bundle) {
                    AppProcess::Main => return AppProcess::Main,
                    AppProcess::Helper => state = AppProcess::Helper,
                    AppProcess::System => {}
                }
            }
        }
        state
    }
}

/// A file or a link given to Anyon, as the URL by which an app inside its environment reaches it. None for anything else.
pub fn item(given: &str) -> Option<String> {
    let scheme = given.split_once(':').map(|(s, _)| s).filter(|s| s.len() > 1 && s.starts_with(|c: char| c.is_ascii_alphabetic()) && s.chars().all(|c| c.is_ascii_alphanumeric() || "+-.".contains(c)));
    let file = match scheme {
        Some(s) if s.eq_ignore_ascii_case("file") => {
            let rest = &given[5..];
            let path = rest.strip_prefix("//").map_or(rest, |r| &r[r.find('/').unwrap_or(r.len())..]);
            unescape(path)?
        }
        Some(_) if !Path::new(given).exists() => return (!given.contains(char::is_control)).then(|| given.to_owned()),
        _ => PathBuf::from(given),
    };
    let real = fs::canonicalize(file).ok()?;
    // The engine gives these the name they have here (setupUserHome in darlingserver); the rest of the disk is in a folder of its own
    let same = ["home", "mnt", "media", "srv", "run"].iter().any(|top| real.starts_with(Path::new("/").join(top)));
    let mut url = String::from(if same { "file://" } else { "file:///Volumes/SystemRoot" });
    for b in std::os::unix::ffi::OsStrExt::as_bytes(real.as_os_str()) {
        if b.is_ascii_alphanumeric() || b"/-_.~".contains(b) { url.push(*b as char) } else { url += &format!("%{b:02X}") }
    }
    Some(url)
}

fn unescape(s: &str) -> Option<PathBuf> {
    let (b, mut out, mut i) = (s.as_bytes(), vec![], 0);
    while i < b.len() {
        if b[i] == b'%' { out.push(u8::from_str_radix(std::str::from_utf8(b.get(i + 1..i + 3)?).ok()?, 16).ok()?); i += 3 } else { out.push(b[i]); i += 1 }
    }
    Some(PathBuf::from(<std::ffi::OsString as std::os::unix::ffi::OsStringExt>::from_vec(out)))
}

fn shows_window(maps: &[u8]) -> bool {
    // With wp_cursor_shape_device the compositor supplies the pointer. Look for the
    // engine's shared drawing buffer too. The Wayland libraries alone load before any window.
    maps.split(|&b| b == b'\n').any(|line| {
        line.ends_with(b"/memfd:darling-wayland-shm (deleted)") ||
        [&b"/libXcursor.so"[..], b"memfd:wayland-cursor"].iter().any(|n| line.windows(n.len()).any(|w| w == *n))
    })
}

/// The end of a file, from the start of a line.
pub fn tail(file: &Path, most: u64) -> String {
    let read = || -> std::io::Result<Vec<u8>> {
        let mut f = fs::File::open(file)?;
        let len = f.metadata()?.len();
        f.seek(SeekFrom::Start(len.saturating_sub(most)))?;
        let mut b = vec![];
        f.take(most).read_to_end(&mut b)?;
        if len > most { if let Some(n) = b.iter().position(|c| *c == b'\n') { b.drain(..=n); } }
        Ok(b)
    };
    String::from_utf8_lossy(&read().unwrap_or_default()).into_owned()
}

/// The name by which people know a library or framework.
fn part(path: &str) -> String {
    path.split_whitespace().next().unwrap_or("").rsplit('/').next().unwrap_or("").trim_end_matches(".dylib").trim_start_matches('_').to_owned()
}

fn missing_in(log: &Path) -> Vec<String> { missing_parts(&tail(log, LOG_LIMIT)) }

/// What the engine's loader reported as missing when it let the app start without it.
fn missing_parts(log: &str) -> Vec<String> {
    let mut found = vec![];
    for l in log.lines().filter_map(|l| Some(l.split_once("dyld: warning, ")?.1)) {
        let path = match l.strip_prefix("the library ") {
            Some(rest) => rest.split_once(" is missing (").map(|(p, _)| p),
            None => l.split_once(" is missing from ").map(|(_, p)| p),
        };
        let p = path.map(part).unwrap_or_default();
        if !p.is_empty() && !found.contains(&p) { found.push(p) }
    }
    found
}

/// What to tell the user about a run that ended by itself. None when it simply closed.
fn explain(name: &str, code: i32, windowed: bool, ran: Duration, log: &str, without: &[String]) -> Option<Failure> {
    let quick = !windowed && ran < Duration::from_secs(20);
    if code == 0 && !quick { return None }
    let after = |mark: &str| log.lines().rev().find_map(|l| Some(l.split_once(mark)?.1.trim().to_owned()));
    let title = if windowed { format!("{name} closed unexpectedly") } else { format!("{name} didn't start") };
    let missing = after("Library not loaded:").or_else(|| after("Symbol not found:").map(|s| after("Expected in:").unwrap_or(s))).map(|p| part(&p)).filter(|p| !p.is_empty());
    let message = if let Some(m) = missing {
        format!("It needs a part of macOS that Anyon doesn't have yet ({m}).")
    } else if log.contains("unrecognized selector") {
        "It used a part of macOS that Anyon doesn't have yet.".into()
    } else if (code > 128 || !windowed) && !without.is_empty() {
        format!("It closed. The reason may be that Anyon doesn't have these parts of macOS yet: {}.", without.join(", "))
    } else if code > 128 {
        "It crashed. This is most likely a fault in Anyon, not in the app.".into()
    } else if windowed {
        format!("It ended with an error (code {code}).")
    } else {
        "It closed again without showing a window.".into()
    };
    Some(Failure { title, message, when: now() })
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::tests::{anyon, bundle};
    use std::os::unix::fs::PermissionsExt;

    const LONG: Duration = Duration::from_secs(60);
    #[test]
    fn wayland_window_without_a_cursor_theme() {
        // A compositor can supply cursor shapes. The first window then maps a drawing
        // buffer without ever mapping the cursor images.
        assert!(!shows_window(b"/usr/lib/libwayland-cursor.so.0.26.0\n/usr/lib/libwayland-client.so.0\n"));
        assert!(shows_window(b"7f000000-7f200000 rw-s 00000000 00:01 43 /memfd:darling-wayland-shm (deleted)\n"));
        assert!(!shows_window(b"/memfd:darling-wayland-shm-other (deleted)\n"));
        assert!(shows_window(b"/memfd:wayland-cursor (deleted)\n"));
        assert!(shows_window(b"/usr/lib/libXcursor.so.1.0.2\n"));
    }

    #[test]
    fn explains_failures_plainly() {
        let e = |code, win, t, log| explain("Demo", code, win, t, log, &missing_parts(log)).map(|f| (f.title, f.message));
        assert_eq!(e(0, true, Duration::ZERO, ""), None);
        assert_eq!(e(0, false, LONG, ""), None); // a menu-bar app that was used and quit
        assert!(e(0, false, Duration::from_secs(1), "").unwrap().0.contains("didn't start"));
        let (t, m) = e(134, true, LONG, "dyld: Library not loaded: @rpath/Foo.framework/Versions/A/Foo\n  Referenced from: x").unwrap();
        assert!(t.contains("closed unexpectedly") && m.contains("(Foo)"), "{t} {m}");
        assert!(e(134, false, LONG, "Symbol not found: _MTLNewThing").unwrap().1.contains("(MTLNewThing)"));
        assert!(e(134, false, LONG, "Symbol not found: _$s4Body\n  Referenced from: /a/B\n  Expected in: /System/Library/Frameworks/SwiftUI.framework/Versions/A/SwiftUI\n").unwrap().1.contains("(SwiftUI)"));
        assert!(e(139, false, LONG, "").unwrap().1.contains("crashed"));
        let log = "dyld: warning, the library /System/Library/Frameworks/ExtensionKit.framework/Versions/A/ExtensionKit is missing (for /Applications/A.app/Contents/MacOS/A)\n\
            dyld: warning, _OBJC_CLASS_$_WKNew is missing from /System/Library/Frameworks/WebKit.framework/Versions/A/WebKit (it is empty, for /Applications/A.app/Contents/MacOS/A)\n\
            dyld: warning, _WKOther is missing from /System/Library/Frameworks/WebKit.framework/Versions/A/WebKit (the program ends if it is called, for /Applications/A)\nother\n";
        assert_eq!(missing_parts(log), ["ExtensionKit", "WebKit"]);
        assert_eq!(missing_parts("dyld: warning, something else"), Vec::<String>::new());
        assert!(e(139, true, LONG, log).unwrap().1.contains("ExtensionKit, WebKit."));
        assert!(e(0, false, Duration::from_secs(1), log).unwrap().1.contains("ExtensionKit, WebKit."));
        // the function that ended it is the better answer
        let called = format!("{log}dyld: Symbol not found: _WKOther\n  Expected in: /usr/lib/libfoo.dylib\n");
        assert!(e(134, true, LONG, &called).unwrap().1.contains("(libfoo)"));
        assert_eq!(e(0, true, LONG, log), None);
    }
    #[test]
    fn tail_starts_on_a_line() {
        let (t, _) = anyon();
        let f = t.0.join("log");
        fs::write(&f, "first line\nsecond\nthird\n").unwrap();
        assert_eq!(tail(&f, 10), "third\n");
        assert_eq!(tail(&f, 1000), "first line\nsecond\nthird\n");
        assert_eq!(tail(&t.0.join("none"), 10), "");
    }

    #[test]
    fn files_and_links_become_urls_the_app_can_reach() {
        let (t, _) = anyon();
        let f = fs::canonicalize(&t.0).unwrap().join("a b%\u{e9}.txt");
        fs::write(&f, "").unwrap();
        let url = item(f.to_str().unwrap()).unwrap();
        assert!(url.starts_with("file:///Volumes/SystemRoot/") && url.ends_with("/a%20b%25%C3%A9.txt"), "{url}");
        let as_uri = url.replace("/Volumes/SystemRoot", "");
        assert_eq!(item(&as_uri).as_ref(), Some(&url));
        assert_eq!(item(&as_uri.replace("file://", "file://localhost")), Some(url));
        if let Some(home) = std::env::var("HOME").ok().filter(|h| h.starts_with("/home/") && Path::new(h).is_dir()) {
            assert!(item(&home).unwrap().starts_with("file:///home/"));
        }
        assert_eq!(item("obsidian://open?vault=x").as_deref(), Some("obsidian://open?vault=x"));
        assert_eq!(item("magnet:?xt=urn:btih:1").as_deref(), Some("magnet:?xt=urn:btih:1"));
        for no in ["--verbose", "word", "/no/such/file", "file:///no/such", "a:b\nc", ""] { assert_eq!(item(no), None, "{no}") }
    }

    /// A stand-in for the engine that records what it is asked, and runs `exec` until it is told to shut down.
    fn fake_engine(t: &Path) -> PathBuf {
        let e = t.join("engine/bin");
        fs::create_dir_all(&e).unwrap();
        fs::write(e.join("darling"), "#!/bin/sh\necho \"$1 $DPREFIX\" >>\"$0.calls\"\ncase $1 in\nprefix) mkdir -p \"$DPREFIX\";;\nexec) echo hello from the app; if [ \"$3\" = crash ]; then exit 139; fi; while [ ! -e \"$DPREFIX/down\" ]; do sleep .05; done;;\nshutdown) touch \"$DPREFIX/down\";;\nesac\n").unwrap();
        fs::set_permissions(e.join("darling"), fs::Permissions::from_mode(0o755)).unwrap();
        t.join("engine")
    }
    #[test]
    fn plain_launch_finds_data_beside_the_program() {
        let (t, mut a) = anyon();
        let engine = fake_engine(&t.0);
        a.engine = Some(engine.clone());
        let source = bundle(&t.0, "org.example.demo", "demo");
        fs::write(source.join("Contents/MacOS/level data"), "map one").unwrap();
        let app = a.install(&source).unwrap();
        fs::create_dir_all(a.prefix(&app.id)).unwrap();
        fs::write(engine.join("bin/darling"), "#!/bin/sh\ncat 'level data'\n").unwrap();
        let result = a.launch(&app, &[], &[]).unwrap().output().unwrap();
        assert!(result.status.success(), "{}", String::from_utf8_lossy(&result.stderr));
        assert_eq!(result.stdout, b"map one");

        // A raw argument may be a path relative to the caller.
        let args = vec!["--output".into(), "out.txt".into()];
        assert_eq!(a.launch(&app, &args, &[]).unwrap().get_current_dir(), None);
        a.set_profile(&app.id, &crate::Profile { args, ..Default::default() }).unwrap();
        assert_eq!(a.launch(&app, &[], &[]).unwrap().get_current_dir(), None);
    }

    #[test]
    fn runs_reports_and_stops_only_its_own_environment() {
        let (t, mut a) = anyon();
        a.engine = Some(fake_engine(&t.0));
        let app = a.install(&bundle(&t.0, "org.example.demo", "demo")).unwrap();
        // the other tests start processes at the same time, which can hold a released lock for an instant (see Lock::try_new)
        let settled = || { for _ in 0..50 { if a.session(&app.id).phase != Phase::Stopped { std::thread::sleep(TICK / 5) } } a.session(&app.id) };
        assert_eq!(settled().phase, Phase::Stopped);
        std::thread::scope(|s| {
            let run = s.spawn(|| a.run(&app, &[], &[], true));
            let until = Instant::now() + Duration::from_secs(10);
            while !(a.session(&app.id).phase == Phase::Starting && tail(&a.log_file(&app.id), 99) != "") { assert!(Instant::now() < until); std::thread::sleep(TICK / 5); }
            assert!(a.run(&app, &[], &[], true).unwrap_err().to_string().contains("already open"));
            assert!(a.install(&t.0.join("Demo.app")).unwrap_err().to_string().contains("open"));
            a.stop(&app).unwrap();
            assert_eq!(run.join().unwrap().unwrap(), 0);
        });
        assert_eq!(settled(), Session { phase: Phase::Stopped, since: a.session(&app.id).since, ..Session::default() });
        assert_eq!(tail(&a.log_file(&app.id), 99), "hello from the app\n");
        let calls = fs::read_to_string(t.0.join("engine/bin/darling.calls")).unwrap();
        let own = a.prefix(&app.id).display().to_string();
        assert!(calls.lines().all(|l| l.ends_with(&own)) && calls.contains("shutdown"), "{calls}");

        fs::remove_file(a.prefix(&app.id).join("down")).unwrap();
        assert_eq!(a.run(&app, &["crash".into()], &[], true).unwrap(), 139);
        assert!(a.session(&app.id).failure.unwrap().message.contains("crashed"));
    }

    #[test]
    fn classifies_app_and_updater_processes() {
        let app_exec = "/Applications/Firefox.app/Contents/MacOS/firefox";
        let bundle = "/Applications/Firefox.app/";
        let host_exec = "/home/u/.local/share/anyon/apps/org.mozilla.firefox/Firefox.app/Contents/MacOS/firefox";
        let host_bundle = "/home/u/.local/share/anyon/apps/org.mozilla.firefox/Firefox.app/";
        let c = |s: &[u8]| classify_process(s, app_exec, bundle, host_exec, host_bundle);
        assert_eq!(c(b"/Applications/Firefox.app/Contents/MacOS/firefox\0-foreground\0"), AppProcess::Main);
        assert_eq!(c(b"/home/u/.local/share/anyon/apps/org.mozilla.firefox/Firefox.app/Contents/MacOS/firefox\0"), AppProcess::Main);
        assert_eq!(c(b"/Users/u/Library/Caches/Mozilla/updates/updater.app/Contents/MacOS/org.mozilla.updater\0"), AppProcess::Helper);
        assert_eq!(c(b"/Applications/Firefox.app/Contents/MacOS/gpu-helper.app/Contents/MacOS/Firefox GPU Helper\0"), AppProcess::Helper);
        assert_eq!(c(b"/System/Library/CoreServices/launchservicesd\0"), AppProcess::System);
        assert_eq!(c(b"/sbin/launchd\0"), AppProcess::System);
        assert_eq!(c(b"/usr/libexec/secd\0"), AppProcess::System);
        assert_eq!(c(b"darlingserver\0/tmp/prefix\0"), AppProcess::System);
        assert_eq!(c(b"aslmanager\0"), AppProcess::System);
        assert_eq!(c(b"/System/Library/CoreServices/Finder.app/Contents/MacOS/Finder\0"), AppProcess::System);
    }

    #[test]
    fn waits_for_updater_and_relaunched_app_before_shutdown() {
        struct KillGuard(PathBuf);
        impl Drop for KillGuard {
            fn drop(&mut self) {
                for f in [".child.pid", ".init.pid"] {
                    if let Ok(p) = fs::read_to_string(self.0.join(f)) {
                        let _ = std::process::Command::new("kill").arg(p.trim()).status();
                    }
                }
            }
        }
        let (t, mut a) = anyon();
        let e = t.0.join("engine/bin");
        fs::create_dir_all(&e).unwrap();
        fs::write(e.join("darling"), "#!/bin/bash\necho \"$1 $DPREFIX\" >>\"$0.calls\"\ncase $1 in\nprefix) mkdir -p \"$DPREFIX\";;\nexec)\n  if [ \"$3\" = relaunch ]; then\n    (\n      echo \"$BASHPID\" > \"$DPREFIX/.init.pid\"\n      exec -a /Applications/Demo.app/Contents/MacOS/demo sleep 30 &\n      echo \"$!\" > \"$DPREFIX/.child.pid\"\n      wait\n    ) >/dev/null 2>&1 &\n    sleep 0.1\n    exit 0\n  fi\n  exit 0\n  ;;\nshutdown)\n  for f in .child.pid .init.pid; do [ -f \"$DPREFIX/$f\" ] && kill \"$(cat \"$DPREFIX/$f\")\" 2>/dev/null || true; rm -f \"$DPREFIX/$f\"; done\n  ;;\nesac\n").unwrap();
        fs::set_permissions(e.join("darling"), fs::Permissions::from_mode(0o755)).unwrap();
        a.engine = Some(t.0.join("engine"));
        let app = a.install(&bundle(&t.0, "org.example.relaunch", "demo")).unwrap();
        let _guard = KillGuard(a.prefix(&app.id));

        // 1. Exiting with a relaunched app still alive waits until stopped.
        std::thread::scope(|s| {
            let run = s.spawn(|| a.run(&app, &["relaunch".into()], &[], true));
            std::thread::sleep(Duration::from_millis(700));
            assert!(a.is_open(&app.id), "session should remain open while relaunched app runs");
            let calls = fs::read_to_string(e.join("darling.calls")).unwrap_or_default();
            assert!(!calls.contains("shutdown"), "should not shut down while relaunched app runs: {calls}");
            a.stop(&app).unwrap();
            assert_eq!(run.join().unwrap().unwrap(), 0);
        });
        let calls = fs::read_to_string(e.join("darling.calls")).unwrap();
        assert!(calls.contains("shutdown"), "stop must shut down the prefix: {calls}");

        // 2. Normal exit with no app/helper left alive shuts down promptly.
        fs::remove_file(e.join("darling.calls")).unwrap();
        let start = Instant::now();
        assert_eq!(a.run(&app, &[], &[], true).unwrap(), 0);
        assert!(start.elapsed() < Duration::from_secs(5), "normal quit took too long: {:?}", start.elapsed());
        let calls = fs::read_to_string(e.join("darling.calls")).unwrap();
        assert!(calls.contains("shutdown"), "normal quit must shut down: {calls}");
    }
}
