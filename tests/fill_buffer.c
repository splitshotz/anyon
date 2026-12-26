// fill_buffer: AudioConverterFillBuffer (sizes in bytes) converts what its input callback hands over, in pieces, to the
// end; and locale_charset is reachable through libiconv.
#include <AudioToolbox/AudioToolbox.h>
#include <stdio.h>
#include <string.h>
extern const char *locale_charset(void);
static short in[1000]; static UInt32 at;
static OSStatus feed(AudioConverterRef c, UInt32 *size, void **data, void *user) {
    UInt32 left = sizeof in - at, n = left < 300 ? left : 300; if (n > *size) n = *size & ~3u;
    *data = (char *)in + at; *size = n; at += n; return 0;
}
int main(void) {
    int bad = 0; for (int i = 0; i < 1000; i++) in[i] = (short)(i * 30);
    AudioStreamBasicDescription s = { 48000, kAudioFormatLinearPCM, kAudioFormatFlagIsSignedInteger | kAudioFormatFlagIsPacked, 4, 1, 4, 2, 16 };
    AudioStreamBasicDescription d = { 48000, kAudioFormatLinearPCM, kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked, 8, 1, 8, 2, 32 };
    AudioConverterRef c; if (AudioConverterNew(&s, &d, &c)) { printf("FAIL: no converter\n"); return 1; }
    static float out[1100]; UInt32 got = 0;
    for (;;) { UInt32 n = 1024; if (n > sizeof out - got) n = sizeof out - got; OSStatus e = AudioConverterFillBuffer(c, feed, 0, &n, (char *)out + got);
        if (e) { printf("FAIL: status %d\n", (int)e); return 1; } if (!n) break; got += n; }
    if (got != 4000) { printf("FAIL: %u bytes, wanted 4000\n", (unsigned)got); bad = 1; }
    for (int i = 0; i < 1000; i++) if (out[i] < in[i] / 32768.f - 1e-4 || out[i] > in[i] / 32768.f + 1e-4) { printf("FAIL: sample %d is %f\n", i, out[i]); bad = 1; break; }
    const char *n = locale_charset(); if (!n || !*n) { printf("FAIL: charset\n"); bad = 1; }
    printf(bad ? "FAIL\n" : "PASS (%s)\n", n); return bad;
}
