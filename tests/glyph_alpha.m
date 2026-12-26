// Draws one glyph as Zed's text system does (CTFontDrawGlyphs into an 8-bit alpha-only bitmap) and in the other bitmap
// kinds applications use, and prints how many pixels are empty, partly covered and fully covered. Antialiased text has
// many partly covered pixels, about the same share in every kind.
#import <CoreText/CoreText.h>
#import <CoreGraphics/CoreGraphics.h>
#include <stdio.h>
#include <string.h>
static void count(const char *n, const unsigned char *p, int size, int step, int off, int invert) {
    int z = 0, part = 0, full = 0; long sum = 0;
    for (int i = off; i < size; i += step) { int v = invert ? 255 - p[i] : p[i]; sum += v; if (v == 0) z++; else if (v >= 250) full++; else part++; }
    printf("%-34s empty %4d partial %4d full %4d sum %ld\n", n, z, part, full, sum);
}
int main(void) {
    CTFontRef font = CTFontCreateWithName(CFSTR("Helvetica"), 16, NULL);
    UniChar ch = 'e'; CGGlyph g; CTFontGetGlyphsForCharacters(font, &ch, &g, 1);
    enum { W = 24, H = 24 }; static unsigned char b[W * H * 4]; CGPoint o = {4, 6};
    for (int smooth = 0; smooth < 2; smooth++) for (int sub = 0; sub < 2; sub++) {
        char n[80];
        CGColorSpaceRef gray = CGColorSpaceCreateDeviceGray(), rgb = CGColorSpaceCreateDeviceRGB();
        for (int kind = 0; kind < 4; kind++) {
            memset(b, kind == 2 ? 255 : 0, sizeof b);
            CGContextRef c = kind == 0 ? CGBitmapContextCreate(b, W, H, 8, W, NULL, kCGImageAlphaOnly)
                : kind == 1 ? CGBitmapContextCreate(b, W, H, 8, W, gray, kCGImageAlphaNone)
                : kind == 2 ? CGBitmapContextCreate(b, W, H, 8, W * 4, rgb, kCGImageAlphaPremultipliedLast)
                : CGBitmapContextCreate(b, W, H, 8, W, gray, kCGImageAlphaOnly);
            if (!c) { printf("kind %d: no context\n", kind); continue; }
            if (kind == 1) CGContextSetGrayFillColor(c, 1, 1); else CGContextSetGrayFillColor(c, 0, 1);
            CGContextSetAllowsAntialiasing(c, true); CGContextSetShouldAntialias(c, true);
            CGContextSetAllowsFontSubpixelPositioning(c, true); CGContextSetShouldSubpixelPositionFonts(c, sub);
            CGContextSetAllowsFontSmoothing(c, smooth); CGContextSetShouldSmoothFonts(c, smooth);
            CTFontDrawGlyphs(font, &g, &o, 1, c); CGContextFlush(c);
            snprintf(n, sizeof n, "%s smooth=%d subpx=%d", (const char *[]){"alphaOnly(NULL)", "gray", "rgba on white", "alphaOnly(gray)"}[kind], smooth, sub);
            count(n, b, kind == 2 ? W * H * 4 : W * H, kind == 2 ? 4 : 1, 0, kind == 2);
            CGContextRelease(c);
        }
    }
    return 0;
}
