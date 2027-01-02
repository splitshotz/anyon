<!-- written by tools/anyondb.py table from apps.json -->
# AnyonDB
How well Mac apps and games run with Anyon.
[Report an app](https://github.com/splitshotz/anyon/issues/new?template=app.yml), also when it works: almost all reports are from one PC so far (CachyOS, GeForce RTX 4060).

| Rating | Apps | Meaning |
|---|---|---|
| Works | 0 | Used for what it is made for, for a while, with no fault |
| Mostly works | 27 | Usable; what is missing or was not tried is named |
| Opens | 27 | The first screen is right. Nobody has used it further |
| Faulty | 5 | Something shows, but it cannot be used as it should |
| Does not start | 3 | No window, or it ends at once |

An app counts with the worse of its newest results on Wayland and X11. Nobody signed in anywhere, and sound was only checked where the text says so.

| App | Made with | On | Rating | Seen |
|---|---|---|---|---|
| AltTab | AppKit | X11 | Faulty | permission window draws, with a grey band; not used further |
| Audacity | Qt | Wayland | Mostly works | dismissed plugin, getting started and welcome dialogs and imported a WAV file into the timeline with track controls; applying effects, saving, exporting and sound not tried |
| Audacity | Qt | X11 | Opens | up to its question about plugins |
| BetterDisplay |  | X11 | Does not start | ends at the start: CoreBrightness is missing |
| Bitwarden | Electron | X11 | Opens | login page draws, nobody signed in |
| Blender | own toolkit, Metal | Wayland | Mostly works | created a scene by script, saved and reopened it, then switched to rendered shading with the mouse. An unexpected save prompt appeared on two scripted launches. Cycles and sculpting untested |
| Blender | own toolkit, Metal | X11 | Mostly works | modelling, Material Preview and rendering with EEVEE work; Cycles and sculpting not tried |
| Bruno | Electron | X11 | Mostly works | Sent a local GET request, saved it with Ctrl+S and reopened it after restarting. Sending it again showed the updated JSON. Editing a query parameter changed the request on the server and in the saved file. A missing page showed 404 and the response body. No authentication, scripts or external APIs tested. |
| calibre | Qt | Wayland | Opens | the same page |
| calibre | Qt | X11 | Faulty | imported a text file, converted it to EPUB and kept both formats after relaunch. Verified the text in the EPUB. The reader did not appear in two attempts. Anyon reported a crash at the end of the first session |
| CC Switch |  | X11 | Opens | first window draws |
| Cemu | wxWidgets | X11 | Opens | first-run setup assistant, Preview version dialog, main window, Options menu and General settings tabs (General, Graphics, Audio) render crisply with macOS 27 controls (minor: CubeB popup text sits close to arrows, audio devices show Disabled, Escape did not dismiss General settings); unchecking Automatically check for updates wrote <check_update>false</check_update> to settings.xml and relaunch opened the main window directly (Discord Presence stayed true when terminated while settings remained open); no Wii U game/audio tried |
| Chrome | Chromium | Wayland | Mostly works | Typed and submitted a local HTTP form, reloaded with Ctrl+R and followed a link back to the saved value. Ctrl+W closed the tab. The welcome dialog stayed over the page. A GPU process exited after a missing CAContext createFencePort call. No external sites, sign-in or media tested. |
| Chrome | Chromium | X11 | Mostly works | Submitted a local HTTP form, went back, followed a link and reloaded with Ctrl+R. The page read its saved value after a restart. Holding Ctrl+Q for two seconds left the quit prompt up. After a forced stop Chrome offered to restore pages. No external sites, sign-in or media tested. |
| Clash Verge | Tauri (WebKit) | X11 | Opens | Profiles, Logs and Settings work, Dark theme persists across restart and sidecar starts with live logs; no proxy profile or traffic tried |
| Claude | Electron | X11 | Opens | first window draws, nobody signed in |
| cmux |  | X11 | Does not start | exits before a terminal window appears. The log reports missing symbols in seven libraries including ExtensionKit and SwiftUI. The cause of the exit is unclear |
| Daggerfall Unity | Unity | X11 | Opens | 3D scene and setup screen, no game files tried |
| DBeaver | Java, SWT | X11 | Opens | workspace toolbar, tab, panel, info, and Download driver button icons now draw crisply at 16x16; Show details still has a blue pill highlight; wizard logo not re-checked, driver download/query not tried |
| Discord | Electron | X11 | Opens | first window draws |
| Dolphin | Qt | X11 | Opens | Opened Options and switched between Config tabs. Graphics → Enhancements now shows complete tracks and knobs for the disabled Depth and Convergence sliders. Close returns to the main window. Hovering until the tooltip appears leaves the pointer and focus where they are, and clicks after it switch V-Sync on and off. No game tried. |
| draw.io | Electron | X11 | Mostly works | Opened a local diagram, renamed a rectangle, added a labeled diamond and saved with Ctrl+S. Both edits survived reopening. The GPU process stayed up. Ctrl+Q did not quit. Export and printing untested. |
| DuckStation | Qt | X11 | Opens | first-run wizard renders crisply (minor clip on the bottom descender of Advanced Settings label and an empty expanded Advanced Settings card on the BIOS page); unchecking Enable Automatic Updates wrote CheckAtStartup = false to settings.ini, Next advances to BIOS Image, no BIOS/game/audio tried |
| Factorio (demo) | own engine, Metal | X11 | Mostly works | first three objectives of the tutorial played |
| Firefox | Gecko | Wayland | Opens | welcome page |
| Firefox | Gecko | X11 | Opens | recovery dialog's Open button renders crisply in accent blue while ☰ still overlaps the first line; clicking Open launches the browser and loads a local HTTP page behind the Welcome Terms of Use modal (not accepted); browsing/sound not tried |
| Ghostty | SwiftUI, AppIntents | Wayland | Mostly works | the same |
| Ghostty | SwiftUI, AppIntents | X11 | Mostly works | the shell starts, typing and commands work; tabs, splits and settings not tried |
| Godot | own engine, Metal | Wayland | Mostly works | opens a project in the 4.8 editor (scene tree, filesystem, 3D viewport) and runs a minimal 2D scene; MoltenVK indirect-command shader warning; exporting, GDScript editing and sound not tried |
| Godot | own engine, Metal | X11 | Mostly works | opens a project in the 4.8 editor (scene tree, filesystem, 3D viewport) and runs a minimal 2D scene; exporting, GDScript editing and sound not tried |
| GravityMark | own engine, Metal | X11 | Faulty | draws its start screen; needs draw commands written by the GPU |
| Grok Build |  | X11 | Opens | first window draws |
| GZDoom | SDL | X11 | Faulty | start screen draws |
| Ice | SwiftUI | X11 | Opens | question about updates draws |
| IINA | AppKit, mpv | Wayland | Mostly works | Played a local H.264 clip, paused on the same frame for three seconds, sought forward and resumed. The clip had no audio. |
| IINA | AppKit, mpv | X11 | Mostly works | plays video at its proper speed with sound, opens files; pause, seeking and the controls work |
| Inkscape | GTK | Wayland | Mostly works | Opened an SVG, drew a rectangle with the mouse, moved both shapes with the keyboard and saved. Both shapes were present on reopening. The document initially appeared at 6.2% zoom. |
| Inkscape | GTK | X11 | Mostly works | opens files, drawing with the mouse works; its first window is very low |
| iTerm2 | AppKit, Metal | Wayland | Mostly works | Typed a shell command, got the correct arithmetic result and returned to the prompt. Touch Bar customization is missing. Multiple sessions were not tested. |
| iTerm2 | AppKit, Metal | X11 | Mostly works | typed commands run in the shell |
| Jumpy | Bevy, Metal | X11 | Mostly works | Full screen under Gamescope is now confirmed, which ends the freeze in the main menu. Joined a local game alone, chose the fish, continued to the map list, started a level and walked the fish off a ledge with the keyboard, with the camera following. No fight against another player, sound (off in the test), online game, settings or Wayland session was tested. |
| KeePassXC | Qt | Wayland | Mostly works | created, saved (Passwords.kdbx via Save As panel) and opened a new database through the wizard including the weak-password confirmation dialog; adding entries and reopening not tried |
| KeePassXC | Qt | X11 | Mostly works | created and saved a KDBX 4 database (weak-password warning confirmed, Save As to Documents), added an entry with title, username, password and URL, saved with Ctrl+S (1782 to 2262 bytes), relaunched and unlocked the database to verify the entry persisted; zero dyld warnings. Top-left of the icon in the update prompt was clipped and Ctrl+Q did not quit within 2 s. Auto-Type, browser integration, TOTP, key files and Wayland not tested |
| LibreOffice | own toolkit | Wayland | Mostly works | Writer opened an ODT, accepted edits and saved with the toolbar button. A fresh launch reopened a copy with both paragraphs intact. Ctrl+S saved a typed letter to the file. Calc and printing were not tested on Wayland. |
| LibreOffice | own toolkit | X11 | Mostly works | typing in Writer and a formula in Calc work; opening, saving and printing not tried |
| LocalSend | Flutter, Metal | Wayland | Mostly works | received an 83-byte text file over local loopback Protocol v2 HTTPS with mutual TLS (port 53317) as a native Wayland client, clicked Accept with a virtual pointer, saw Finished and verified the saved file in Downloads matched the sent SHA-256 byte for byte; both prepare-upload and upload returned HTTP 200 and zero dyld warnings. UDP multicast LAN discovery, sending to another peer and multi-file transfers not tested |
| LocalSend | Flutter, Metal | X11 | Mostly works | received an 83-byte text file over local loopback Protocol v2 HTTPS with mutual TLS (port 53317), accepted the incoming prompt in the UI and verified the saved file in Downloads matched the sent SHA-256 byte for byte; both prepare-upload and upload returned HTTP 200 and zero dyld warnings. Ctrl+Q did not quit within 2 s. UDP multicast LAN discovery, sending to another peer, multi-file transfers and Wayland not tested |
| LÖVE | SDL | Wayland | Mostly works | Opened a .love file through the manager. The game logged Right and Space and changed the drawing in response. Sound was not tested. |
| LÖVE | SDL | X11 | Mostly works | runs a .love game it is opened with, as a file or on the command line; draws and takes keyboard input; sound not tried |
| Maccy | SwiftUI, SwiftData | X11 | Does not start | SwiftData is missing |
| Notion | Electron | X11 | Opens | login page draws, nobody signed in |
| OBS Studio | Qt | X11 | Mostly works | Recorded a 17-second H.264 MOV of a color source with the mixer muted. Decoding the video confirmed that the source disappeared and returned when toggled. Ctrl+Q exited. No live audio, screen capture, camera or streaming tested. |
| Obsidian | Electron | Wayland | Mostly works | opens the local vault, edits and saves a Markdown note to disk, and renders Graph view over WebGL/Metal |
| Obsidian | Electron | X11 | Mostly works | creates a local vault without --no-sandbox, edits and saves Markdown notes to disk, and renders Graph view over WebGL/Metal |
| Ollama |  | X11 | Opens | welcome page draws |
| OpenCode |  | X11 | Opens | first window draws |
| OpenRA | .NET, SDL | X11 | Opens | "Install Content" draws, no game data installed |
| osu!(lazer) | .NET, SDL | Wayland | Opens | first-run setup draws |
| osu!(lazer) | .NET, SDL | X11 | Opens | first-run setup, main menu and Play -> Solo song select open cleanly via keyboard (Texture2D/Ghost compiles, /dev/nvidia0 fds steady at 48, no EMFILE); no beatmaps installed, mouse cursor stayed at (0,0) in gamescope X11, audio not checked |
| PCSX2 | Qt | X11 | Opens | first-run wizard renders crisply with macOS 27 controls; unchecking Enable Automatic Updates wrote CheckAtStartup = false to PCSX2.ini, Next advances to BIOS Image (modal warning had no BIOS to proceed), and Escape cancels and exits cleanly; no BIOS/game/audio tried |
| Postman | Electron | X11 | Opens | first window draws; asks to be moved to the Applications folder |
| Rectangle | AppKit | X11 | Faulty | starts into the tray; moving windows is not expected to work |
| RetroArch | Metal | X11 | Opens | navigated Settings and User Interface, toggled Pause Content When Menu Is Active across a clean Quit and restart (persisted); no core or ROM tried |
| Ruffle | winit, wgpu | X11 | Mostly works | opened and animated a 400x300 SWF with a moving vector shape at 6 fps over Metal; logs missing unicode font warnings; ActionScript and sound not tried |
| Signal | Electron | Wayland | Opens | page with the code for linking draws |
| Signal | Electron | X11 | Opens | page with the code for linking draws |
| Slack | Electron | X11 | Opens | sign-in page draws, nobody signed in |
| Spotify | Chromium (CEF) | X11 | Opens | login page draws |
| Stats | AppKit | X11 | Mostly works | gauges in the tray, network speeds missing |
| Sublime Text | own toolkit, OpenGL | Wayland | Mostly works | Opened a text file, edited it and saved with Ctrl+S. A fresh launch reopened a copy with the edits intact. Plugins were not tested. |
| Sublime Text | own toolkit, OpenGL | X11 | Mostly works | opens, edits and saves files |
| Taisei | SDL | X11 | Mostly works | fast-forwarded the intro, selected a character and played Stage 1 at 60 fps (moved, fired, scored 518 and continued after game over); sound not tried |
| Telegram | Qt | Wayland | Opens | welcome page |
| Telegram | Qt | X11 | Opens | welcome page |
| Thrive | Godot, .NET | X11 | Mostly works | Started a new game in safe mode, saved, then reloaded on a normal launch. Moved through the Microbe Stage tutorial to gathering glucose. The vent scene was very dark. Later stages and sound were not tested. |
| Transmission | AppKit | Wayland | Mostly works | Native Wayland (xwayland: false) on Hyprland: accepted the welcome disclaimer, clicked Add on a local private .torrent, announced started/completed to a local 127.0.0.1 HTTP tracker, and downloaded all 5 pieces (73,100 bytes, exact SHA-256 match) from an incoming 127.0.0.1 peer (zero dyld warnings or missing stand-ins; logged unimplemented NSDateComponentsFormatter phrase properties and failed quarantine). Minor: Add dialog Group/Priority popups truncate slightly. Outbound peer initiation, external peers, DHT, magnet links, and encryption were not tested. |
| Transmission | AppKit | X11 | Mostly works | Accepted the welcome disclaimer, opened a local private .torrent via the Add dialog, announced started/completed to a local 127.0.0.1 HTTP tracker, downloaded all 5 pieces (71,400 bytes, exact SHA-256 match) from an incoming 127.0.0.1 peer on port 53217, uploaded piece 0 (16,384 bytes, exact match) back to a local peer, checked Inspector Info/Trackers/Peers tabs, and relaunched with the completed seeding transfer persisted (zero dyld warnings or missing stand-ins). On 2 January the Add dialog also lists the file and shows its pop-ups in full, and Ctrl+Q ends the app and its environment within a second. Transmission did not initiate outbound connections to the 127.0.0.1 peer returned by the tracker. External peers, DHT, magnet links, and encryption were not tested. |
| Veloren | Rust, wgpu | X11 | Mostly works | After adding MTLDevice's newComputePipelineStateWithDescriptor:error: shorthand, reaches the 3D main menu, creates a Singleplayer world (16 factions, 200 sites, 1,867 NPCs) and character (TrailHero), enters the world, and moves/jumps cleanly (119,311 pixels changed between frames, 95k to 123k colours, minimap, lighting, shadows, and voxel terrain render crisply; zero dyld warnings or missing stand-ins). Audio (isolated), multiplayer, combat, saving/reopening, and Wayland were not tested. |
| Visual Studio Code | Electron | Wayland | Mostly works | edited and saved a file with Ctrl+S in Restricted Mode, drawn on the graphics card: the GPU process no longer exits; extensions and the terminal not tried |
| Visual Studio Code | Electron | X11 | Mostly works | opens, edits and saves files with Ctrl+S; GPU process exits (139) and falls back to software, Sign In button slightly overlaps titlebar icons; extensions and terminal not tried |
| Wireshark | Qt | X11 | Mostly works | opened a synthetic 3-packet pcap (DNS, TCP SYN, ICMP), selected packet 2 to update details and hex panes, and applied display filter udp (1 of 3 displayed, 33.3%); zero dyld warnings; live packet capture unavailable and not tested |
| YARG | Unity 6 | X11 | Opens | Selected Don’t Show Again on the notice and opened Settings. The next launch went straight to the main menu. Songs and audio were not tested. |
| Zed | GPUI, Metal | Wayland | Mostly works | Opened, edited, saved and reopened a text file in Restricted Mode. On the first run, typing and Save reached the editor behind the project trust prompt. On a later run the prompt closed and editing worked with restrictions still on. |
| Zed | GPUI, Metal | X11 | Mostly works | opens, edits and saves files with Ctrl+S; typing reached the editor behind the Restricted Mode modal; LSP and terminal not tried |

The data is `apps.json`. `tools/anyondb.py site <folder>` makes a website of it that can be searched; maintainers take over a report with `tools/anyondb.py add <issue>`.
