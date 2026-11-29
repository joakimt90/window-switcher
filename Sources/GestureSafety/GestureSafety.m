#import "GestureSafety.h"
#include <dlfcn.h>
#include <math.h>
#include <stdatomic.h>

// Private MultitouchSupport frame ABI. Keep it isolated from the Swift recognizer.
typedef struct {
    int32_t frame;
    double timestamp;
    int32_t identifier;
    int32_t state;
    int32_t fingerID;
    int32_t handID;
    float x, y, velocityX, velocityY;
    uint32_t remainingFields[12];
} MTContact;
_Static_assert(sizeof(MTContact) == 96 && offsetof(MTContact, x) == 32, "Unexpected MTContact layout");

typedef int32_t (*MTFrameCallback)(CFTypeRef, const MTContact *, int, double, int);
static CFArrayRef (*createDevices)(void);
static int (*startDevice)(CFTypeRef, int);
static int (*stopDevice)(CFTypeRef);
static void (*registerFrame)(CFTypeRef, MTFrameCallback);
static void (*unregisterFrame)(CFTypeRef, MTFrameCallback);

static CFMutableArrayRef activeDevices;
static WSTrackpadFrameHandler frameHandler;
static _Atomic(uint64_t) generation;

typedef struct {
    WSTrackpadContact contacts[5];
    int count;
} WSContactFrame;

static int32_t receiveFrame(CFTypeRef device, const MTContact *contacts, int count, double timestamp, int frame) {
    uint64_t frameGeneration = atomic_load(&generation);
    if (count < 0 || count > 16 || (count > 0 && contacts == NULL)) return 0;

    // Only copy the scalar data needed for recognition. MultitouchSupport owns contacts.
    WSContactFrame snapshot = {0};
    for (int i = 0; i < count; i++) {
        MTContact contact = contacts[i];
        if (contact.state != 3 && contact.state != 4) continue;
        if (!isfinite(contact.x) || !isfinite(contact.y)) {
            snapshot.count = 0;
            break;
        }
        snapshot.contacts[snapshot.count++] = (WSTrackpadContact){contact.identifier, CGPointMake(contact.x, contact.y)};
        if (snapshot.count == 5) break;
    }
    uintptr_t deviceKey = (uintptr_t)device;
    dispatch_async(dispatch_get_main_queue(), ^{
        if (frameGeneration == atomic_load(&generation) && frameHandler) {
            frameHandler(deviceKey, snapshot.contacts, snapshot.count);
        }
    });
    return 0;
}

BOOL WSStartTrackpadCapture(WSTrackpadFrameHandler handler) {
    if (activeDevices) return YES;
    // Hold the framework open for the life of the process, including callbacks in flight.
    static void *framework;
    if (!framework) {
        framework = dlopen("/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport", RTLD_LAZY | RTLD_LOCAL);
    }
    if (!framework) return NO;
    createDevices = dlsym(framework, "MTDeviceCreateList");
    startDevice = dlsym(framework, "MTDeviceStart");
    stopDevice = dlsym(framework, "MTDeviceStop");
    registerFrame = dlsym(framework, "MTRegisterContactFrameCallback");
    unregisterFrame = dlsym(framework, "MTUnregisterContactFrameCallback");
    if (!createDevices || !startDevice || !stopDevice || !registerFrame || !unregisterFrame) return NO;

    CFArrayRef devices = createDevices();
    if (!devices) return NO;
    frameHandler = [handler copy];
    activeDevices = CFArrayCreateMutable(kCFAllocatorDefault, 0, &kCFTypeArrayCallBacks);
    for (CFIndex i = 0; i < CFArrayGetCount(devices); i++) {
        CFTypeRef device = CFArrayGetValueAtIndex(devices, i);
        registerFrame(device, receiveFrame);
        if (startDevice(device, 0) == 0) {
            CFArrayAppendValue(activeDevices, device);
        } else {
            unregisterFrame(device, receiveFrame);
        }
    }
    CFRelease(devices);
    if (CFArrayGetCount(activeDevices) > 0) return YES;
    WSStopTrackpadCapture();
    return NO;
}

void WSStopTrackpadCapture(void) {
    if (!activeDevices) return;
    for (CFIndex i = 0; i < CFArrayGetCount(activeDevices); i++) {
        CFTypeRef device = CFArrayGetValueAtIndex(activeDevices, i);
        unregisterFrame(device, receiveFrame);
        stopDevice(device);
    }
    atomic_fetch_add(&generation, 1);
    CFRelease(activeDevices);
    activeDevices = NULL;
#if !__has_feature(objc_arc)
    [frameHandler release];
#endif
    frameHandler = nil;
}
