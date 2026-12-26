# App compatibility

What each app was seen to do on 2026-12-26 with the development engine: started on a hidden display, photographed after 14 to 50
seconds, no input given. "Draws" means that the named screen was there in the picture. Nothing beyond that screen was tried
unless the table says so, sound was not checked, and nobody signed in anywhere.

| App | Made with | Seen |
|---|---|---|
| Obsidian | Electron | start screen draws (`--no-sandbox`) |
| Visual Studio Code | Electron | welcome page draws (`--no-sandbox`) |
| Signal | Electron | page with the QR code for linking draws (`--no-sandbox`) |
| Firefox | Gecko | window and "Welcome to Firefox" draw; crashed once in the layer renderer under a tracer |
| Clash Verge | Tauri (WebKit) | home page draws; animations of the page are lost (see below) |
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
| IINA | AppKit, mpv | start window draws; nothing was played |
| Rectangle | AppKit | permission window draws |
| Ice | SwiftUI | permission window draws |
| AltTab | AppKit | permission window draws, with a grey band, and the "Quit" button's label cut off |
| Stats | AppKit | runs in the menu bar only; its setup window was seen in an earlier run |
| Sublime Text | OpenGL | window draws, contents upside down |
| RetroArch | Metal | menu bar draws, window empty |
| LocalSend | Flutter (Metal) | menu bar draws, window empty |
| Inkscape | GTK | window black |
| iTerm2 | AppKit | stops at start |
| Blender | own toolkit | stops at start |
| Maccy | SwiftUI, SwiftData | stops at start |

## What stops them, by cause

- **Graphics.** LocalSend: a Metal shader does not compile. RetroArch: the window stays empty although it renders.
  Sublime Text: upside down. Inkscape: black, with nothing in its log; cause not known.
- **`preferredFrameRateRange` of `CAAnimation` is missing.** WebKit sets it on every animation, so apps with web views lose
  their page animations (Clash Verge).
- **Missing API.** Blender: the `CAClock` functions of AudioToolbox. Maccy: the SwiftData framework (59 symbols) and
  40 SwiftUI symbols, 14 of them required.
- **iTerm2** crashes while it loads the colors of its first session: it asks for the `CIColor` of a color that is nil.
  Why that color is nil is not known.
- **Text layout.** `-[NSLayoutManager locationForGlyphAtIndex:]` gives positions in the text container; macOS gives them in the
  line fragment. Apps that add the two, for line numbers for example, would draw in the wrong place.
