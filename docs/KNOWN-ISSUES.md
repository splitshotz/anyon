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

## A surface redrawn by Metal and shown again can keep its old picture (OpenGL compositing, NVIDIA)
`quartzcore-layer-surface-gpu-redraw.m` fails in most runs, also with engines from before the test existed. What is known: the seed
changes and the layer uploads again; the surface's memory has the new pixels; OpenGL still draws the old ones. Locking and reading
the surface before it is shown makes the test pass each time (3 of 3); waiting 0.3 s does not (2 of 3).
