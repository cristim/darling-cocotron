#import <AppKit/AppKit.h>
#import <objc/runtime.h>
#include <stdio.h>

#define EXPECT(cond, msg) do { if (!(cond)) { printf("FAIL: %s\n", msg); return 1; } } while (0)

// The members are the ones Apple's documentation lists for NSAccessibilityCustomAction. What is not in the public
// documentation is marked GUESS: copying of name and handler, the unset members of the other initialiser, no validation.
// Classes are resolved by name so that a build without them prints a FAIL line instead of failing to link.
static int gHandlerSaw;

@interface Performer : NSObject
@end
@implementation Performer
- (BOOL) perform {
    return YES;
}
@end

// The handler pointer as stored, read from the ivar: the getter retains and autoreleases it, which crashes on a dead stack block
// (a crash is not a failed check).
static void *storedHandler(id action) {
    return (void *) object_getIvar(action, class_getInstanceVariable([action class], "_handler"));
}

// The literal captures a local, so it is a stack block that dies when this function returns: the action has to copy it.
__attribute__((noinline)) static void installStackHandler(id action, int token, void **stackAddress) {
    BOOL (^stackHandler)(void) = ^BOOL {
        gHandlerSaw = token;
        return YES;
    };
    *stackAddress = (void *) stackHandler;
    [action setHandler: stackHandler];
}

// Same for the initialiser: the literal lives in this function's frame, which is gone when it returns.
__attribute__((noinline)) static id makeStackAction(Class cls, int token, void **stackAddress) {
    BOOL (^stackHandler)(void) = ^BOOL {
        gHandlerSaw = token;
        return YES;
    };
    *stackAddress = (void *) stackHandler;
    return [[[cls alloc] initWithName: @"Stack" handler: stackHandler] autorelease];
}

int main(void) {
    setvbuf(stdout, NULL, _IONBF, 0);
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    Class cls = NSClassFromString(@"NSAccessibilityCustomAction");
    EXPECT(cls != Nil, "NSAccessibilityCustomAction exists");

    __block int calls = 0;
    NSMutableString *name = [NSMutableString stringWithString: @"Archive"];
    NSAccessibilityCustomAction *byHandler = [[[cls alloc] initWithName: name handler: ^BOOL {
        calls++;
        return calls == 1;
    }] autorelease];
    [name setString: @"changed"];
    EXPECT([byHandler.name isEqual: @"Archive"], "the name is copied");
    EXPECT(byHandler.handler != nil && byHandler.target == nil && byHandler.selector == NULL,
           "GUESS: the handler form leaves the target nil and the selector NULL");
    EXPECT(byHandler.handler() == YES && byHandler.handler() == NO && calls == 2,
           "the handler is the one given and its result is returned");

    NSAccessibilityCustomAction *nilHandler = [[[cls alloc] initWithName: @"Plain" handler: nil] autorelease];
    EXPECT([nilHandler.name isEqual: @"Plain"] && nilHandler.handler == nil, "the handler may be nil");

    void *stackAddress = NULL;
    installStackHandler(nilHandler, 41, &stackAddress);
    EXPECT(stackAddress != NULL && storedHandler(nilHandler) != stackAddress,
           "the action holds a heap copy of the handler, not the caller's stack block");
    gHandlerSaw = 0;
    EXPECT(nilHandler.handler() == YES && gHandlerSaw == 41, "the copied handler still has the value it captured after the installing function returned");

    void *initAddress = NULL;
    NSAccessibilityCustomAction *byStack = makeStackAction(cls, 17, &initAddress);
    EXPECT(initAddress != NULL && storedHandler(byStack) != initAddress,
           "the initialiser holds a heap copy of the handler, not the caller's stack block");
    gHandlerSaw = 0;
    EXPECT(byStack.handler() == YES && gHandlerSaw == 17, "the handler given to the initialiser still works after the calling function returned");

    Performer *performer = [[Performer alloc] init];
    NSUInteger before = [performer retainCount];
    NSAccessibilityCustomAction *byTarget = [[[cls alloc] initWithName: @"Perform" target: performer selector: @selector(perform)] autorelease];
    EXPECT([performer retainCount] == before, "the target is not retained (the documentation calls it weak)");
    EXPECT([byTarget.name isEqual: @"Perform"] && byTarget.target == performer && byTarget.selector == @selector(perform),
           "the target form keeps the name, target and selector");
    EXPECT(byTarget.handler == nil, "GUESS: the target form leaves the handler nil");

    Performer *dying = [[Performer alloc] init];
    NSAccessibilityCustomAction *byDying = [[[cls alloc] initWithName: @"Dying" target: dying selector: @selector(perform)] autorelease];
    // Reading a weak property autoreleases a retain: read inside a pool so that releasing the target really deallocates it.
    BOOL readable;
    @autoreleasepool { readable = byDying.target == dying; }
    EXPECT(readable, "the target is readable while it is alive");
    [dying release];
    EXPECT(byDying.target == nil, "the target is weak: it reads nil once the target is gone");

    Performer *dyingBySetter = [[Performer alloc] init];
    byDying.target = dyingBySetter;
    @autoreleasepool { readable = byDying.target == dyingBySetter; }
    EXPECT(readable, "the setter stores the target");
    [dyingBySetter release];
    EXPECT(byDying.target == nil, "a target set through the setter is weak too");

    byTarget.name = @"Renamed";
    byTarget.selector = @selector(description);
    byTarget.target = nil;
    byTarget.handler = ^BOOL { return NO; };
    EXPECT([byTarget.name isEqual: @"Renamed"] && byTarget.selector == @selector(description) && byTarget.target == nil &&
           byTarget.handler != nil && byTarget.handler() == NO, "every property can be set (the documentation declares them all var)");
    [performer release];

    [pool drain];
    printf("PASS: NSAccessibilityCustomAction\n");
    return 0;
}
