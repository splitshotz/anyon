// audio_unit: AUAudioUnit made from the system's output unit plays what its provider block hands over (silence here); the
// old AudioDevice listeners register once and can be removed; the vector pow of MoltenVK gives pow's results.
#import <Foundation/Foundation.h>
#import <AVFAudio/AVFAudio.h>
#import <AudioToolbox/AudioToolbox.h>
#import <CoreAudio/CoreAudio.h>
#include <math.h>
#include <stdatomic.h>
@interface NSObject (AU)
- (id)initWithComponentDescription: (AudioComponentDescription)d error: (NSError **)e;
- (id)inputBusses; - (id)objectAtIndexedSubscript: (NSUInteger)i; - (BOOL)setFormat: (id)f error: (NSError **)e; - (AVAudioFormat *)format;
- (void)setOutputProvider: (id)b; - (BOOL)allocateRenderResourcesAndReturnError: (NSError **)e; - (BOOL)startHardwareAndReturnError: (NSError **)e; - (void)stopHardware; - (BOOL)canPerformOutput; - (BOOL)isRunning;
@end
typedef OSStatus (*Listener)(AudioDeviceID, UInt32, Boolean, AudioDevicePropertyID, void *);
extern OSStatus AudioDeviceAddPropertyListener(AudioDeviceID, UInt32, Boolean, AudioDevicePropertyID, Listener, void *), AudioDeviceRemovePropertyListener(AudioDeviceID, UInt32, Boolean, AudioDevicePropertyID, Listener);
static OSStatus heard(AudioDeviceID d, UInt32 c, Boolean i, AudioDevicePropertyID p, void *u) { return 0; }
typedef float f4 __attribute__((ext_vector_type(4))); extern f4 _simd_pow_f4(f4, f4);
#define CHECK(c, ...) if (!(c)) { printf("FAIL: " __VA_ARGS__); printf("\n"); bad = 1; }
int main(void) {
    @autoreleasepool {
        int bad = 0; f4 x = { 2, 9, 0.5f, 10 }, y = { 10, 0.5f, 3, -2 }, z = _simd_pow_f4(x, y);
        for (int i = 0; i < 4; i++) CHECK(z[i] == (float)pow(x[i], y[i]), "pow lane %d is %g", i, z[i]);
        AudioDeviceID dev = 0; UInt32 n = sizeof dev; AudioObjectPropertyAddress a = { kAudioHardwarePropertyDefaultOutputDevice, kAudioObjectPropertyScopeGlobal, 0 };
        AudioObjectGetPropertyData(kAudioObjectSystemObject, &a, 0, 0, &n, &dev);
        OSStatus s = AudioDeviceAddPropertyListener(dev, 0, 0, kAudioDevicePropertyDeviceIsAlive, heard, 0); CHECK(!s, "add listener: %d", (int)s);
        CHECK(AudioDeviceAddPropertyListener(dev, 0, 0, kAudioDevicePropertyDeviceIsAlive, heard, 0), "added twice");
        AudioDeviceRemovePropertyListener(dev, 0, 0, kAudioDevicePropertyDeviceIsAlive, heard);
        s = AudioDeviceAddPropertyListener(dev, 0, 0, kAudioDevicePropertyDeviceIsAlive, heard, 0); CHECK(!s, "add again: %d", (int)s);
        AudioComponentDescription d = { kAudioUnitType_Output, kAudioUnitSubType_DefaultOutput, kAudioUnitManufacturer_Apple }; NSError *e = nil;
        id u = [[NSClassFromString(@"AUAudioUnit") alloc] initWithComponentDescription: d error: &e]; CHECK(u, "no unit: %s", e.description.UTF8String); if (!u) return 1;
        AVAudioFormat *f = [[AVAudioFormat alloc] initStandardFormatWithSampleRate: 48000 channels: 2]; id bus = [[u inputBusses] objectAtIndexedSubscript: 0];
        CHECK([bus setFormat: f error: &e], "format: %s", e.description.UTF8String); CHECK(((AVAudioFormat *)[bus format]).sampleRate == 48000 && ((AVAudioFormat *)[bus format]).channelCount == 2, "format is %s", [(id)[bus format] description].UTF8String);
        static atomic_uint frames;
        [u setOutputProvider: ^OSStatus(AudioUnitRenderActionFlags *g, const AudioTimeStamp *t, UInt32 c, NSInteger b, AudioBufferList *l) {
            for (UInt32 i = 0; i < l->mNumberBuffers; i++) memset(l->mBuffers[i].mData, 0, l->mBuffers[i].mDataByteSize); frames += c; return 0; }];
        CHECK([u canPerformOutput], "cannot perform output"); CHECK([u allocateRenderResourcesAndReturnError: &e], "allocate: %s", e.description.UTF8String);
        CHECK([u startHardwareAndReturnError: &e], "start: %s", e.description.UTF8String); CHECK([u isRunning], "not running");
        usleep(1000000); [u stopHardware]; CHECK(frames > 24000 && frames < 96000, "%u frames in a second", frames); CHECK(![u isRunning], "still running");
        printf(bad ? "FAIL\n" : "PASS (%u frames)\n", frames); return bad;
    }
}
