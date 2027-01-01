use anyhow::{bail, Context, Result};
use anyon::{plain_error, session, split_args, Anyon, App};
use serde_json::json;
use std::io::{Read, Write};
use std::path::Path;

const HELP: &str = "Anyon runs Mac apps on Linux.

  anyon install <file.dmg | file.zip | App.app>   add an app, or update it
  anyon list                                      show installed apps
  anyon run <app> [files or links | arguments]    start an app, or open something in it
  anyon stop <app>                                stop an app
  anyon log <app>                                 show what it printed last time
  anyon set <app> [--args \"...\"] [--hide-nvidia on|off]
                                                  change an app's settings
  anyon remove <app> [--data]                     remove an app (--data: and everything it saved)
  anyon menu [--remove]                           put every app in the desktop's app menu again, or take them out

With --json first, every command except run answers in JSON, one object per line. `anyon --json watch` prints the
library now and after each change, until its input is closed.";

fn main() {
    let mut args: Vec<String> = std::env::args().skip(1).collect();
    let as_json = args.first().is_some_and(|a| a == "--json");
    if as_json { args.remove(0); }
    if let Err(e) = go(&args, as_json) {
        if as_json { println!("{}", json!({"error": plain_error(&e), "details": format!("{e:#}")})) } else { eprintln!("anyon: {e:#}") }
        std::process::exit(1);
    }
}

fn go(args: &[String], as_json: bool) -> Result<()> {
    let say = |value: serde_json::Value, text: String| if as_json { println!("{value}") } else if !text.is_empty() { println!("{text}") };
    let words: Vec<&str> = args.iter().map(String::as_str).collect();
    match words.as_slice() {
        ["install", file] => {
            let app = Anyon::open()?.install_with(Path::new(file), &|step| {
                if as_json { println!("{}", json!({"step": step})) } else { println!("{step}...") }
            })?;
            say(json!({"installed": app, "problem": app.problem()}), format!("Installed {} {}", app.name, app.version));
            if let (Some(p), false) = (app.problem(), as_json) { println!("Note: {p}") }
        }
        ["list"] => {
            let anyon = Anyon::open()?;
            if as_json { println!("{}", serde_json::to_string(&anyon.state()?)?) }
            else { for a in anyon.list()? { println!("{:<28} {:<14} {}", a.name, a.version, a.id) } }
        }
        ["watch"] => watch(&Anyon::open()?)?,
        // --log: print to the app's log file. --from-menu: also show the window when it fails, as there is no terminal to tell.
        ["run", flag @ ("--log" | "--from-menu"), app, ..] => {
            let anyon = Anyon::open()?;
            let app = anyon.find(app)?;
            let (extra, items) = split_run_args(*flag == "--from-menu", &args[3..]);
            let end = run_or_ask(&anyon, &app, extra, &items, true);
            if *flag == "--from-menu" && (end.is_err() || anyon.session(&app.id).failure.is_some()) {
                let window = std::env::current_exe()?.with_file_name("anyon-app");
                let _ = std::process::Command::new(window).args(["--show", &app.id]).status();
            }
            std::process::exit(end?);
        }
        ["run", app, ..] => {
            let anyon = Anyon::open()?;
            let (extra, items) = split_run_args(false, &args[2..]);
            std::process::exit(run_or_ask(&anyon, &anyon.find(app)?, extra, &items, false)?);
        }
        ["stop", app] => {
            let anyon = Anyon::open()?;
            let app = anyon.find(app)?;
            anyon.stop(&app)?;
            say(json!({"stopped": app.id}), format!("Stopped {}", app.name));
        }
        ["log", app] => {
            let anyon = Anyon::open()?;
            let file = anyon.log_file(&anyon.find(app)?.id);
            let text = session::tail(&file, 128 << 10);
            say(json!({"log": text, "file": file}), text.trim_end().to_owned());
        }
        ["set", app, rest @ ..] if !rest.is_empty() => {
            let anyon = Anyon::open()?;
            let app = anyon.find(app)?;
            let mut p = anyon.profile(&app.id)?;
            for pair in rest.chunks(2) {
                match pair {
                    ["--args", line] => p.args = split_args(line)?,
                    ["--hide-nvidia", v @ ("on" | "off")] => p.hide_nvidia = *v == "on",
                    _ => bail!("I don't understand that.\n\n{HELP}"),
                }
            }
            anyon.set_profile(&app.id, &p)?;
            say(json!({"saved": app.id}), String::new());
        }
        ["remove", app] | ["remove", app, "--data"] => {
            let anyon = Anyon::open()?;
            let app = anyon.find(app)?;
            anyon.remove(&app, words.len() == 3)?;
            say(json!({"removed": app.id}), format!("Removed {}", app.name));
        }
        // for the window, after it has cancelled an install
        ["tidy"] => {
            Anyon::open()?.tidy()?;
            say(json!({"tidy": true}), String::new());
        }
        ["menu"] => {
            Anyon::open()?.refresh_menu()?;
            say(json!({"menu": true}), String::new());
        }
        ["menu", "--remove"] => {
            Anyon::open()?.clear_menu()?;
            say(json!({"menu": false}), String::new());
        }
        [] | ["help"] | ["--help"] | ["-h"] => println!("{HELP}"),
        _ => bail!("I don't understand that.\n\n{HELP}"),
    }
    Ok(())
}

/// Files and links are opened; as soon as there is anything else, all of it is for the program.
/// Launches from a desktop menu entry (`only_items = true`) only accept files and links.
fn split_run_args<'a>(only_items: bool, given: &'a [String]) -> (&'a [String], Vec<String>) {
    if only_items {
        return (&[], given.iter().filter_map(|g| session::item(g)).collect());
    }
    match given.iter().map(|g| session::item(g)).collect::<Option<Vec<_>>>() {
        Some(items) => (&[], items),
        None => (given, vec![]),
    }
}

/// Starting an app that is open brings it to the front, and gives it what there is to open.
fn run_or_ask(anyon: &Anyon, app: &App, extra: &[String], items: &[String], to_log: bool) -> Result<i32> {
    if extra.is_empty() && anyon.is_open(&app.id) { return anyon.ask(app, items).map(|_| 0) }
    anyon.run(app, extra, items, to_log)
}

fn watch(anyon: &Anyon) -> Result<()> {
    // The window holds the other end of our input: when it is gone, so are we
    std::thread::spawn(|| { let _ = std::io::stdin().read_to_end(&mut vec![]); std::process::exit(0) });
    let mut last = String::new();
    loop {
        let now = serde_json::to_string(&anyon.state()?)?;
        if now != last {
            let mut out = std::io::stdout().lock();
            writeln!(out, "{now}").and_then(|_| out.flush()).context("nobody is listening")?;
            last = now;
        }
        std::thread::sleep(std::time::Duration::from_millis(250));
    }
}

#[cfg(test)]
mod tests {
    use super::split_run_args;
    use std::fs;
    use std::path::PathBuf;
    use std::time::{SystemTime, UNIX_EPOCH};

    fn temp_file(tag: &str) -> PathBuf {
        let nanos = SystemTime::now().duration_since(UNIX_EPOCH).unwrap().as_nanos();
        let path = std::env::temp_dir().join(format!("anyon-main-test-{tag}-{}-{nanos}", std::process::id()));
        fs::write(&path, b"test").unwrap();
        path
    }

    #[test]
    fn split_run_args_keeps_flags_and_opens_items() {
        let file = temp_file("items");
        let file_arg = file.to_string_lossy().into_owned();

        let flags = vec!["--norestore".into(), "-env:UserInstallation=file:///tmp/lo".into()];
        let (extra, items) = split_run_args(false, &flags);
        assert_eq!(extra, flags.as_slice());
        assert!(items.is_empty());

        let url = "https://example.com".to_owned();
        let both_items = vec![file_arg.clone(), url.clone()];
        let (extra, items) = split_run_args(false, &both_items);
        assert!(extra.is_empty());
        assert_eq!(items.len(), 2);
        assert!(items[0].starts_with("file://") && items[0].contains(&file_arg));
        assert_eq!(items[1], url);

        let mixed = vec![file_arg.clone(), "--no-sandbox".into()];
        let (extra, items) = split_run_args(false, &mixed);
        assert_eq!(extra, mixed.as_slice());
        assert!(items.is_empty());

        let (extra, items) = split_run_args(false, &[]);
        assert!(extra.is_empty());
        assert!(items.is_empty());

        let menu = vec!["--no-sandbox".into(), file_arg.clone()];
        let (extra, items) = split_run_args(true, &menu);
        assert!(extra.is_empty());
        assert_eq!(items.len(), 1);
        assert!(items[0].starts_with("file://") && items[0].contains(&file_arg));

        let _ = fs::remove_file(&file);
    }
}
