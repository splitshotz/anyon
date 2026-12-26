# App compatibility

What each app was seen to do on 2026-12-26 with the development engine: started on a hidden display, photographed after 14 to 50
seconds, no input given unless the table says so. "Draws" means that the named screen was there in the picture. Nothing beyond that screen was tried
unless the table says so, sound was not checked, and nobody signed in anywhere.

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
| IINA | AppKit, mpv | start window draws; started with a video file it shows no window |
| Rectangle | AppKit | permission window draws |
| Ice | SwiftUI | permission window draws |
| AltTab | AppKit | permission window draws, with a grey band, and the "Quit" button's label cut off |
| Stats | AppKit | runs in the menu bar only; its setup window was seen in an earlier run |
| Sublime Text | OpenGL | window draws, typing two lines of text works; the first menu is called "Apple Menu" |
| RetroArch | Metal | main menu draws, the arrow keys move in it; no game was tried |
| LocalSend | Flutter (Metal) | menu bar draws, window empty |
| Inkscape | GTK | window black |
| iTerm2 | AppKit, Metal | terminal draws, typed commands run in the shell |
| Blender | own toolkit | stops at start |
| Maccy | SwiftUI, SwiftData | stops at start |

## What stops them, by cause

- **Graphics.** LocalSend: a Metal shader does not compile. Inkscape: black, with nothing in its log; cause not known.
- **Missing API.** Maccy: the SwiftData framework (59 symbols) and
  40 SwiftUI symbols, 14 of them required.
- **Blender** finds no graphics backend and stops. Probably, by its public source, because it wants a Metal device with argument
  buffers of tier 2 and barycentric coordinates in shaders; the engine's Metal reports neither.
- **IINA** starts with a file and opens no window; cause not known.
- **Text layout.** `-[NSLayoutManager locationForGlyphAtIndex:]` gives positions in the text container; macOS gives them in the
  line fragment. Apps that add the two, for line numbers for example, would draw in the wrong place.
