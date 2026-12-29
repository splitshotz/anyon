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
On the RTX 4060, the same before and after the fix of 27 December for stale surfaces: `agl_surface_texture.c` (line 332, a texture does not
turn blue), `iosurface_dmabuf.c` (line 321), `iosurface_dmabuf_export.c` and `iosurface_dmabuf_alignment.c` (the size of the exported
buffer is not the size of the surface). Not looked into yet; whether the sizes come from our own change to the allocation is the first thing to check.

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

## Hover windows can steal focus under Gamescope (open)
In a headless X11 run, hovering over a checkbox for about 300 ms opened a small transient window. Gamescope moved
focus and the pointer to that window, then returned focus to the dialog with the pointer in a different place.
The jump happened even without a button press. A click before the hover window appeared toggled the checkbox.

Reproduced without AppKit using Xlib. With a dialog focused, map a transient window beside the pointer with
`WM_HINTS.input = False`, then destroy it. The pointer moved from (403, 250) to (538, 331) to (340, 132) for both
`_NET_WM_WINDOW_TYPE_UTILITY` and `_NET_WM_WINDOW_TYPE_TOOLTIP`. With an override-redirect tooltip it stayed at
(403, 250) and the dialog kept focus. Changing the type alone was insufficient. Ordinary panels may need the
window manager for keyboard focus, so the distinction between a panel and a tooltip matters. Other compositors
were not checked.
