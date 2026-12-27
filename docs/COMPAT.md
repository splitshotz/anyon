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
| Blender | own toolkit (Metal) | opens; the interface and viewport draw; rotating, edit mode, extruding, wireframe and flat shading work; so do the default Studio lighting, Material Preview and rendering a picture to a file with EEVEE (shadows and reflections looked right); Cycles, saving and sculpting were not tried |
| Maccy | SwiftUI, SwiftData | stops at start |

## As native Wayland programs

The table above was made through X11. On a desktop with Wayland Anyon talks to it directly, and `tools/hyprshot.sh` tries that on a hidden Hyprland.
Until 26 December every app that drew a window of its own ended there on an NVIDIA card ("format + modifier pair is not supported"). Since that is fixed:

- Draw: Zed, Visual Studio Code, Obsidian, Audacity, Godot, IINA, LÖVE, Transmission, Telegram, Firefox, osu!, KeePassXC, Sublime Text, Signal, Blender,
  Inkscape. The Electron apps ran without `--no-sandbox`.
- Do not work yet: LocalSend (menu bar, and a black window under it) and iTerm2 (ends at its first drawing).
- Rectangle and Stats run and have no window, as intended; their tray icon was not looked at.

## Popular apps, first start

Apps nobody had tried with Anyon before, downloaded and started once with no settings, through X11, 26 December.

| App | Made with | Seen |
|---|---|---|
| Claude, Postman, CC Switch, Grok Build, OpenCode, Discord | mostly Electron | the first window draws; nobody signed in. Postman asks to be moved to the Applications folder |
| Spotify | Chromium (CEF) | login page draws, after three fixes this test led to |
| Chrome | Chromium | stays open, its first window is black |
| LibreOffice | own toolkit | ends with "Unspecified Application Error" |
| Ghostty | SwiftUI, AppIntents | does not start: 51 symbols are missing |

## What stops them, by cause

- **Launch order.** Inkscape stops when it is started with a file: AppKit hands over the file inside `finishLaunching`, before
  Inkscape has set itself up. Handed over after that call, the file opens.
- **Missing API.** Maccy: the SwiftData framework (59 symbols) and
  40 SwiftUI symbols, 14 of them required.
- **Text layout.** `-[NSLayoutManager locationForGlyphAtIndex:]` gives positions in the text container; macOS gives them in the
  line fragment. Apps that add the two, for line numbers for example, would draw in the wrong place.
