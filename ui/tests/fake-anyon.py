#!/usr/bin/env python3
"""The part of the manager's command line used by the window test."""
import json
import os
from pathlib import Path
from select import select
import sys

home = Path(os.environ["ANYON_HOME"])
app = {"id": "org.example.test", "name": "Test App", "args": "", "hide_nvidia": True}
args = sys.argv[1:]


def say(**result):
    print(json.dumps(result), flush=True)


def phase():
    if (home / "running").exists():
        return "running"
    if (home / "installed").exists():
        return "stopped"
    return None


if args == ["--json", "watch"]:
    previous = ""
    while True:
        limited = (home / "limited").exists()
        current = phase(), limited
        if current != previous:
            say(engine=True, apps=[dict(app, phase=phase(), missing=["ExtensionKit"] if limited else [])] if phase() else [])
            previous = current
        if select([sys.stdin], [], [], 0.02)[0]:
            break  # Backend closed the pipe
elif args == ["--json", "install", str(home / "Test App.app")] and not phase():
    (home / "installed").touch()
    say(installed=app)
elif args == ["run", "--log", app["id"]] and phase() == "stopped":
    (home / "running").touch()
elif args[:3] == ["--json", "set", app["id"]] and "--args" in args:
    (home / "args").write_text(args[args.index("--args") + 1])
    say(set=app["id"])
elif args == ["--json", "log", app["id"]]:
    say(log="dyld: warning")
elif args == ["--json", "remove", app["id"]] and phase() == "running":
    (home / "installed").unlink()
    (home / "running").unlink()
    say(removed=app["id"])
else:
    say(error=f"Unexpected command {args} in state {phase()}")
    sys.exit(1)
