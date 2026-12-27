#!/usr/bin/env python3
"""<old engine> <new engine>: functions and classes that a library of the old one exports and no library of the new one does.
Run it after `engine.sh adopt`: a merge can drop a function without any error. Swift names are printed readable."""
import collections, os, subprocess, sys
from concurrent.futures import ProcessPoolExecutor
sys.path.insert(0, os.path.dirname(__file__))
from macho_syms import MachO

def exports(path):
    try: return path, set(MachO(path).exports())
    except Exception: return path, set()

def engine(root):
    root = os.path.join(root, 'libexec/darling'); files = []
    for top in ('System/Library', 'usr/lib'):
        for folder, _, names in os.walk(os.path.join(root, top)):
            for name in names:
                p = os.path.join(folder, name)
                if not os.path.islink(p) and os.path.getsize(p) > 4096:
                    with open(p, 'rb') as f:
                        if f.read(4) in (b'\xcf\xfa\xed\xfe', b'\xca\xfe\xba\xbe'): files.append(p)
    with ProcessPoolExecutor() as pool:
        return {os.path.relpath(p, root): e for p, e in pool.map(exports, files, chunksize=8)}

if __name__ == '__main__':
    if len(sys.argv) != 3: sys.exit(__doc__)
    old, new = engine(sys.argv[1]), engine(sys.argv[2])
    everywhere = set().union(*new.values()); lost = collections.defaultdict(list); seen = set()
    for lib, names in sorted(old.items()):
        for n in names - everywhere - seen:
            seen.add(n); lost[lib].append(n)
    text = '\n'.join(f'{len(v):5} {k}\n' + '\n'.join('        ' + n for n in sorted(v)) for k, v in sorted(lost.items(), key=lambda x: -len(x[1])))
    demangle = os.path.expanduser('~/.local/share/anyon/buildtools/swift/usr/bin/swift-demangle')
    if os.path.exists(demangle): text = subprocess.run([demangle, '--simplified'], input=text.replace(' _$s', ' $s'), capture_output=True, text=True).stdout
    print(text); print(f'{len(seen)} lost, {len(set().union(*new.values()) - set().union(*old.values()))} new')
