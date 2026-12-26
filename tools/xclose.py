#!/usr/bin/env python3
"""xclose.py: ask every shown window of the X display $DISPLAY to close, the way a desktop's own close button does (WM_DELETE_WINDOW)."""
from ctypes import *
X = CDLL("libX11.so.6"); X.XOpenDisplay.restype = c_void_p; X.XDefaultRootWindow.restype = c_ulong; X.XInternAtom.restype = c_ulong
class Message(Structure):
    _fields_ = [("type", c_int), ("serial", c_ulong), ("sent", c_int), ("display", c_void_p), ("window", c_ulong), ("message", c_ulong), ("format", c_int),
                ("data", c_long * 5), ("pad", c_long * 12)]
class Attr(Structure):
    _fields_ = [("x", c_int), ("y", c_int), ("w", c_int), ("h", c_int), ("border", c_int), ("depth", c_int), ("visual", c_void_p), ("root", c_ulong),
                ("cls", c_int), ("bitg", c_int), ("wing", c_int), ("store", c_int), ("planes", c_ulong), ("pixel", c_ulong), ("under", c_int),
                ("cmap", c_ulong), ("inst", c_int), ("map", c_int), ("pad", c_long * 8)]
handler = CFUNCTYPE(c_int, c_void_p, c_void_p)(lambda d, e: 0); X.XSetErrorHandler(handler)
d = c_void_p(X.XOpenDisplay(None)); protocols = X.XInternAtom(d, b"WM_PROTOCOLS", 0); delete = X.XInternAtom(d, b"WM_DELETE_WINDOW", 0)
r = c_ulong(); p = c_ulong(); kids = POINTER(c_ulong)(); n = c_uint()
X.XQueryTree(d, c_ulong(X.XDefaultRootWindow(d)), byref(r), byref(p), byref(kids), byref(n))
for w in kids[:n.value]:
    name = c_char_p(); atoms = POINTER(c_ulong)(); k = c_int()
    a = Attr(); X.XGetWindowAttributes(d, c_ulong(w), byref(a))
    if a.map != 2 or not X.XGetWMProtocols(d, c_ulong(w), byref(atoms), byref(k)) or delete not in atoms[:k.value]: continue
    X.XFetchName(d, c_ulong(w), byref(name)); print(f"closing {w:#x} {(name.value or b'').decode(errors='replace')}")
    m = Message(type=33, window=w, message=protocols, format=32); m.data[0] = delete
    X.XSendEvent(d, c_ulong(w), 0, c_long(0), byref(m))
X.XSync(d, 0)
