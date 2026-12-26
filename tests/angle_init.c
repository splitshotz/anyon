// Starts ANGLE (the GL-on-Metal library inside every Chromium/Electron app) from an app bundle: angle_init <libEGL.dylib>
#include <dlfcn.h>
#include <stdio.h>
typedef void *P; typedef long A;
static void cb(unsigned e, const char *cmd, int type, P t, P o, const char *m) { printf("  [%#x] %s: %s\n", e, cmd, m); }
int main(int c, char **v) { setvbuf(stdout, 0, _IONBF, 0);
  P h = dlopen(v[1], RTLD_NOW); if (!h) { printf("dlopen: %s\n", dlerror()); return 1; }
  P (*gp)(const char *) = dlsym(h, "eglGetProcAddress"); unsigned (*err)(void) = dlsym(h, "eglGetError"); const char *(*qs)(P, int) = dlsym(h, "eglQueryString"); int (*init)(P, int *, int *) = dlsym(h, "eglInitialize");
  int (*dbg)(P, const A *) = gp("eglDebugMessageControlKHR"); A on[] = {0x33B9,1,0x33BA,1,0x33BB,1,0x33BC,1,0x3038}; if (dbg) dbg(cb, on);
  P (*gpd)(unsigned, P, const int *) = gp("eglGetPlatformDisplayEXT"); int at[] = {0x3203, 0x3489, 0x3038}; // ANGLE type = Metal
  P d = gpd(0x3202, 0, at); int a = 0, b = 0; int ok = init(d, &a, &b);
  printf("display %p initialize=%d version %d.%d error %#x\nvendor: %s\nversion: %s\n", d, ok, a, b, err(), ok ? qs(d, 0x3053) : "-", ok ? qs(d, 0x3054) : "-"); return !ok; }
