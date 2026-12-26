// xdnd <window id> <file> [hover-only]: drop a file on a window with the real X11 drag-and-drop protocol, for tests on a hidden display.
#include <X11/Xatom.h>
#include <X11/Xlib.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
static Display *d; static Window me, to;
static Atom A(const char *n) { return XInternAtom(d, n, False); }
static void say(const char *type, long a, long b, long c, long e) {
    XEvent m = {.xclient = {.type = ClientMessage, .window = to, .message_type = A(type), .format = 32, .data.l = {me, a, b, c, e}}};
    XSendEvent(d, to, False, NoEventMask, &m); XFlush(d);
}
static int wait_for(const char *type, const char *uri) {
    for (int i = 0; i < 300; i++, usleep(10000)) while (XPending(d)) {
        XEvent e; XNextEvent(d, &e);
        if (e.type == ClientMessage && e.xclient.message_type == A(type)) return 1 + (int)(e.xclient.data.l[1] & 1);
        if (e.type == SelectionRequest) {
            XSelectionRequestEvent *r = &e.xselectionrequest;
            XChangeProperty(d, r->requestor, r->property, r->target, 8, PropModeReplace, (const unsigned char *)uri, (int)strlen(uri));
            XEvent n = {.xselection = {.type = SelectionNotify, .requestor = r->requestor, .selection = r->selection, .target = r->target, .property = r->property, .time = r->time}};
            XSendEvent(d, r->requestor, False, 0, &n); XFlush(d);
        }
    }
    return 0;
}
int main(int c, char **v) {
    if (c < 3 || !(d = XOpenDisplay(0))) return 2;
    to = strtoul(v[1], 0, 0); me = XCreateSimpleWindow(d, DefaultRootWindow(d), 0, 0, 1, 1, 0, 0, 0);
    char uri[8192] = "file://"; size_t n = 7;
    for (const char *p = v[2]; *p && n < sizeof uri - 8; p++) n += (size_t)sprintf(uri + n, strchr(" %#?", *p) ? "%%%02X" : "%c", (unsigned char)*p);
    strcat(uri, "\r\n");
    XSetSelectionOwner(d, A("XdndSelection"), me, CurrentTime);
    say("XdndEnter", 5L << 24, (long)A("text/uri-list"), 0, 0);
    int wx, wy; Window ch; XTranslateCoordinates(d, to, DefaultRootWindow(d), 200, 200, &wx, &wy, &ch);
    int st = 0;
    for (int i = 0; i < 3; i++) { say("XdndPosition", 0, (long)wx << 16 | wy, CurrentTime, (long)A("XdndActionCopy")); st = wait_for("XdndStatus", uri); }
    printf("accepted: %s\n", st == 2 ? "yes" : "no");
    if (c > 3) { sleep(2); say("XdndLeave", 0, 0, 0, 0); return 0; }
    if (st != 2) return 1;
    say("XdndDrop", 0, CurrentTime, 0, 0);
    printf("finished: %s\n", wait_for("XdndFinished", uri) ? "yes" : "no");
    return 0;
}
