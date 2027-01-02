# For Darling

Anyon is to Darling what Proton is to Wine: it builds on Darling, adds the window, the isolation, the testing and changes that are ahead of it, and
gives back what is of use to everybody. The two live side by side. This is the running list of what should go back.

**States**: `candidate` is general and can be proposed once it is on its own; `split` has to be cut into several changes; `ask first` is a question
of taste or size that Darling's maintainers should be asked about before any work; `prepared` is one clean commit with a text, waiting to be opened;
then the link to the pull request, and `merged`. A merged change leaves `patches/` with the next update of Darling, and this list with it.

**Adding to it**: whoever changes the engine adds or extends a line in the same pull request, or a line under "Only for Anyon" with the reason.

**Before proposing**: one concern in one commit on Darling's current master. A test that fails there without the change. Comments describe the call and what
it has to do, and name no app. Say what was not checked (nothing here was compared with a Mac). Read Darling's `CONTRIBUTING.md` and `AGENTS.md`: the
person who opens it must be able to explain every line and answers questions personally.

## First: they end programs, or hit many of them

| Fix | Part | Test | State |
|---|---|---|---|
| The headers of ATS, QD, HIServices, LangAnalysis and Carbon include `CoreServices/CoreServices.h` instead of `CarbonCore/…`, `AE/…` and `OSServices/…`, which are nested frameworks: no program outside of Darling's own build could include `AppKit/AppKit.h` | darling | any program built against the SDK with `-isysroot` | candidate |
| `free()` ended programs with "pointer being freed was not allocated" when several threads allocated while the nano zone got a new 512 MB region: the region was linked in before its first arena counted as used | libmalloc | `darling_nano_region_race.c`: fails in 14 of 24 runs before, in none of 24 after | candidate |
| About one start in two hundred of a busy computer ended with "Error connecting to shellspawn in the container": a socket's file is in the overlay's upper directory a moment before the overlay finds it | darling | `tests/launcher/overlay-socket.c` | candidate |
| OpenGL filled its copy of a surface from memory without flushing the processor's cache first (NVIDIA). Darling itself no longer writes the old picture back | darling | `quartzcore-layer-surface-gpu-redraw.m`: 3 of 10 before, 20 of 20 after | candidate |
| Proxies: `connectionProxyDictionary` of a URL session was kept but not used, so the program connected directly without a word; `proxyConfigurations` of sessions and web views, `ProxyConfiguration` of Network | cfnetwork, libnetwork, foundation, WebKit, swift | `nsurlsession-proxy.m`, `webkit_proxy_configurations.m`, `network_proxy_configuration.swift` | split |
| Swift `WKWebView` ran scripts in the main page even when asked for a different frame or content world. The overlay now forwards both to WebKit and uses its promise handling for `callAsyncJavaScript` | swift | `webkit_javascript.swift` | candidate |
| Files in the guest's own directories (its temporary directory) could not be dragged or copied to programs of the host | cocotron | `appkit-file-uri-list.m` | candidate |
| Wayland on Hyprland: no drop worked inside a program or from another one (the action is told before the drag enters, and once); the source was told of no drop | cocotron | `appkit-drag-local-operations.sh` | candidate |
| Drags: a program's own windows were offered what other programs may do (X11) or what both lists share (Wayland), so "move here, copy elsewhere" was refused | cocotron | `appkit-drag-local-operations.sh` | candidate |
| SwiftUI: the last drop destination of a window never registered its types, so a window with one took no drops | OpenSwiftUI | `swiftui_gui_drop_destination.swift` | candidate |
| Missing system imports at launch produce warnings. Missing classes and data are empty, and calling a missing function ends the process with its name. This lets unused imports through but leaves the APIs unsupported | dyld | `dyld_missing_imports.sh` | ask first |
| `-[NSManagedObjectContext reset]` kept every inserted object in the undo group that is open for the current event, so memory grew with each reset | cocotron | `coredata-reset-frees-objects.m` | candidate |
| A fixed-pitch font that stands in for one of macOS had the monospace trait, its description from the list of fonts had not (Noto Sans Mono) | cocotron | `coretext-collection-monospace-trait.m` | candidate |
| `-[NSFontManager availableFontNamesWithTraits:]` returned duplicate font names when standard-family stand-ins shared PostScript names with installed faces | cocotron | `appkit-nsfontmanager-font-names-with-traits.m` | prepared |
| `NSTask` rejected a nil current directory URL instead of letting the child inherit the parent directory | foundation | `nstask-nil-current-directory.m` | prepared |
| `CFArray` equality rejected pairs using `kCFTypeArrayCallBacks` (`CFEqual`) and `NSMutableArray`'s `sNSCFArrayCallBacks`, so JSON-parsed arrays did not equal `NSMutableArray` or its copy | corefoundation | `cfarray-nscfarray-equal.m` | prepared |
| MetricKit: secure coding and `dictionaryRepresentation`/`JSONRepresentation` for payloads, diagnostics, stack trees, metadata and signposts (local property-name archive keys; no collector) | darling | `metrickit_payload_coding.m` | candidate |
| Empty main nib and storyboard names made AppKit try to load a resource with no name | cocotron | `appkit-application-main-empty-nib-names.m` | prepared |
| Wayland: a buffer layout the compositor does not list is offered, which ends the connection (seen on Hyprland with NVIDIA) | cocotron | `appkit-wayland-release-after-done.sh`, `wayland-release-after-done-server.c` | candidate |
| The child of `posix_spawn()` sees the pid of its parent | xnu | `posix-spawn-child-pid.c` | candidate |
| The main thread's stack: ends on a page boundary, mapped whole (Java) | darling | `main_thread_stack_alignment.c` | candidate |
| A thread with the smallest stack can set its name | xnu | `thread-name-minimum-stack.c` | candidate |
| libdbus gets the real user ID outside of the user namespace, so that the session bus lets programs in | darling | **none yet** | candidate |
| X11: the keyboard layout is read without `XkbGetKeyboard()`, which fails on a display without a keyboard | cocotron | **none yet** | candidate |
| A disposed AudioToolbox component fails instead of crashing | darling | `audiotoolbox_disposed_unit.c` | candidate |

## Surfaces and Metal

| Fix | Part | Test | State |
|---|---|---|---|
| Layer-backed views are shown opaque on Wayland where the driver has `EGL_EXT_present_opaque` (since "CGL: show the window surfaces of an opaque context opaque") | cocotron | `appkit-empty-layer-above-layer.m`, `appkit-layer-backed-transparency.m` | candidate |
| IOSurface: a lock waits for the GPU work of every process, and flushes the CPU's cache | darling, metal | `iosurface_gpu_write.m` | candidate |
| CAMetalLayer: switching to a native surface while a drawable was active or while idle after a GL frame dropped that frame or covered it with an empty child window, and held up a thread waiting for a drawable for a second; switch when the next drawable is asked for | cocotron | `quartzcore-metal-first-present.m`, `quartzcore-metal-idle-plane-switch.m`, `quartzcore-metal-continuous-plane.m` | prepared |
| Fullscreen under Gamescope: it does not write `_NET_WM_STATE`, so entering was reported as failed after 3 s and leaving did not restore the frame; write the state and restore the frame ourselves there | cocotron | `appkit-window-fullscreen-content.m`, `appkit-window-fullscreen-repeat.m`, `appkit-window-fullscreen-transition.m --expect-enter`, under Gamescope | prepared |
| The Did notifications of fullscreen and the update of OpenGL contexts wait for the new size of the window for up to half a second, not only for one pass of the run loop: KWin and Gamescope confirm the state before they resize, and the drawable kept its old size | cocotron | `nsopenglcontext-fullscreen-update.m` under KWin or Gamescope: fails before, passes after | candidate |
| CAMetalLayer: presents are composited in place while the main thread stays busy, locks around the queue | cocotron | `quartzcore-metal-drawable-blocked-main-thread.m`, `quartzcore-metal-present-busy-main-thread.m` | candidate |
| OpenGL: 4.1 core contexts on NVIDIA; memory-object support is asked of the host's driver | darling, cocotron | **none yet** | candidate |
| Argument buffers of tier 2 for shaders compiled from source (our resource-heap lowering, `uses_resource_heap`, and texel buffers at heap bindings 5–6) | metal, indium, mslc | `msl_argument_buffers_tier2.m`, `device_capability_queries.m`, `device_queries.m` | candidate |
| Recycle released sampler slots without writing invalid null samplers to Vulkan | indium | `msl_argument_buffers_tier2.m`, upstream `argument-buffer-tier2` | candidate |
| Unwrap `air.function_constant` wrapper on vertex and fragment output member descriptors | indium | `output-function-constant.cpp` | candidate |
| Stencil output on devices without stencil export, integer attachments, texture atomics, attachments of different sizes, packed vertex attributes | indium, metal | `stencil-export-unsupported.cpp`, `framebuffer_fetch.m` and 2 more | candidate |
| Resource indices from function constants; arrays of textures and samplers in shaders compiled from source | indium, metal, mslc | `msl_resource_arrays.m`, `fc_resource_index_attribute_expression.metal` and 1 more | candidate |
| Pipelines are compiled when they are made | metal, indium | `render-pipeline-topology.cpp` | candidate |
| `-[MTLDevice newComputePipelineStateWithDescriptor:error:]` shorthand delegating to `options:reflection:error:` (called by `gfx-rs/metal-rs` `DeviceRef::new_compute_pipeline_state` and `wgpu-hal` Metal) | metal | `compute_pipeline_descriptor_error.m` | candidate |
| Shader language: pointers to `array<T, N>`, conversion operators, member templates, pointer casts, `##` with numbers and more, one change for each | mslc | `array_pointers_expected_test.py`, `diffcheck_corpus_test.py` and 43 more | split |
| Shader language: fixed 1-D arrays of texture/sampler-pointer structs (e.g. ANGLE's `metal::array<TextureEnv<texture2d<float>>, N>`) with constant in-bounds indices, re-emitting `OpAccessChain` in helpers; elements of descriptor arrays at computed indices, which gave invalid SPIR-V | mslc | `texture_env_array.metal`, `texture_env_array_computed_index.metal`, `texture_env_array_dynamic_index_rejected.metal`, `texture_env_array_unassigned_rejected.metal` | candidate |

## Windows, controls and drawing

| Fix | Part | Test | State |
|---|---|---|---|
| Standalone or windowless rounded `NSButtonCell` with an unmodified Return key equivalent draws as a prominent default button (falling back when `inView:` is nil), and `NSWindow._hasKeyAppearance` chains to `hasKeyAppearance` | cocotron | `appkit-button-aqua.m` | candidate |
| `close()`, `dup()`, `dup2()` and `fcntl(F_DUPFD)` keep signal handlers out while they hold the locks of the descriptor bookkeeping: a handler that closes a descriptor stopped the thread for good | xnu, darling | `close_in_signal_handler.c` | candidate |
| `NSURLSessionTask.progress`: a real `NSProgress` fed by the byte counts of data, upload and download tasks, whose cancel cancels the task without keeping it; download tasks also answer `error`, `countOfBytesSent` and `countOfBytesExpectedToSend` | cfnetwork, foundation | `nsurlsessiontask-progress.m` | prepared |
| Stop a text view’s repeating insertion point timer when it leaves its window, even if it never had keyboard focus | cocotron | `appkit-textview-detach-timer.m` | candidate |
| `-[NSBitmapImageRep CGImage]` snapshots pixel plane bytes instead of aliasing mutable or freed plane memory | cocotron | `appkit-bitmapimagerep-cgimage-lifetime.m` | candidate |
| Indium tracks each texture's last submission timeline instead of allocating a Vulkan timeline semaphore per texture (prevents `/dev/nvidia0` fd exhaustion in apps with many textures) | indium, cocotron | `mtl_many_textures_fd_limit.m` | candidate |
| Overlay scrollers honor light, dark and default knob styles, including scrollers created later. Legacy tracks and corners follow the appearance | cocotron | `appkit-scroller-parts.m`, `appkit-scroller-created-after-style.m` | candidate |
| Disabled combo boxes ignore clicks. The drop-down chevron honors enabled state, button border and appearance | cocotron | `appkit-combobox-cell.m`, `appkit-small-controls-aqua.m` | candidate |
| Chromium: `-[_NSServicesMenuUpdater plugMenu:intoMenu:]` and entries that become items (it ends the program without the first); VoiceOver's state observed by the application object | cocotron | `appkit-services-menu-plug.m`, `appkit-application-observes-voiceover.m` | candidate |
| `-wantsLayer` overridden to YES gives a layer (GTK); layers made before the initializer are visible | cocotron | `appkit-view-wants-layer-override.m`, `appkit-layer-before-init.m` | candidate |
| Keys without a binding are `noop:`, not a typed space | cocotron | `appkit-interpret-key-events-function-key.m` | candidate |
| Separators of menus keep being separators when a title is set (Qt) | cocotron | `appkit-menuitem-separator-title.m` | prepared |
| X11 clipboard: every copy is noticed, with XFixes | cocotron, darling | `appkit-pasteboard-own-then-host-x11.sh`, `appkit-pasteboard-own-then-host.m` | candidate |
| NSStackView: hidden views, the center area | cocotron | `appkit-stack-view-gravity-areas.m`, `appkit-stack-view-hidden-detaches-by-default.m` and 2 more | candidate |
| Font descriptions: enabled, format, registration scope, characters and languages; programs read them without a check (LibreOffice ended) | cocotron | `coretext-font-descriptor-attributes.m` | candidate |
| `-displayRectIgnoringOpacity:inContext:` | cocotron | `appkit-display-rect-in-context.m` | candidate |
| The content view fills a borderless window whose frame view is the program's own | cocotron | `appkit-borderless-frame-content-size.m` | prepared |
| Wayland: a popup waits until its window is on the screen, not only configured | cocotron | `appkit-popup-before-parent-contents.m` | candidate |
| Wayland menus over an attached panel use the enclosing window as the popup parent. The panel is a subsurface with no xdg_surface of its own | cocotron | `appkit-menu-glass.m` on Hyprland | candidate |
| Onyx2D applied clip coverage twice to the edges of a gradient, leaving a pale seam | cocotron | `onyx2d-shading-clip-coverage.c` | candidate |
| Onyx2D: bitmap contexts with 16-bit half-float components (IEEE 754 binary16 round-to-nearest-even, unclamped for extended ranges) | cocotron | `cgbitmapcontext-half-float.m` | candidate |
| SwiftUI: `GraphicsContext.draw(_:in:style:)` applies `style.isAntialiased` and `Image(size:label:opaque:colorMode:renderer:)` uses the requested color space and 16-bit float backing for `.extendedLinear` | OpenSwiftUI | `swiftui_gui_image_rendering.swift` | candidate |
| SwiftUI: `ConcentricRectangle` resolves corner radii from the enclosing container shape (including `_Inset` forms, `UnevenRoundedRectangle`, `Capsule`, `Circle`, RTL) and applies `isUniform` | OpenSwiftUI | `swiftui_gui_concentric_rectangle.swift` | candidate |
| SwiftUI: `NavigationSplitViewStyle` stores the style in the environment; `.balanced` resizes detail beside leading columns, `.prominentDetail` keeps detail at full width with leading columns overlaid, and custom styles invoke `makeBody(configuration:)` | OpenSwiftUI | `swiftui_gui_navigation_split_view_style.swift` | candidate |
| Menus blur what the application draws underneath them, including layers and panels | cocotron | `appkit-menu-glass.m`, `appkit-menu-look.m`, `appkit-menu-dark.m`, `appkit-menu-colours.m` | ask first |
| `-getRectsBeingDrawn:count:` covers all that `-display` draws, never more than the view, and counts right | cocotron | `appkit-rects-being-drawn.m` | candidate |
| In-window menu: a dialog has it only while no other window can | cocotron | `appkit-window-menu-strip-main.m` | candidate |
| NSGridView | cocotron | `appkit-grid-view-layout.m` | candidate |
| QuartzCore: animations apply in the order of their begin time, not of being added; properties read safely while another thread changes them | cocotron | `quartzcore-keyframe-animation-render.m`, `quartzcore-layer-properties-offthread.m` and 2 more | candidate |
| SwiftUI: `focusedValue`, `saturation`; color effects in rendered images | OpenSwiftUI | `swiftui_gui_focused_value.swift` | candidate |
| SwiftUI of macOS 15 and 26: pointer styles, glass drawn by `NSGlassEffectView` with its variants and tint, `GlassEffectContainer`, the corners of `ConcentricRectangle` from its container, a text field's selection; the cursors for columns and rows | OpenSwiftUI, swift | `swiftui_gui_glass_pointer.swift` | split |
| Scrollers created after the scroller style was set have that style | cocotron | `appkit-scroller-created-after-style.m` | candidate |
| `CGColorCreateGenericGrayGamma2_2` | cocotron | `coregraphics-gray-gamma22-color.m` | prepared |
| CAOpenGLLayer: color space | cocotron | `appkit-view-extended-range-surface.m` and 1 more | candidate |
| Onyx2D: alpha-only bitmaps, empty pattern cells; CIE L\*a\*b\* colors | cocotron | `onyx2d-alpha-only-with-color-space.m`, `appkit-pattern-color-empty-image.m` and 1 more | candidate |
| `NSApplicationMain()` when the principal class is not an application | cocotron | **none yet** | candidate |
| Status items: width, border, views of the program's own | cocotron | `appkit-status-item-views.m` | candidate |
| A theme change reaches window frames and the menu bar, also in running programs | cocotron, darling | `appkit-appearance-frame-view.m` | candidate |
| Liquid Glass (`NSGlassEffectView`, containers) | cocotron | `appkit-glass-effect-look.m`, `quartzcore-renderer-glass.m` and 3 more | ask first |
| SF Symbols: drawings from Adwaita, Tabler Icons and our own code; a name without one gives nil and a log line | cocotron | `appkit-system-symbol-variants.m` | ask first |

## Frameworks

| Fix | Part | Test | State |
|---|---|---|---|
| SwiftUI: `symbolEffect(_:options:isActive:)` and `symbolEffect(_:options:value:)` animate views with whole-view transforms and opacity using `@_spi(OpenSwiftUI)` effect/option metadata from `Symbols` (`variableColor`, `drawOn`, and `drawOff` animate whole-symbol opacity because SF Symbols are single-layer drawings) | OpenSwiftUI, swift | `swiftui_gui_symbol_effect.swift`, `swiftui_gui_symbol_effect_animation.swift` | candidate |
| SwiftUI: `EllipticalGradient` as a view and as a shape style (`.ellipticalGradient`), with colors, stops, center and radius fractions | OpenSwiftUI, swift | `swiftui_gui_elliptical_gradient.swift`: does not build before, 23 pixel checks pass after | prepared |
| `AVPlayerItem.automaticallyLoadedAssetKeys` and its initializers, also with typed properties in Swift: the asset loads the keys before the item is ready to play | darling, swift | `avfoundation_player_item_loaded_keys.m`, `avfoundation_player_item_keys.swift`: do not build before, pass after | candidate |
| `[[string class] alloc]` of an attributed string gave an object that no initializer works on | foundation | `nsattributedstring-class-of-instance.m`: 6 checks fail before, 14 pass after | prepared |
| SystemExtensions: the framework; requests end with the documented errors, because no extension can run | darling | `systemextensions_requests.m` | candidate |
| SwiftUI: the scroll indicators' visibility in the environment; conic gradients, components and greys as shadings of a `GraphicsContext`; `AppStorage` with optional values, integer raw values and data | OpenSwiftUI, swift | `swiftui_gui_{menu_bar_extra,canvas_gradient,app_storage_optional}.swift` | candidate |
| HIServices no longer reports accessibility trust without access to other apps. Element calls return `kAXErrorAPIDisabled` while that support is missing | darling | `hiservices_ax_elements.c` | candidate |
| Accelerate: the names of BLAS and LAPACK with 64 bit integers (`$NEWLAPACK$ILP64`), from CLAPACK beside Darling's OpenBLAS, which is built without them | darling | `accelerate_blas_lapack.c` | ask first |
| CoreAudio and AudioToolbox: old device calls, channel map, CAClock; `AUAudioUnit` for hardware units | darling | `auhal_channel_map.c`, `audiotoolbox_clock.c`, `audiotoolbox-auaudiounit-hardware.m` | candidate |
| `AudioDeviceAddPropertyListener` accepted duplicate `(device, channel, isInput, property, proc)` registrations even though `AudioDeviceRemovePropertyListener` only takes that key and removes one entry; now returns `kAudioHardwareIllegalOperationError`, matching `AudioHardwareAddPropertyListener` | darling | `tests/audio_unit.m`, `coreaudio_legacy_device_listener.c` | candidate |
| SystemConfiguration: `SCDynamicStoreCopyMultiple()`, locking and committing preferences, network services and protocols | configd | **none yet** | candidate |
| Network: WebSocket options, names of DNS errors | libnetwork, swift | `nw-protocol-stack.m`, `nw-dns-error-string.c` and 3 more | candidate |
| Network: RFC 6455 client WebSocket over TCP/TLS, URL endpoints, `nw_ws_response`, pong handler, server response headers and subprotocol (listener/server-side `setClientRequestHandler` and permessage-deflate not implemented yet) | libnetwork, swift | `nw-websocket.m`, `network_websocket.swift` | candidate |
| SwiftUI: the standard menus with `CommandGroup`, pickers and toggles in menus | OpenSwiftUI | `MainMenuTests.swift` | candidate |
| SwiftUI: MenuBarExtra with the window style and with images in its label, window and toolbar styles, openSettings, images in GraphicsContext, one change for each | OpenSwiftUI | `swiftui_gui_menu_bar_extra.swift` for the first, **none yet** for the others | split |
| AppIntents: `IntentDonationManager` ABI kept while async donations throw `CocoaError(.featureUnsupported)`; migrated custom intents, transient entities | darling, swift | `appintents_values.swift` | candidate |
| `locale_charset()` from libiconv; `Publisher.encode` where its ABI name says | libiconv, OpenCombine | **none yet** | candidate |
| Bundle identifiers for frameworks without an Info.plist | darling | `framework-bundle-identifiers.m` | candidate |
| Documents a program is started with reached it one run loop pass after its first fetch of events, too late for one that looks after a fetch that does not wait (SDL) | cocotron | `appkit-launch-open-request.m`: 2 of 9 cases fail before, pass after | candidate |
| Text was painted as in the normal mode in 18 of the 28 blend modes, and full coverage gave 254 of 255 | cocotron | `coregraphics-text-blend-modes.c`: 42 of 56 cases fail before, pass after | candidate |
| `NSTreatUnknownArgumentsAsOpen` set to NO was ignored: a dialog said that the file is missing for an address on the command line | cocotron | `appkit-unknown-arguments-not-documents.m`: fails before, passes after | candidate |
| Attributed menu titles without a font or color did not take the menu's | cocotron | `appkit-menu-font.m`: 8 checks fail before, pass after | candidate |
| Cameras: formats, frame rates, lock, connections, photo output, JPEG cameras, IOSurface pictures that say what their colors mean; built by default | darling | `avcapture_configure_and_photo.m` with `fake_camera.py`: finds no camera before, passes after | split |
| The PipeWire client lists only nodes with the camera role (shared screens are video sources too) and asks for the header that has a picture's time | darling | the same | candidate |
| Wayland `-ownerForAttachment` only considers the primary owner candidate (`parentWindow`, `sheetParent`, `keyWindow`, else `mainWindow`) so nested dialogs never attach as subsurfaces behind a modal window | cocotron | `wayland-window-placement.sh nested` (FAIL before, PASS after; all 6 scenarios PASS) | candidate |
| `NSImage` treats non-positive explicit sizes (such as `{-1, -1}` used by Eclipse SWT before attaching reps) as unset and falls back to the first positive-sized rep; `NSButtonCell`/`NSImageCell` guard non-positive sizes when scaling | cocotron | `appkit-image-unset-size.m` (8 fails -> PASS; 12/12 image/button tests PASS; live DBeaver toolbar & Download button fixed) | candidate |
| `NSSliderCell` honors `frame`/`flipped` in `drawBarInside:flipped:` and `knobRectFlipped:`, falls back to `[_controlView bounds]` and a default `NSGraphicsStyle` for direct/standalone callers, and clears stale `_lastRect` on resize | cocotron | `appkit-slider-aqua.m` (15 fails -> PASS on X11 & Hyprland; 11/11 slider tests PASS); seen in Dolphin | candidate |
| Untitled windows at the pop-up menu level or above that cannot become key are override-redirect on X11, also when the level is set after the X window was made, and unmanaged windows hint a fixed size; Gamescope focused Qt's tool tips and moved the pointer | cocotron | `appkit-x11-hover-panel.m` (4 fails -> PASS under Gamescope; PASS before and after under KWin); live Dolphin check | candidate |
| `NSPressGestureRecognizer`, `NSMagnificationGestureRecognizer` and `NSRotationGestureRecognizer` never called their action; a view gets the events of a button that a press recognizer delays only if the press fails | cocotron | `appkit-press-gesture-recognizer.m`, `appkit-pinch-gesture-recognizers.m` | candidate |
| `+[NSEvent keyRepeatDelay]`, `+[NSEvent keyRepeatInterval]` and `-[NSSavePanel allowsOtherFileTypes]` were missing and ended the program that called them | cocotron | `appkit-key-repeat-times.m`, `.sh` | candidate |
| A program's `NSURLProtocol` classes did nothing in an `NSURLSession`: `protocolClasses` was never asked, registered classes not by the shared session | cfnetwork, foundation | `nsurlsession-protocol-classes.m` | candidate |
| A kqueue kept one registration of a signal: a program's own `SIGTERM` source went silent when libdispatch watched the signal for an XPC listener, or the other way round (`EV_UDATA_SPECIFIC`). Reading the signalfd also took the signal from the thread that was about to handle it, so about a third of the services with an XPC listener survived `SIGTERM` | libkqueue, xnu | `signal-udata-specific.c`: fails before, passes after | candidate |
| `proc_track_dirty()` and its relatives did nothing, XPC and `os_transaction` transactions neither, so launchd could not tell an idle service and every `darling shutdown` waited its 5 seconds for securityd | darlingserver, xnu, libxpc | `proc-dirty-tracking.c`, `transactions.c`: fail before, pass after; shutdown takes 30 ms | candidate |
| `xpc_transaction_exit_clean()` did nothing: secd and trustd ignore `SIGTERM` and call it instead, so they never ended, and WebKit's processes call it to end | libxpc, launchd (liblaunch) | `transaction-exit-clean.c`: fails before, passes after | candidate |
| A nib's File's Owner was awakened before the objects of the nib; Apple's Resource Programming Guide has it last. Transmission's Add dialog showed no files | cocotron | `appkit-nib-owner-awakened-last.m`: fails before, passes after | candidate |
| A pop-up button did not count the images of its items in its width and cut off the title beside one; its layout did not follow an item that changes later | cocotron | `appkit-popup-item-image-width.m`: fails before, passes after | candidate |
| A label whose text can be selected turned white when it was clicked: the field editor's clip view did not take the editor's own background settings | cocotron | `appkit-selected-label-background.m`: fails before, passes after | candidate |
| The cell views of a table were drawn before they were laid out, and a reused one could keep the width of its old text. Transmission cut a name to "anyo…txt" | cocotron | `appkit-table-cell-view-laid-out-when-drawn.m`: fails before, passes after; Transmission cut it in 3 of 46 starts before, in none of 52 after | candidate |
| X11: a layer's native window told its parent of its end before it left the parent's list. In a clear, borderless window the parent then listed it in an array that released it again when it was gone. Audacity crashed when its splash window closed | cocotron | `appkit-clear-window-layer-view-removed.m`: crashes before (4 of 4 runs), passes after; Audacity crashed in about a quarter of its starts before, in none of 18 after |
| iokitd answered nobody for 0.3 s in each of its first four seconds, and for 0.1 to 0.2 s at any time later: it probed every input node again and again, one after the other, and read the attributes of suspending USB devices on the queue that serves all requests. Creating an IOSurface waited for it, so a camera or a Metal program stood still | iokitd | `answers-while-probing.c`: 4 waits of about 300 ms before, none in 8 runs after; `avcapture_configure_and_photo.m` with four at a time: 1 of 4 passes before, 4 of 4 after | candidate |

## Only for Anyon

| Change | Part | Why it stays |
|---|---|---|
| Launch interface of the manager: `DARLING_APPLICATION`, `DARLING_OPEN`, desktop entry and icon of notifications | darling, darlingserver, xnu, cocotron | made for our manager; the parts of it that hold for any launcher could be asked about |
| Host files keep their names (`/home/...`) in programs | darlingserver, xnu, cocotron | a different choice from Darling's `/Volumes/SystemRoot`; worth asking about |
| Title bars and window buttons are the desktop's; a program ends with its last window; the desktop's file dialogs | cocotron | hides that a program is from macOS, where Darling may want to stay close to it |
| Control stands in for Command; Home, End and page keys as on Linux | cocotron | the same |
| The reported graphics vendor can be set | metal | needed by our manager's option for NVIDIA cards |
