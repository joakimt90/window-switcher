#import <Foundation/Foundation.h>

typedef struct {
    int32_t identifier;
    CGPoint position;
} WSTrackpadContact;

typedef void (^WSTrackpadFrameHandler)(uintptr_t device, const WSTrackpadContact * _Nonnull contacts, int count);

// Start and stop on the main thread. Frames are delivered on the main thread.
BOOL WSStartTrackpadCapture(WSTrackpadFrameHandler _Nonnull handler);
void WSStopTrackpadCapture(void);
