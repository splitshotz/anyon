// viewtree.m: a library that writes the windows and views of the app it is loaded into, with their frames, layers and text colors,
// to the app's log 8 seconds after the start. tools/viewtree.sh builds it and starts the app with it.
#import <Cocoa/Cocoa.h>
#import <QuartzCore/QuartzCore.h>
#import <IOSurface/IOSurface.h>

static void say(NSString *s) { fprintf(stderr, "VT %s\n", s.UTF8String); }

// A surface with its size, format, number of changes and the pixel in its middle.
static NSString *contents(CALayer *l) {
    id c = l.contents;
    if (!c) return @"";
    if (CFGetTypeID((CFTypeRef) c) != IOSurfaceGetTypeID()) return [NSString stringWithFormat: @" contents=%@", [c class]];
    IOSurfaceRef s = (IOSurfaceRef) c; uint32_t f = IOSurfaceGetPixelFormat(s), pixel = 0;
    IOSurfaceLock(s, kIOSurfaceLockReadOnly, NULL);
    memcpy(&pixel, (char *) IOSurfaceGetBaseAddress(s) + IOSurfaceGetHeight(s) / 2 * IOSurfaceGetBytesPerRow(s) + IOSurfaceGetWidth(s) / 2 * 4, 4);
    IOSurfaceUnlock(s, kIOSurfaceLockReadOnly, NULL);
    return [NSString stringWithFormat: @" surface=%zux%zu %c%c%c%c seed=%u middle=%08x", IOSurfaceGetWidth(s), IOSurfaceGetHeight(s),
            f >> 24, f >> 16 & 255, f >> 8 & 255, f & 255, IOSurfaceGetSeed(s), pixel];
}

static void layers(CALayer *l, int depth) {
    NSString *extra = [l respondsToSelector: @selector(drawableSize)]
            ? [NSString stringWithFormat: @" drawable=%@", NSStringFromSize([(CAMetalLayer *) l drawableSize])] : @"";
    if ([l respondsToSelector: @selector(foregroundColor)] && [(CATextLayer *) l foregroundColor])
        extra = [extra stringByAppendingFormat: @" fg=%@", [NSColor colorWithCGColor: [(CATextLayer *) l foregroundColor]]];
    say([NSString stringWithFormat: @"%*s~ %@ frame=%@ bounds=%@ gravity=%@ scale=%g flipped=%d%@%@", depth * 2, "", l.class,
         NSStringFromRect(l.frame), NSStringFromRect(l.bounds), l.contentsGravity, l.contentsScale, l.isGeometryFlipped, contents(l), extra]);
    if (depth < 25) for (CALayer *c in l.sublayers) if (![c.delegate isKindOfClass: NSView.class]) layers(c, depth + 1);
}

static void views(NSView *v, int depth) {
    NSString *extra = @"";
    if ([v respondsToSelector: @selector(textColor)])
        extra = [NSString stringWithFormat: @" text=%@ '%@'", [(id) v textColor], [v respondsToSelector: @selector(stringValue)] ? [(id) v stringValue] : @""];
    say([NSString stringWithFormat: @"%*s%@ frame=%@%s mask=%lu flipped=%d look=%@%@", depth * 2, "", v.class, NSStringFromRect(v.frame),
         v.isHidden ? " HIDDEN" : "", (unsigned long) v.autoresizingMask, v.isFlipped, v.effectiveAppearance.name, extra]);
    if (v.layer) layers(v.layer, depth + 1);
    for (NSView *c in v.subviews) views(c, depth + 1);
}

__attribute__((constructor)) static void start(void) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 8 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        for (NSWindow *w in NSApp.windows) {
            if (!w.isVisible) continue;
            say([NSString stringWithFormat: @"WINDOW %@ '%@' frame=%@ style=%lx", w.class, w.title, NSStringFromRect(w.frame), (unsigned long) w.styleMask]);
            views(w.contentView.superview ?: w.contentView, 1);
        }
    });
}
