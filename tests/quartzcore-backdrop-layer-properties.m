#import <QuartzCore/QuartzCore.h>
#include <objc/message.h>
#include <objc/runtime.h>
#include <stdio.h>

// CABackdropLayer's properties. Names come from open-source callers (WebKit, Chromium, DockDoor, Atoll, DynamicNotch, the
// airi backdrop). Everything beyond "the name exists" is a GUESS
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

// A subclass made at run time whose -valueForKey: answers a string for `scale`, so an archive of it holds a string where
// the number belongs.
static IMP superValueForKey;
static id mismatchedValueForKey(id self, SEL _cmd, NSString *key) {
    if ([key isEqual: @"scale"]) return @"text";
    return ((id (*)(id, SEL, NSString *)) superValueForKey)(self, _cmd, key);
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

        // Callers send the setter by selector (Chromium checks respondsToSelector first).
        EXPECT([backdrop respondsToSelector: @selector(setWindowServerAware:)], "the layer responds to setWindowServerAware:");
        EXPECT([backdrop respondsToSelector: @selector(isEnabled)] && ![backdrop respondsToSelector: NSSelectorFromString(@"enabled")],
               "the getter of enabled is isEnabled (and -enabled does not respond)");
        for (NSString *name in @[ @"setEnabled:", @"setScale:", @"scale", @"setBleedAmount:", @"bleedAmount", @"setIgnoresScreenClip:" ])
            EXPECT([backdrop respondsToSelector: NSSelectorFromString(name)], [[name stringByAppendingString: @" is a method"] UTF8String]);
        EXPECT(![backdrop respondsToSelector: NSSelectorFromString(@"setGroupName:")] && ![backdrop respondsToSelector: NSSelectorFromString(@"setMarginWidth:")],
               "groupName and marginWidth are not added (no caller)");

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
        for (NSString *key in [booleans arrayByAddingObjectsFromArray: @[ @"scale", @"bleedAmount" ]])
            EXPECT([readKey(copy, key) isEqual: readKey(backdrop, key)], [[key stringByAppendingString: @" survives a layer copy"] UTF8String]);
        [copy release];

        // Archive keeps every value.
        NSError *error = nil;
        NSData *data = [NSKeyedArchiver archivedDataWithRootObject: backdrop requiringSecureCoding: YES error: &error];
        EXPECT(data != nil, "a backdrop layer archives");
        CALayer *decoded = data != nil ? [NSKeyedUnarchiver unarchivedObjectOfClass: [CALayer class] fromData: data error: &error] : nil;
        EXPECT(decoded != nil && [decoded isKindOfClass: backdropClass], "it unarchives as a CABackdropLayer");
        for (NSString *key in [booleans arrayByAddingObjectsFromArray: @[ @"scale", @"bleedAmount" ]])
            EXPECT(decoded != nil && [readKey(decoded, key) isEqual: readKey(backdrop, key)], [[key stringByAppendingString: @" survives an archive"] UTF8String]);

        // An archive that holds a string under a numeric key is rejected, in both secure and plain decoding, never stored.
        superValueForKey = method_getImplementation(class_getInstanceMethod(backdropClass, @selector(valueForKey:)));
        Class mismatched = objc_allocateClassPair(backdropClass, "MismatchedBackdrop", 0);
        class_addMethod(mismatched, @selector(valueForKey:), (IMP)mismatchedValueForKey, "@@:@");
        objc_registerClassPair(mismatched);
        for (NSNumber *secure in @[ @YES, @NO ]) {
            NSString *outcome = @"layer";
            @try {
                NSError *archiveError = nil;
                NSData *bad = [NSKeyedArchiver archivedDataWithRootObject: [mismatched layer] requiringSecureCoding: [secure boolValue] error: &archiveError];
                NSError *decodeError = nil;
                id result = [secure boolValue] ? [NSKeyedUnarchiver unarchivedObjectOfClass: [CALayer class] fromData: bad error: &decodeError]
                                               : [NSKeyedUnarchiver unarchiveObjectWithData: bad];
                outcome = @"rejected";
                if ([result isKindOfClass: backdropClass])
                    outcome = [[result valueForKey: @"scale"] isKindOfClass: [NSNumber class]] ? @"layer with a number" : @"layer with a string";
            } @catch (NSException *e) {
                outcome = e.name;
            }
            NSString *message = [NSString stringWithFormat: @"a string under a numeric key is rejected (%@ decoding), got: %@", [secure boolValue] ? @"secure" : @"plain", outcome];
            EXPECT([outcome isEqual: @"rejected"] || [outcome isEqual: NSInvalidUnarchiveOperationException] || [outcome isEqual: NSInvalidArgumentException], [message UTF8String]);
        }
    }
    if (failures == 0) printf("PASS: GUESS: CABackdropLayer properties, copy and archive\n");
    return failures ? 1 : 0;
}
