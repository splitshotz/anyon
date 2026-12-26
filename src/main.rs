use anyhow::{bail, Context, Result};
use anyon::{plain_error, session, split_args, Anyon};
use serde_json::json;
use std::io::{Read, Write};
use std::path::Path;

const HELP: &str = "Anyon runs Mac apps on Linux.

  anyon install <file.dmg | file.zip | App.app>   add an app, or update it
  anyon list                                      show installed apps
  anyon run <app> [arguments]                     start an app
  anyon stop <app>                                stop an app
  anyon log <app>                                 show what it printed last time
  anyon set <app> [--args \"...\"] [--hide-nvidia on|off]
                                                  change an app's settings
  anyon remove <app> [--data]                     remove an app (--data: and everything it saved)
  anyon menu                                      put every app in the desktop's app menu again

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
        ["run", flag @ ("--log" | "--from-menu"), app] => {
            let anyon = Anyon::open()?;
            let app = anyon.find(app)?;
            let end = anyon.run(&app, &[], true);
            if *flag == "--from-menu" && (end.is_err() || anyon.session(&app.id).failure.is_some()) {
                let window = std::env::current_exe()?.with_file_name("anyon-app");
                let _ = std::process::Command::new(window).args(["--show", &app.id]).status();
            }
            std::process::exit(end?);
        }
        ["run", app, ..] => {
            let anyon = Anyon::open()?;
            std::process::exit(anyon.run(&anyon.find(app)?, &args[2..], false)?);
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
        [] | ["help"] | ["--help"] | ["-h"] => println!("{HELP}"),
        _ => bail!("I don't understand that.\n\n{HELP}"),
    }
    Ok(())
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
