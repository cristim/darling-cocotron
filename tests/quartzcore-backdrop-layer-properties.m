#import <QuartzCore/QuartzCore.h>
#include <stdio.h>

// CABackdropLayer's properties. Names come from open-source callers (WebKit, Chromium, DockDoor, Atoll, DynamicNotch, the
// airi backdrop); `groupName` and `marginWidth` have no open-source caller. Everything beyond "the name exists" is a GUESS
// (not in the public documentation, not observed on a Mac): the types, the defaults, the copy and archive behaviour, and that
// the values only change what they read back. Each message says GUESS because each expectation pins a guess.
static int failures;
#define EXPECT(cond, message)                                         \
    do {                                                              \
        if (!(cond)) {                                                \
            printf("FAIL: GUESS: %s\n", message);                     \
            failures++;                                               \
        }                                                             \
    } while (0)

static NSString *const kRaised = @"<raised>";

static id readKey(id object, NSString *key) {
    @try {
        return [object valueForKey: key];
    } @catch (NSException *e) {
        return kRaised;
    }
}

static void writeKey(id object, NSString *key, id value) {
    @try {
        [object setValue: value forKey: key];
    } @catch (NSException *e) {
    }
}

@interface Observer : NSObject
@property(assign) int count;
@end
@implementation Observer
- (void) observeValueForKeyPath: (NSString *) path ofObject: (id) object change: (NSDictionary *) change context: (void *) context {
    self.count++;
}
@end

int main(void) {
    @autoreleasepool {
        Class backdropClass = NSClassFromString(@"CABackdropLayer");
        EXPECT(backdropClass != Nil && [backdropClass isSubclassOfClass: [CALayer class]], "CABackdropLayer is a CALayer subclass");
        if (backdropClass == Nil) return 1;
        CALayer *backdrop = [backdropClass layer];

        NSArray *booleans = @[ @"windowServerAware", @"enabled", @"allowsSubstituteColor", @"allowsGroupBlending",
                               @"allowsInPlaceFiltering", @"disablesOccludedBackdropBlurs", @"ignoresOffscreenGroups",
                               @"ignoresScreenClip" ];
        for (NSString *key in booleans) {
            id expectedDefault = [key isEqual: @"enabled"] ? @YES : @NO;
            EXPECT([readKey(backdrop, key) isEqual: expectedDefault], [[key stringByAppendingString: @" has its guessed default"] UTF8String]);
            writeKey(backdrop, key, @([expectedDefault boolValue] ? NO : YES));
            EXPECT([readKey(backdrop, key) isEqual: @(![expectedDefault boolValue])], [[key stringByAppendingString: @" reads back what was set"] UTF8String]);
        }
        EXPECT([readKey(backdrop, @"scale") isEqual: @1.0], "scale starts at 1");
        writeKey(backdrop, @"scale", @0.25);
        EXPECT([readKey(backdrop, @"scale") isEqual: @0.25], "scale reads back 0.25");
        EXPECT([readKey(backdrop, @"bleedAmount") isEqual: @0.0], "bleedAmount starts at 0");
        writeKey(backdrop, @"bleedAmount", @2.5);
        EXPECT([readKey(backdrop, @"bleedAmount") isEqual: @2.5], "bleedAmount reads back what was set");
        EXPECT([readKey(backdrop, @"marginWidth") isEqual: @0.0], "marginWidth starts at 0");
        writeKey(backdrop, @"marginWidth", @4.0);
        EXPECT([readKey(backdrop, @"marginWidth") isEqual: @4.0], "marginWidth reads back what was set");
        EXPECT(readKey(backdrop, @"groupName") == nil, "groupName starts nil");
        NSMutableString *name = [NSMutableString stringWithString: @"glass"];
        writeKey(backdrop, @"groupName", name);
        [name appendString: @"-changed"];
        EXPECT([readKey(backdrop, @"groupName") isEqual: @"glass"], "groupName is copied");

        // Callers send the setter by selector (Chromium checks respondsToSelector first).
        EXPECT([backdrop respondsToSelector: @selector(setWindowServerAware:)], "the layer responds to setWindowServerAware:");

        // Atoll and DynamicNotch observe windowServerAware and scale.
        Observer *observer = [[Observer alloc] init];
        [backdrop addObserver: observer forKeyPath: @"windowServerAware" options: NSKeyValueObservingOptionNew context: NULL];
        writeKey(backdrop, @"windowServerAware", @NO);
        writeKey(backdrop, @"windowServerAware", @YES);
        [backdrop removeObserver: observer forKeyPath: @"windowServerAware"];
        EXPECT(observer.count == 2, "key-value observing of windowServerAware sees both changes");
        [observer release];

        // The ordinary layer properties are unaffected, and it still works as a layer with filters.
        backdrop.opacity = 0.5;
        EXPECT(backdrop.opacity == 0.5, "a backdrop layer works as a layer");

        // -initWithLayer: carries every value.
        CALayer *copy = [[backdropClass alloc] initWithLayer: backdrop];
        for (NSString *key in [booleans arrayByAddingObjectsFromArray: @[ @"scale", @"bleedAmount", @"marginWidth", @"groupName" ]])
            EXPECT([readKey(copy, key) isEqual: readKey(backdrop, key)], [[key stringByAppendingString: @" survives a layer copy"] UTF8String]);
        [copy release];

        // Archive keeps every value.
        NSError *error = nil;
        NSData *data = [NSKeyedArchiver archivedDataWithRootObject: backdrop requiringSecureCoding: YES error: &error];
        EXPECT(data != nil, "a backdrop layer archives");
        CALayer *decoded = data != nil ? [NSKeyedUnarchiver unarchivedObjectOfClass: [CALayer class] fromData: data error: &error] : nil;
        EXPECT(decoded != nil && [decoded isKindOfClass: backdropClass], "it unarchives as a CABackdropLayer");
        for (NSString *key in [booleans arrayByAddingObjectsFromArray: @[ @"scale", @"bleedAmount", @"marginWidth", @"groupName" ]])
            EXPECT(decoded != nil && [readKey(decoded, key) isEqual: readKey(backdrop, key)], [[key stringByAppendingString: @" survives an archive"] UTF8String]);
    }
    if (failures == 0) printf("PASS: GUESS: CABackdropLayer properties, copy and archive\n");
    return failures ? 1 : 0;
}
