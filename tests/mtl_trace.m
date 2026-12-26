// Inserted library: writes every Metal shader source an app compiles, and what became of it, to $MTL_TRACE_DIR.
// Build: tools/mtltrace.sh; use: DYLD_INSERT_LIBRARIES=<dylib> MTL_TRACE_DIR=<dir> in the app's environment.
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#import <objc/runtime.h>
#include <stdlib.h>
#include <stdatomic.h>
static const char *dir; static atomic_int count;
static void note(NSString *kind, NSString *text, NSError *e, BOOL ok) {
  int n = atomic_fetch_add(&count, 1); NSString *base = [NSString stringWithFormat:@"%s/%d-%04d-%@", dir, getpid(), n, kind];
  if (text) [text writeToFile:[base stringByAppendingString:@".metal"] atomically:NO encoding:NSUTF8StringEncoding error:nil];
  FILE *f = fopen([[NSString stringWithFormat:@"%s/log.txt", dir] UTF8String], "a"); if (!f) return;
  fprintf(f, "%s %s: %s\n", ok ? "OK  " : "FAIL", [[base lastPathComponent] UTF8String], ok ? "" : [[[e localizedDescription] stringByReplacingOccurrencesOfString:@"\n" withString:@" | "] UTF8String]); fclose(f); }
static id (*lib0)(id, SEL, NSString *, id, NSError **); static id lib1(id s, SEL c, NSString *t, id o, NSError **e) { NSError *x = nil; id r = lib0(s, c, t, o, &x); if (e) *e = x; note(@"source", t, x, r != nil); return r; }
static id (*rp0)(id, SEL, id, NSUInteger, void *, NSError **); static id rp1(id s, SEL c, id d, NSUInteger o, void *q, NSError **e) { NSError *x = nil; id r = rp0(s, c, d, o, q, &x); if (e) *e = x; if (!r) note(@"render", [d description], x, NO); return r; }
static id (*bin0)(id, SEL, const void *, size_t, NSError **); static id bin1(id s, SEL c, const void *b, size_t n, NSError **e) { NSError *x = nil; id r = bin0(s, c, b, n, &x); if (e) *e = x; note(@"metallib", nil, x, r != nil); return r; }
static void swap(Class c, SEL s, IMP n, void *o) { Method m = class_getInstanceMethod(c, s); if (m) *(IMP *)o = method_setImplementation(m, n); }
__attribute__((constructor)) static void start(void) { dir = getenv("MTL_TRACE_DIR"); Class c = NSClassFromString(@"MTLDeviceInternal"); if (!dir || !c) return;
  swap(c, @selector(newLibraryWithSource:options:error:), (IMP)lib1, &lib0); swap(c, @selector(newRenderPipelineStateWithDescriptor:options:reflection:error:), (IMP)rp1, &rp0); swap(c, NSSelectorFromString(@"newLibraryWithBytes:length:error:"), (IMP)bin1, &bin0); }
