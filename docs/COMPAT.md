# App compatibility

What each app was seen to do on 2026-12-26 with the development engine: started on a hidden display, photographed after 14 to 50
seconds, no input given unless the table says so. "Draws" means that the named screen was there in the picture. Nothing beyond that screen was tried
unless the table says so, sound was not checked except for IINA, and nobody signed in anywhere.

| App | Made with | Seen |
|---|---|---|
| Obsidian | Electron | start screen draws (`--no-sandbox`) |
| Visual Studio Code | Electron | welcome page draws (`--no-sandbox`) |
| Signal | Electron | page with the QR code for linking draws (`--no-sandbox`) |
| Firefox | Gecko | window and "Welcome to Firefox" draw; the crash seen once in the layer renderer has a fix, but was too rare to show that it is gone |
| Clash Verge | Tauri (WebKit) | home page draws, a click opens the profiles page |
| Zed | GPUI (Metal) | empty editor draws |
| Godot | OpenGL/Metal | project manager draws |
| LÖVE | SDL | "no game" screen draws |
| osu!(lazer) | .NET, SDL | first-run setup draws |
| OpenRA (Dune 2000, Red Alert) | .NET, SDL | "Install Content" draws; no game data installed |
| Telegram | Qt | welcome page draws |
| KeePassXC | Qt | first-start question draws |
| Audacity 4 | Qt | plugin validation question draws |
| DBeaver | Java, SWT | splash and settings wizard draw; a label is missing and a button is white |
| Transmission | AppKit | welcome alert draws |
| IINA | AppKit, mpv | plays a test video, upright and at its proper speed, with sound; opens it as an argument, from its Open button and while it runs; pause, seeking and the controls work |
| Rectangle | AppKit | starts into the tray, no permission window any more; moving windows was not tried and is not expected to work |
| Ice | SwiftUI | question about updates draws |
| AltTab | AppKit | permission window draws with whole labels; a grey band stays, in a colour the app asks for itself; not used further |
| Stats | AppKit | runs in the menu bar only; its setup window was seen in an earlier run |
| Sublime Text | OpenGL | window draws, typing two lines of text works, opens files |
| RetroArch | Metal | main menu draws, the arrow keys move in it; no game was tried |
| LocalSend | Flutter (Metal) | all three pages draw and answer to clicks; tried without a network, so nothing was sent |
| Inkscape | GTK | welcome window and a new document draw, shapes can be drawn with the mouse, files open and keys work at once; its first window is very low |
| Jumpy | Bevy (Metal) | main menu draws, no game was played; started from its own folder, where it looks for its files |
| iTerm2 | AppKit, Metal | terminal draws, typed commands run in the shell |
| Blender | own toolkit (Metal) | opens; the interface and viewport draw; rotating, edit mode, extruding, wireframe and flat shading work; in the default Studio lighting the cube is black and grid lines show through it; Material Preview crashes; saving, rendering and sculpting were not tried |
| Maccy | SwiftUI, SwiftData | stops at start |

## What stops them, by cause

- **Launch order.** Inkscape stops when it is started with a file: AppKit hands over the file inside `finishLaunching`, before
  Inkscape has set itself up. Handed over after that call, the file opens.
- **Missing API.** Maccy: the SwiftData framework (59 symbols) and
  40 SwiftUI symbols, 14 of them required.
- **Blender** crashes in Material Preview: the shader compiler refuses 53 of its EEVEE libraries, for three gaps in C++ and Metal
  (member initialisers with several arguments, conversion operators that are no templates, the mip argument of `get_width` on a
  texture for writing), and Blender uses a shader without checking that it compiled.
- **Text layout.** `-[NSLayoutManager locationForGlyphAtIndex:]` gives positions in the text container; macOS gives them in the
  line fragment. Apps that add the two, for line numbers for example, would draw in the wrong place.
