#!/usr/bin/env python3
"""xtree.py: print the windows of the X display $DISPLAY as a tree, with position in the parent, size and whether each is mapped."""
from ctypes import *
X = CDLL("libX11.so.6"); X.XOpenDisplay.restype = c_void_p
class Attr(Structure):
    _fields_ = [("x", c_int), ("y", c_int), ("w", c_int), ("h", c_int), ("border", c_int), ("depth", c_int), ("visual", c_void_p), ("root", c_ulong),
                ("cls", c_int), ("bitg", c_int), ("wing", c_int), ("store", c_int), ("planes", c_ulong), ("pixel", c_ulong), ("under", c_int),
                ("cmap", c_ulong), ("inst", c_int), ("map", c_int), ("pad", c_long * 8)]
handler = CFUNCTYPE(c_int, c_void_p, c_void_p)(lambda d, e: 0); X.XSetErrorHandler(handler)
d = c_void_p(X.XOpenDisplay(None)); X.XDefaultRootWindow.restype = c_ulong
def show(w, depth):
    a = Attr(); name = c_char_p(); r = c_ulong(); p = c_ulong(); kids = POINTER(c_ulong)(); n = c_uint()
    if not X.XGetWindowAttributes(d, c_ulong(w), byref(a)): return
    X.XFetchName(d, c_ulong(w), byref(name))
    if a.w > 1: print("  " * depth + f"{w:#x} {a.x},{a.y} {a.w}x{a.h} {('unmapped', 'unviewable', 'shown')[a.map]} {(name.value or b'').decode(errors='replace')}")
    if X.XQueryTree(d, c_ulong(w), byref(r), byref(p), byref(kids), byref(n)):
        for i in range(n.value): show(kids[i], depth + 1)
show(X.XDefaultRootWindow(d), 0)
