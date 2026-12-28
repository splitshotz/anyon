#!/usr/bin/env python3
"""The parts of tools/package.sh that look into files.
  assemble <package> <work dir> <ffmpeg> <repo>   take out what a user does not need, add the libraries that are really loaded, with their licences
  neutral  <package> <home>                       replace the builder's home folder in debug entries and messages, by a path of the same length
  check    <package> <home> <text>…               nothing personal inside, no library missing, nothing newer than the oldest system we support"""
import glob, hashlib, json, os, re, shutil, subprocess, sys

# Every desktop has these, and they must match its graphics drivers and display server, so they are never packed.
SYSTEM = re.compile(r"(lib(c|m|dl|rt|pthread|resolv|util|stdc\+\+|gcc_s|X\w+|X11-xcb|xcb|wayland-\w+|EGL|GL|GLX|OpenGL|GLdispatch"
                    r"|drm|fontconfig|freetype|dbus-1|z|expat|ICE|SM|uuid|xkbcommon|xkbcommon-x11|png16|pipewire-0\.3|pulse)|ld-linux-x86-64)\.so[.\d]*$")
# Loaded by name, so no file lists them as needed.
LOADED = ["libLLVM.so.21.1", "libjxl.so.0.11", "libjxl_threads.so.0.11", "libjpeg.so.8", "libtiff.so.6", "libgif.so.7",
          "libavcodec.so.62", "libavformat.so.62", "libavutil.so.60", "libswresample.so.6", "libswscale.so.9"]
OLDEST = {"GLIBC": (2, 39), "GLIBCXX": (3, 4, 33), "CXXABI": (1, 3, 15), "GCC": (14, 0, 0)}  # Ubuntu 24.04
# Not needed to run apps: headers for compilers. Not ours to hand out: Apple's sample programs, with Apple's artwork.
UNPACKED = ["Library/Developer", "Applications/Chess.app", "Applications/TextEdit.app"]
QML = ["QtCore", "QtQml", "QtQuick", "Qt/labs/folderlistmodel"]
NO_QML = {"Fusion", "Material", "Universal", "Imagine", "FluentWinUI3", "VirtualKeyboard", "Scene2D", "Scene3D", "Pdf", "Timeline", "tooling", "NativeStyle", "LocalStorage",
          "Particles", "designer", "Studio", "VectorImage"}
PLUGINS = ["platforms/libqxcb.so", "platforms/libqwayland*.so", "platforms/libqoffscreen.so", "wayland-*/*.so", "imageformats/libq{jpeg,svg,webp}.so", "iconengines/*.so", "xcbglintegrations/*.so",
           "platforminputcontexts/*.so", "platformthemes/libqxdgdesktopportal.so"]

def files(top):
    for d, _, names in os.walk(top):
        for n in names:
            if not os.path.islink(p := os.path.join(d, n)): yield p

def is_elf(p):
    with open(p, "rb") as f: return f.read(4) == b"\x7fELF"

def elf(p):
    o = subprocess.run(["readelf", "-dVW", p], capture_output=True, text=True, errors="replace").stdout
    needs = o.split("Version needs section")[-1] if "Version needs section" in o else ""
    return re.findall(r"\(NEEDED\).*\[(.*)\]", o), (re.findall(r"\(SONAME\).*\[(.*)\]", o) or [os.path.basename(p)])[0], re.findall(r"Name: ([A-Z]+)_([\d.]+)\s+Flags: (\w+)", needs)

def pack_libraries(roots, names, sources, to, origin):
    """Copies what the roots and names need into `to`, and gives the origins back."""
    os.makedirs(to, exist_ok=True); used = {}; todo = list(names)
    for r in roots: todo += elf(r)[0]
    while todo:
        n = todo.pop()
        if n in used or SYSTEM.match(n): continue
        src = next((p for s in sources if os.path.exists(p := f"{s}/lib/{n}")), None)
        if not src: sys.exit(f"package.py: no library {n} in {sources}")
        used[n] = src = os.path.realpath(src); shutil.copyfile(src, f"{to}/{n}"); os.chmod(f"{to}/{n}", 0o755)
        subprocess.run(["llvm-strip", "--strip-unneeded", f"{to}/{n}"], check=True); subprocess.run(["patchelf", "--set-rpath", "$ORIGIN", f"{to}/{n}"], check=True)
        todo += elf(src)[0]
    for r in roots: subprocess.run(["patchelf", "--set-rpath", origin(r), r], check=True)
    return used

def licences(used, x, to):
    """The licence files and a list of the conda packages that the used files come from."""
    rows = []
    for d in sorted(os.path.dirname(os.path.dirname(p)) for p in glob.glob(f"{x}/*/info/*/info/paths.json")):
        prefix = d.split("/info/")[0]
        with open(f"{d}/info/paths.json") as f: mine = {os.path.realpath(f"{prefix}/{p['_path']}") for p in json.load(f)["paths"]}
        if not mine & used: continue
        with open(f"{d}/info/about.json") as f: about = json.load(f)
        with open(f"{d}/info/index.json") as f: i = json.load(f)
        texts = f"{d}/info/licenses"
        if not os.path.isdir(texts) and i["name"] == "pango": texts = glob.glob(f"{x}/*/info/libglib-*/info/licenses")[0]  # its package has no text; both are LGPL 2.1
        shutil.copytree(texts, f"{to}/{i['name']}", dirs_exist_ok=True)
        home = about.get("dev_url") or about.get("home") or ""
        rows.append(f"| {i['name']} | {i['version']} | {about.get('license') or i.get('license')} | {home[0] if isinstance(home, list) else home} |")
    return sorted(set(rows))

def assemble(t, k, ffmpeg, repo):
    x = f"{k}/x"; d = f"{t}/engine/libexec/darling"; lib = f"{d}/usr/libexec/darling/lib"; app = f"{t}/app"; lic = f"{t}/licenses"
    for u in UNPACKED: shutil.rmtree(f"{d}/{u}")
    ours = [p for p in files(f"{t}/engine") if is_elf(p)]
    for p in ours: subprocess.run(["llvm-strip", "--strip-debug", p], check=True)
    dynamic = [p for p in ours if elf(p)[0]]
    used = pack_libraries(dynamic, LOADED, [ffmpeg, f"{x}/core", f"{x}/images", f"{x}/window"], lib, lambda r: "$ORIGIN/" + os.path.relpath(lib, os.path.dirname(r)))
    # the window
    q = f"{x}/window/lib/qt6"
    for n in ("bin", "lib"): os.makedirs(f"{app}/{n}")
    shutil.copy(f"{k}/window/anyon-app", f"{app}/bin"); shutil.copy(f"{repo}/target/release/anyon", f"{app}/bin")
    for g in PLUGINS:
        for one in ([g] if "{" not in g else [re.sub(r"\{.*\}", a, g) for a in re.search(r"\{(.*)\}", g)[1].split(",")]):
            if not (found := glob.glob(f"{q}/plugins/{one}")): sys.exit(f"package.py: no plug-in {one}")
            for p in found:
                to = f"{app}/plugins/{os.path.relpath(p, f'{q}/plugins')}"; os.makedirs(os.path.dirname(to), exist_ok=True); shutil.copy(p, to)
    for m in QML: shutil.copytree(f"{q}/qml/{m}", f"{app}/qml/{m}", ignore=lambda _, names: [n for n in names if n in NO_QML or n.endswith((".qmltypes", ".a", ".prl"))])
    os.makedirs(f"{app}/tools"); shutil.copy(f"{x}/tools/bin/7zz", f"{app}/tools/7z"); shutil.copy(f"{x}/tools/bin/bsdtar", f"{app}/tools")
    with open(f"{app}/bin/qt.conf", "w") as f: f.write("[Paths]\nPrefix = ..\nPlugins = plugins\nQmlImports = qml\n")
    binaries = [p for p in files(app) if is_elf(p)]
    for p in binaries: subprocess.run(["llvm-strip", "--strip-unneeded", p], check=True)
    used |= pack_libraries(binaries, [], [f"{x}/tools", f"{x}/window"], f"{app}/lib", lambda r: "$ORIGIN/" + os.path.relpath(f"{app}/lib", os.path.dirname(r)))
    os.makedirs(f"{app}/share"); shutil.copy(f"{repo}/ui/anyon.svg", f"{app}/share"); shutil.copy(f"{repo}/ui/share/anyon.desktop", f"{app}/share"); shutil.copy(f"{repo}/ui/share/anyon-mime.xml", f"{app}/share")
    # licences
    os.makedirs(lic); shutil.copy(f"{repo}/LICENSE", f"{lic}/Anyon-GPL-3.0.txt")
    rows = licences(set(used.values()) | {os.path.realpath(p) for p in (f"{q}/plugins/platforms/libqxcb.so", f"{x}/tools/bin/7zz")}, x, f"{lic}/libraries")
    shutil.copytree(next(iter(glob.glob(f"{x}/source/ffmpeg-*"))), f"{lic}/libraries/ffmpeg", ignore=lambda p, names: [n for n in names if not n.startswith(("COPYING", "LICENSE"))])
    rows.append("| ffmpeg | 8.1.2 | GPL-3.0-or-later (built with x264 and x265) | https://ffmpeg.org |")
    crates(repo, f"{lic}/manager"); engine_licences(f"{repo}/engine", f"{lic}/engine.txt")
    with open(f"{lic}/README.md", "w") as f:
        f.write("""# Licences and sources
Anyon is free software under the GNU General Public License, version 3 or later (`Anyon-GPL-3.0.txt`), without any warranty. Not connected with Apple.

**Source code.** Everything of this release is built from https://github.com/splitshotz/anyon at the commit named in the file `VERSION`: `tools/setup.sh` gets the
engine's source (Darling and its parts at fixed versions, with our changes from `patches/`), `tools/package.sh` makes this package. The sources of the libraries under the
GPL (FFmpeg, x264, x265) are in the file `anyon-…-library-sources.tar` on the page of the release; those of all others are at the addresses below, in the version named.

- `engine.txt`: the licences of Darling and all parts of the engine.
- `manager/`: the licences of the Rust libraries in `anyon`.
- `libraries/`: the licences of the libraries packed beside them. The files are conda-forge's (https://conda-forge.org), FFmpeg is built by us. You may replace each one by your own build:
  they are ordinary shared libraries in `app/lib` and `engine/libexec/darling/usr/libexec/darling/lib`.

| Library | Version | Licence | Source |
|---|---|---|---|
""" + "\n".join(rows) + "\n")

LICENCE = re.compile(r"^(licen[sc]e|copying|notice|copyright|apple_license)([-_.].*)?$", re.I)
def crates(repo, to):
    m = json.loads(subprocess.run(["cargo", "metadata", "--format-version=1", "--filter-platform=x86_64-unknown-linux-gnu"], cwd=repo, capture_output=True, check=True).stdout)
    for p in m["packages"]:
        if not p["source"]: continue
        os.makedirs(o := f"{to}/{p['name']}-{p['version']}"); src = os.path.dirname(p["manifest_path"])
        with open(f"{o}/ABOUT", "w") as f: f.write(f"{p['name']} {p['version']}, {p['license']}, {p['repository']}\n")
        for n in os.listdir(src):
            if LICENCE.match(n) and os.path.isfile(f"{src}/{n}"): shutil.copyfile(f"{src}/{n}", f"{o}/{n}")

def engine_licences(engine, to):
    texts = {}
    for d, dirs, names in os.walk(engine):
        dirs[:] = [n for n in dirs if n not in (".git", "build", "tests", "test", "LayoutTests", "JSTests")]
        for n in names:
            if LICENCE.match(n) and not n.endswith((".c", ".h", ".m", ".py", ".html", ".rb", ".pl")) and os.path.isfile(p := f"{d}/{n}") and os.path.getsize(p) < 300000:
                with open(p, "rb") as f: t = f.read()
                texts.setdefault(hashlib.sha256(b" ".join(t.split())).digest(), (t.decode("utf-8", "replace"), []))[1].append(os.path.relpath(p, engine))
    if len(texts) < 50: sys.exit(f"package.py: only {len(texts)} licences found in {engine}")
    with open(to, "w") as f:
        f.write("The licences of the engine's parts. Each text once, after the files of the source tree that hold it.\n")
        for t, where in sorted(texts.values(), key=lambda v: v[1][0]):
            f.write("\n" + "=" * 100 + "\n" + "\n".join(sorted(where)) + "\n" + "=" * 100 + "\n" + t)

def neutral(t, home):
    old = home.encode(); new = (b"/usr/src/anyon" + b"_" * len(old))[:len(old)]; count = 0
    for p in files(t):
        with open(p, "rb") as f: b = f.read()
        if old not in b: continue
        count += 1; mode = os.stat(p).st_mode; os.chmod(p, mode | 0o200)
        with open(p, "wb") as f: f.write(b.replace(old, new))
        os.chmod(p, mode)
    print(f"{count} files named the builder's home folder")

def check(t, home, *texts):
    bad = []; account = os.path.basename(home)
    words = [w.encode() for w in {home, account, *texts} if w]
    have = {}
    for d, dirs, names in os.walk(t):
        for n in dirs + names:
            p = f"{d}/{n}"; r = os.path.relpath(p, t)
            if any(w in r.encode() for w in words): bad.append(f"{r}: personal name in the path")
            if os.path.islink(p):
                if any(w in os.readlink(p).encode() for w in words): bad.append(f"{r}: link to {os.readlink(p)}")
                continue
            if os.path.isdir(p): continue
            with open(p, "rb") as f: b = f.read()
            low = b.lower()
            for w in words:
                if w.lower() in low: bad.append(f"{r}: holds {'the account name' if w == account.encode() else 'personal data'}")
            if b[:4] == b"\x7fELF":
                need, _, versions = elf(p); have[p] = need
                for kind, v, flags in versions:
                    if kind in OLDEST and tuple(map(int, v.split("."))) > OLDEST[kind] and flags != "WEAK": bad.append(f"{r}: needs {kind}_{v}")
    beside = {os.path.basename(p) for p in have}
    for p, need in have.items():
        bad += [f"{os.path.relpath(p, t)}: needs {n}, which is neither packed nor on every desktop" for n in need if n not in beside and not SYSTEM.match(n)]
    if bad: sys.exit("package.py: not fit to publish:\n" + "\n".join(sorted(set(bad))[:60]) + f"\n{len(set(bad))} findings")
    print(f"checked: {len(have)} Linux programs and libraries, nothing personal")

if __name__ == "__main__": {"assemble": assemble, "neutral": neutral, "check": check}[sys.argv[1]](*sys.argv[2:])
