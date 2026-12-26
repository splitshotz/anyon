use anyhow::{bail, Result};
use anyon::Anyon;
use std::path::Path;

const HELP: &str = "Anyon runs Mac apps on Linux.

  anyon install <file.dmg | file.zip | App.app>   add an app, or update it
  anyon list                                      show installed apps
  anyon run <app> [arguments]                     start an app
  anyon remove <app> [--data]                     remove an app (--data: and everything it saved)";

fn main() {
    if let Err(e) = go() {
        eprintln!("anyon: {e:#}");
        std::process::exit(1);
    }
}

fn go() -> Result<()> {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let words: Vec<&str> = args.iter().map(String::as_str).collect();
    match words.as_slice() {
        ["install", file] => {
            let app = Anyon::open()?.install(Path::new(file))?;
            println!("Installed {} {}", app.name, app.version);
            if !app.archs.iter().any(|a| a == "x86_64") {
                println!("Note: this app is built only for {}, which Anyon cannot run on this PC yet.", app.archs.join(", "));
            }
        }
        ["list"] => for a in Anyon::open()?.list()? { println!("{:<28} {:<14} {}", a.name, a.version, a.id) },
        ["run", app, ..] => {
            let anyon = Anyon::open()?;
            let status = anyon.launch(&anyon.find(app)?, &args[2..])?.status()?;
            std::process::exit(status.code().unwrap_or(1));
        }
        ["remove", app] | ["remove", app, "--data"] => {
            let anyon = Anyon::open()?;
            let app = anyon.find(app)?;
            anyon.remove(&app, words.len() == 3)?;
            println!("Removed {}", app.name);
        }
        [] | ["help"] | ["--help"] | ["-h"] => println!("{HELP}"),
        _ => bail!("I don't understand that.\n\n{HELP}"),
    }
    Ok(())
}
