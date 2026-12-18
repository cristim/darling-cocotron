#import <AppKit/NSTextView.h>
#import <Foundation/Foundation.h>

// The object an NSTextView hands out as its text checking controller. It keeps its client; spelling and grammar checking are not
// done here, so every other message is logged and ignored (the catch-all of Cocotron's unimplemented classes).
@interface NSTextCheckingController : NSObject {
    id _client;
}

- (instancetype)initWithClient:(id)client;
- (void)invalidate;   // a no-op: nothing is checked here
@property(readonly, assign) id client;   // not retained: the client owns the controller

@end

@interface NSTextView (NSTextCheckingController)
@property(readonly, strong) NSTextCheckingController *textCheckingController;
@end
