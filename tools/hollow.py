#!/usr/bin/env python3
"""Finds functions of ours that do nothing: an empty body, a constant answer, only a log line, or an argument never looked at.

    tools/hollow.py [part ...]        everything our changes add, compared with patches/versions
    tools/hollow.py --all dir ...     every function in these directories, whoever wrote it
    tools/hollow.py --stubs [engine]  compiled stub functions and stub-only ObjC classes in an engine

A hit is a question, not a verdict: "no flash" is the right answer for a webcam. See CONTRIBUTING.md on made-up results."""
import os, pathlib, re, subprocess, sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
ENGINE = ROOT / "engine"
CODE = {".c", ".cc", ".cpp", ".h", ".hpp", ".m", ".mm", ".swift"}
SKIP = re.compile(r"(^|/)(tests?|Tests|clapack|vendor|third_party)/")
WORDS = re.compile(r"\b(TODO|FIXME|XXX|HACK|stub(?:bed)?|unimplemented|not implemented|not yet implemented|pretend|fake|for now|placeholder answer)\b|NSUnimplemented|STUB\b", re.I)
CONSTANT = r"(?:\(\s*[\w\s*]+\)\s*)?(?:-?\d[\w.]*|YES|NO|true|false|nil|Nil|NULL|nullptr|\[\]|\"\"|@\"[^\"]*\"|@\[\]|@\{\}|@\d+|kCF\w+|noErr|k\w+(?:Success|NoErr|NoError)|\w+_SUCCESS|NS(?:Zero\w+|NotFound)|\{\s*\}|\.\w+|self|\w+\(\s*\))"
LOG = r"(?:NSLog|os_log\w*|printf|fprintf|fputs|puts|NSUnimplemented\w+|STUB|print|\(void\)\s*\w+|assert)\b[^;\n]*;?"
HOLLOW = re.compile(rf"^(?:\s*(?:{LOG}|\(void\)\s*\w+\s*;))*\s*(?:(?:return\b\s*)?(?:{CONSTANT})?\s*;?)?\s*$")
KEYWORDS = {"if", "for", "while", "switch", "catch", "else", "do", "return", "enum", "struct", "class", "union", "namespace", "extern", "guard", "extension", "protocol", "try", "synchronized", "autoreleasepool", "interface", "implementation", "import"}


def git(path, *args):
    return subprocess.run(["git", "-C", str(path), *args], capture_output=True, text=True, errors="replace", check=True).stdout


def blank(text):
    """The text with comments and the insides of strings replaced by spaces, so that braces can be counted."""
    def space(m):
        s = m.group(0)
        if s[0] == '"' and len(s) > 1:
            return '"' + re.sub(r"[^\n]", "_", s[1:-1]) + '"'
        return re.sub(r"[^\n]", " ", s)
    return re.sub(r'//[^\n]*|/\*.*?\*/|"(?:\\.|[^"\\\n])*"|\'(?:\\.|[^\'\\\n])\'', space, text, flags=re.S)


def bodies(code):
    """(offset of the head, head, body) of everything in braces that holds no braces of its own."""
    for m in re.finditer(r"\{([^{}]*)\}", code):
        start = max(code.rfind(c, 0, m.start()) for c in ";}{") + 1
        head = re.sub(r"^\s*(#[^\n]*\n\s*)*", "", code[start:m.start()])
        yield start + code[start:m.start()].find(head[:1] or "{"), re.sub(r"\s+", " ", head).strip(), m.group(1)


def functions_with_blocks(code):
    """(offset, head, body) of every function-like head, whatever its body holds."""
    for m in re.finditer(r"\{", code):
        start = max(code.rfind(c, 0, m.start()) for c in ";}{") + 1
        raw = re.sub(r"^\s*(#[^\n]*\n\s*)*", "", code[start:m.start()])
        head, depth, end = re.sub(r"\s+", " ", raw).strip(), 0, m.start()
        while end < len(code):
            depth += {"{": 1, "}": -1}.get(code[end], 0)
            if depth == 0:
                break
            end += 1
        yield m.start() - len(raw), head, code[m.start() + 1:end]


def unused(head, body, swift):
    """The names of the arguments that the body never mentions."""
    if swift:
        if not re.search(r"\b(func|init)\b", head) or "(" not in head:
            return []
        part, names, depth = head[head.index("("):], [], 0
        for m in re.finditer(r"[(\[<{]|[)\]>}]|(?:(\w+)\s+)?(\w+)\s*:", part):
            if m.group(2) is None:
                depth += 1 if m.group(0) in "([<{" else -1
                if depth <= 0 and m.group(0) == ")":
                    break
            elif depth == 1:
                names.append(m.group(2))
    elif re.match(r"[-+]\s*\(", head):
        names = re.findall(r":\s*\((?:[^()]|\([^()]*\))*\)\s*(\w+)", head)
    else:
        inside = re.search(r"\(([^()]*)\)[^()]*$", head)
        names = [w for w in (re.sub(r"\[.*", "", a).strip().split(" ")[-1].strip("*&") for a in inside.group(1).split(",")) if re.match(r"[A-Za-z_]\w*$", w)] if inside else []
        names = [n for n in names if n not in ("void", "int", "...")]
    return [n for n in names if not re.search(rf"\b{n}\b", body)]


def is_function(head, swift):
    word = re.match(r"[@\s]*(\w+)", head)
    if not head or word and word.group(1) in KEYWORDS or head.endswith("="):
        return False
    if swift:
        return bool(re.search(r"\b(func|init|var|subscript|deinit)\b", head)) and "=" not in head.split("(")[0]
    return bool(re.match(r"[-+]\s*(\(|\w)", head)) or bool(re.search(r"\w\s*\([^;=]*\)\s*(const|noexcept|override|__attribute__.*)*$", head) and re.match(r"[\w:*&<>,\s~]+\(", head) and "^" not in head)


def scan(file, name, added):
    text = file.read_text(errors="replace")
    code, lines = blank(text), text.split("\n")
    swift, hits = file.suffix == ".swift", {}
    for at, head, body in bodies(code):
        line = code.count("\n", 0, at) + 1
        last = line + code.count("\n", at, code.find("}", at)) if "}" in code[at:] else line
        if is_function(head, swift) and HOLLOW.match(body) and (added is None or added & set(range(line, last + 1))):
            hits[line] = ("body", head[-110:] + " { " + re.sub(r"\s+", " ", body).strip()[:80] + " }")
    for at, head, body in functions_with_blocks(code):
        line = code.count("\n", 0, max(at, 0)) + 1
        last = line + (head + body).count("\n") + 1
        if is_function(head, swift) and (added is None or added & set(range(line, last))) and (names := unused(head, body, swift)):
            hits.setdefault(line, ("unused", ", ".join(names) + " in " + head[-150:]))
    for i, text_line in enumerate(lines, 1):
        if (added is None or i in added) and WORDS.search(text_line):
            hits.setdefault(i, ("word", text_line.strip()[:170]))
    for line in sorted(hits):
        print(f"{name}:{line} [{hits[line][0]}] {hits[line][1]}")
    return len(hits)


def added_lines(diff):
    files, now, line = {}, None, 0
    for row in diff.split("\n"):
        if row.startswith("+++ "):
            now = files.setdefault(row[6:], set()) if row.startswith("+++ b/") else None
        elif m := re.match(r"@@ -\S+ \+(\d+)(?:,(\d+))? @@", row):
            if now is not None:
                now.update(range(int(m[1]), int(m[1]) + int(m[2] or 1)))
    return files


_MACHO_MAGIC = (b"\xcf\xfa\xed\xfe", b"\xca\xfe\xba\xbe")
_BIN_STUB_PATTERNS = (
    re.compile(rb"STUB:\s*([A-Za-z_][A-Za-z0-9_]*)\s+called\x00"),
    re.compile(rb"Stub called:\s*([A-Za-z_][A-Za-z0-9_]*)\x00"),
    re.compile(rb"Accelerate:\s*([A-Za-z_][A-Za-z0-9_]*)\s+is not implemented\n\x00"),
)
_OBJC_IMPL_RE = re.compile(r"@implementation\s+(\w+)(?:\s*\([^)]*\))?(.*?)@end", re.S)
_OBJC_SEL_RE = re.compile(r"^\s*[-+]\s*\([^)]+\)\s*(\w+:?)", re.M)
_OBJC_FWD_SELS = {"methodSignatureForSelector:", "forwardInvocation:"}


def engine_stubs(engine_dir=None):
    """Return (dylib_stubs, objc_stub_classes) for the given engine directory.

    dylib_stubs maps realpath(macho) -> set of Mach-O symbol names ('_<name>') whose
    compiled binary contains a generated stub or Accelerate 'not implemented' string.
    objc_stub_classes is the set of public ObjC classes whose only implemented methods
    are methodSignatureForSelector:/forwardInvocation: logging a stub call.
    """
    eng = pathlib.Path(engine_dir or os.environ.get("ANYON_ENGINE") or (pathlib.Path.home() / ".local/share/anyon/engines/dev"))
    root = eng / "libexec/darling"
    dylib_stubs = {}
    for sub in ("usr/lib", "System/Library"):
        top = root / sub
        if not top.is_dir():
            continue
        for dirpath, dirnames, filenames in os.walk(top):
            if "PrivateFrameworks" in dirnames:
                dirnames.remove("PrivateFrameworks")
            if "/PrivateFrameworks/" in dirpath or dirpath.endswith("/PrivateFrameworks"):
                continue
            for fn in filenames:
                p = os.path.join(dirpath, fn)
                if os.path.islink(p) or not os.path.isfile(p):
                    continue
                try:
                    with open(p, "rb") as h:
                        head = h.read(8)
                        if head[:4] not in _MACHO_MAGIC or (head[0] == 0xca and head[4:8] >= b"\0\0\0\x20"):
                            continue
                        data = head + h.read()
                except OSError:
                    continue
                found = set()
                for pat in _BIN_STUB_PATTERNS:
                    for m in pat.finditer(data):
                        found.add("_" + m.group(1).decode("ascii", "ignore"))
                if found:
                    dylib_stubs[os.path.realpath(p)] = found

    objc_stub_classes = set()
    non_stub_classes = set()
    src_root = ENGINE / "src"
    if src_root.is_dir():
        for dirpath, dirnames, filenames in os.walk(src_root):
            dirnames[:] = [d for d in dirnames if d not in ("private-frameworks", "tests", "test", "Tests", "dev-stubs")]
            for fn in filenames:
                if not fn.endswith((".m", ".mm")):
                    continue
                p = os.path.join(dirpath, fn)
                try:
                    txt = pathlib.Path(p).read_text(errors="replace")
                except OSError:
                    continue
                if "@implementation" not in txt:
                    continue
                for m in _OBJC_IMPL_RE.finditer(txt):
                    cls, body = m.group(1), m.group(2)
                    sels = _OBJC_SEL_RE.findall(body)
                    if not sels:
                        continue
                    if set(sels) <= _OBJC_FWD_SELS and ("Stub called" in body or "STUB" in body):
                        objc_stub_classes.add(cls)
                    else:
                        non_stub_classes.add(cls)
    objc_stub_classes -= non_stub_classes
    return dylib_stubs, objc_stub_classes


def main(args):
    count = 0
    if args[:1] == ["--stubs"]:
        eng = args[1] if len(args) > 1 else None
        dylib_stubs, objc_stub_classes = engine_stubs(eng)
        rows = set()
        for path, syms in dylib_stubs.items():
            base = os.path.basename(path)
            for sym in syms:
                rows.add(f"func\t{base}\t{sym.lstrip('_')}")
        for cls in objc_stub_classes:
            rows.add(f"class\t\t{cls}")
        for row in sorted(rows):
            print(row)
        print(f"{len(dylib_stubs)} stub-bearing binaries, {len(rows) - len(objc_stub_classes)} func entries, {len(objc_stub_classes)} stub-only classes", file=sys.stderr)
        return
    if args[:1] == ["--all"]:
        for top in args[1:]:
            for file in sorted(pathlib.Path(top).rglob("*")):
                if file.suffix in CODE and file.is_file() and not SKIP.search(str(file)):
                    count += scan(file, str(file), None)
    else:
        for row in (ROOT / "patches/versions").read_text().split("\n"):
            if not row.strip():
                continue
            path, base = row.split()[:2]
            part = "darling" if path == "." else path.split("/")[-1]
            if args and part not in args or not (ENGINE / path).is_dir():
                continue
            diff = git(ENGINE / path, "diff", "-U0", "--ignore-submodules", "--no-ext-diff", base)
            for name, added in sorted(added_lines(diff).items()):
                file = ENGINE / path / name
                if file.suffix in CODE and file.is_file() and not SKIP.search(name):
                    count += scan(file, f"{part} {name}", added)
    print(f"{count} to look at", file=sys.stderr)


if __name__ == "__main__":
    main(sys.argv[1:])
