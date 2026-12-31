# Known issues

## Short dashes of older contents in Chromium windows (open)
Now and then a window of VS Code shows a few runs of exactly 16 pixels (one 64-byte line) that still have older contents. Seen on
the RTX 4060 with X11 under gamescope: 5 runs in one of 3 pictures while drawing on the GPU, up to 133 while drawing in software.
- Not the missing wait between processes: that was a separate bug, is fixed (IOSurface write tickets), and dashes were still seen.
- Not reproduced by `tests/surface_coherency.m` (GPU writes, CPU reads), `tests/surface_two_process.m` (another process reads) or
  `tests/surface_cpu_to_gpu.m` (CPU writes; Metal copy, OpenGL copy, OpenGL drawing).
- Possible cause, fixed on 26 December: the NVIDIA card accessed the memory of surfaces past the processor's cache, which left 64-byte lines
  of old contents (`iosurface_gpu_write` and two more tests showed it every time and pass now). In 4 pictures of VS Code with and
  4 without the fix, drawn in software, no dashes were seen, so it is not shown that this was the same fault.
- If they come back: find which path the window's process shows the surface by, and try with the `org.darlinghq.iosurface` `DMABuf` default off.

## Text positions of the layout manager (open)
`-[NSLayoutManager locationForGlyphAtIndex:]` gives positions in the text container; macOS gives them in the line fragment. Apps that add the two, for line numbers for
example, would draw in the wrong place.

## Surface tests that fail on this PC (open)
On the RTX 4060, the same before and after the fix of 27 December for stale surfaces:
- `iosurface_dmabuf_alignment.c` (6x `FAIL 186: buffer.size == allocSize`) and `iosurface_dmabuf_export.c` (2x `FAIL 156: buffer.size == IOSurfaceGetAllocSize(surface)`, 1x `FAIL 151: buffer.size <= IOSurfaceGetAllocSize(surface) - planeOffset`): not from our allocation change. Darling's `IOSurfaceObjC.m` (`kGPUGuardRows = 3` in `surfaceDataSize()` and `planeDMABuf()`) intentionally allocates 3 guard rows for llvmpipe past `allocSize`, so the exported DMA-BUF `buffer.size` is larger than `IOSurfaceGetAllocSize(surface)`. (Both also print `SKIP: no udmabuf size limit below 126 MiB`.)
- `iosurface_dmabuf.c` (`FAIL 321: !direct`, 3x on BGRA/RGBA/ARGB `GL_TEXTURE_RECTANGLE_ARB`): on RTX 4060, `GL_TEXTURE_RECTANGLE_ARB` reports `path dmabuf-rect-gpucopy` and sees the CPU write directly before `CGLLockContext` (the 2D, `420v`, rendering, and child-process checks all pass).
- `agl_surface_texture.c` (`FAIL line 332: quadIs(0, 0, 255)`, twice, reading `0,0,0`): still open; needs `-framework Carbon` to link.

## Symbols are drawn as one layer, and only those we have (open)
SwiftUI's `symbolEffect` moves, scales and fades the whole symbol; effects that work layer by layer (`variableColor`, `drawOn`, `drawOff`)
change its opacity instead. A symbol name without a drawing gives nil, as an unknown name does on macOS, and is written to the log once:
an app may show a gap there. Drawings come from Adwaita and Tabler Icons or are our own; Apple's list of names and its drawings are not used.

## Proxies of single connections (open)
URL sessions and web views use the proxies that a program sets (`connectionProxyDictionary`, `proxyConfigurations`). A connection of Network
(`NWConnection`) does not: `NWParameters.PrivacyContext.proxyConfigurations` is missing on purpose, as a program that sets one must not believe that
its traffic goes through it. Automatic proxy scripts (PAC) in `connectionProxyDictionary` are not run: such a session connects directly.

## What is missing around the camera (open)
Cameras of the PC are found, set up and read through PipeWire and the desktop's permission dialog. Seen working in Chrome and Firefox, with artificial
cameras (`fake_camera.py`) only: no real camera was connected to the PC this was made on.
- A size that no camera format has is not scaled to; the nearest format of the camera is used.
- A camera that is plugged in or out while a program runs is not announced to it.
- Microphones are not listed as capture devices, and `AVCaptureAudioDataOutput` and `AVCaptureMovieFileOutput` do nothing yet.
- The answer to the permission question is not kept between starts by us; whether the desktop asks again is up to its portal.
- `VTPixelTransferSession` converts 8-bit formats only, and between color matrices but not between primaries or transfer curves. `VTPixelRotationSession` is
  not implemented.

## Hover windows under Gamescope
Gamescope gives the focus to every window it manages that appears, also with `WM_HINTS.input = False`, and moves the
pointer to it. Its type (`_NET_WM_WINDOW_TYPE_TOOLTIP`, `_UTILITY`) makes no difference. Only an override-redirect window
is left alone, and that only if its size hints are fixed or it does not have exactly one child window
(`get_size_hints` in Gamescope's `src/steamcompmgr.cpp`, a rule for old full screen games).

So windows at the pop-up menu level or above without a title bar that cannot become key are override-redirect with a fixed
size hint (`appkit-x11-hover-panel.m`). An untitled panel that cannot become key at a lower level, such as the floating
one, is still managed and still takes the focus under Gamescope when it is shown.

## A signal handler that closes a descriptor can stop a thread inside `kevent()` (open)
`close()`, `dup()`, `dup2()` and `fcntl(F_DUPFD)` may be called from a signal handler and are safe against each other (`close_in_signal_handler.c`).
`kevent()` still is not: it holds the lock of its kqueue while it takes changes and hands out events, and a handler that closes a descriptor on that
thread waits for the same lock forever. A loop of `kevent()` with `EVFILT_USER` changes and a second thread that signals it stops within a second.
- Do not simply block signals around it as `close()` does: the `EVFILT_SIGNAL` filter blocks its signal inside `kevent()` for good, and giving the old
  mask back would undo that. The mask given back has to include what the filter added, in one step, or an event is lost.
- Tried on 30 December and taken back: signals blocked in `kevent()` and `kqueue()` around the locked parts but not around the wait, with the
  filter's signal kept in the mask. The loop above, 17 kqueue and signal tests and 2000 watched signals passed, but in the full release check
  programs of all kinds now and then waited forever at the start or at the end, on an idle PC. The cause was not found. Run the whole release
  check on any new try; the small tests do not show it.
