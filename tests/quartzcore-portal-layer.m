#import <QuartzCore/QuartzCore.h>
#include <stdio.h>

// CAPortalLayer's properties. Names and types come from open-source callers (WebKit's QuartzCoreSPI.h, FluidInterfaceKit,
// Datadog session replay, Telegram for macOS), which use them through key-value coding. Everything checked here beyond
// "the name exists and holds a boolean or a layer" is a GUESS (not in the public documentation, not observed on a Mac):
// the defaults, the weak reference, the copy and archive behaviour, and that no property draws or hides anything. Each
// message says GUESS because each expectation pins a guess.
static int failures;
#define EXPECT(cond, message)                                         \
    do {                                                              \
        if (!(cond)) {                                                \
            printf("FAIL: GUESS: %s\n", message);                     \
            failures++;                                               \
        }                                                             \
    } while (0)

static NSArray *booleanKeys(void) {
    return @[ @"matchesPosition", @"matchesTransform", @"matchesOpacity", @"hidesSourceLayer", @"allowsBackdropGroups" ];
}

// The six names raise NSUnknownKeyException on a plain CALayer subclass (the state before this change): a raised
// exception reads as the string below, so the expectations fail instead of the test aborting.
static NSString *const kRaised = @"<raised>";

static id readKey(CALayer *layer, NSString *key) {
    @try {
        return [layer valueForKey: key];
    } @catch (NSException *e) {
        return kRaised;
    }
}

static void writeKey(CALayer *layer, NSString *key, id value) {
    @try {
        [layer setValue: value forKey: key];
    } @catch (NSException *e) {
    }
}

static BOOL keyWorks(CALayer *layer, NSString *key, id value) {
    @try {
        [layer setValue: value forKey: key];
        [layer valueForKey: key];
        return YES;
    } @catch (NSException *e) {
        return NO;
    }
}

int main(void) {
    @autoreleasepool {
        Class portalClass = NSClassFromString(@"CAPortalLayer");
        EXPECT(portalClass != Nil && [portalClass isSubclassOfClass: [CALayer class]], "CAPortalLayer is a CALayer subclass");
        if (portalClass == Nil) return 1;

        CALayer *portal = [portalClass layer];
        for (NSString *key in booleanKeys()) {
            EXPECT([readKey(portal, key) isEqual: @NO], [[key stringByAppendingString: @" starts NO"] UTF8String]);
            EXPECT(keyWorks(portal, key, @YES), [[key stringByAppendingString: @" accepts key-value coding"] UTF8String]);
            EXPECT([readKey(portal, key) isEqual: @YES], [[key stringByAppendingString: @" reads back YES"] UTF8String]);
            writeKey(portal, key, @NO);
            EXPECT([readKey(portal, key) isEqual: @NO], [[key stringByAppendingString: @" reads back NO"] UTF8String]);
        }
        EXPECT(readKey(portal, @"sourceLayer") == nil, "sourceLayer starts nil");
        // Callers also send the accessors by selector.
        for (NSString *name in @[ @"setSourceLayer:", @"setMatchesPosition:", @"setMatchesTransform:", @"setMatchesOpacity:",
                                  @"setHidesSourceLayer:", @"setAllowsBackdropGroups:", @"sourceLayer", @"matchesPosition",
                                  @"matchesTransform", @"matchesOpacity", @"hidesSourceLayer", @"allowsBackdropGroups" ]) {
            NSString *message = [name stringByAppendingString: @" is a method"];
            EXPECT([portal respondsToSelector: NSSelectorFromString(name)], [message UTF8String]);
        }

        // sourceLayer through key-value coding, as every caller sets it.
        CALayer *source = [CALayer layer];
        EXPECT(keyWorks(portal, @"sourceLayer", source), "sourceLayer accepts key-value coding");
        EXPECT(readKey(portal, @"sourceLayer") == source, "sourceLayer reads back the layer");
        writeKey(portal, @"sourceLayer", nil);
        EXPECT(readKey(portal, @"sourceLayer") == nil, "sourceLayer clears with nil");

        // Weak: the portal does not keep the source alive and never reads a freed one.
        CALayer *weakHolder = nil;
        @autoreleasepool {
            CALayer *shortLived = [[CALayer alloc] init];
            writeKey(portal, @"sourceLayer", shortLived);
            weakHolder = readKey(portal, @"sourceLayer");
            EXPECT(weakHolder == shortLived, "the source is readable while it lives");
            [shortLived release];
        }
        EXPECT(readKey(portal, @"sourceLayer") == nil, "sourceLayer is weak: nil once the source is released");

        BOOL raised = NO;
        @try {
            [portal setValue: @"not a layer" forKey: @"sourceLayer"];
        } @catch (NSException *e) {
            raised = [[e name] isEqual: NSInvalidArgumentException];
        }
        EXPECT(raised, "a source that is not a layer raises NSInvalidArgumentException");

        // Nothing draws or hides: setting the properties, in either order, leaves the source and the portal's own state alone.
        source.hidden = NO;
        writeKey(portal, @"hidesSourceLayer", @YES);
        writeKey(portal, @"sourceLayer", source);
        EXPECT(!source.hidden, "hidesSourceLayer hides nothing: no portal drawing exists (flag first, then source)");
        writeKey(portal, @"hidesSourceLayer", @NO);
        writeKey(portal, @"hidesSourceLayer", @YES);
        EXPECT(!source.hidden, "hidesSourceLayer hides nothing: no portal drawing exists (source first, then flag)");
        EXPECT(portal.sublayers.count == 0 && portal.contents == nil, "a portal holds no content of its own");

        // A copy (-initWithLayer:, the presentation-layer copy) and an archive carry the booleans: checked with every
        // boolean YES (a dropped one reads NO) and with every boolean NO (one that is made up reads YES).
        for (NSNumber *state in @[ @YES, @NO ]) {
            for (NSString *key in booleanKeys()) writeKey(portal, key, state);
            NSString *label = [state boolValue] ? @"YES" : @"NO";
            CALayer *copy = [[portalClass alloc] initWithLayer: portal];
            EXPECT(readKey(copy, @"sourceLayer") == source, "a layer copy keeps the source");
            for (NSString *key in booleanKeys()) {
                NSString *message = [NSString stringWithFormat: @"a layer copy keeps %@ %@", key, label];
                EXPECT([readKey(copy, key) isEqual: state], [message UTF8String]);
            }
            [copy release];

            // The archive carries the booleans but not the source layer (a weak reference to a layer elsewhere).
            NSError *error = nil;
            NSData *data = [NSKeyedArchiver archivedDataWithRootObject: portal requiringSecureCoding: YES error: &error];
            EXPECT(data != nil, "a portal archives");
            CALayer *decoded = data != nil ? [NSKeyedUnarchiver unarchivedObjectOfClass: [CALayer class] fromData: data error: &error] : nil;
            EXPECT(decoded != nil && [decoded isKindOfClass: portalClass], "a portal unarchives as a CAPortalLayer");
            for (NSString *key in booleanKeys()) {
                NSString *message = [NSString stringWithFormat: @"an archive keeps %@ %@", key, label];
                EXPECT([readKey(decoded, key) isEqual: state], [message UTF8String]);
            }
            EXPECT(decoded != nil && readKey(decoded, @"sourceLayer") == nil, "an archive does not carry the source layer");
        }

        // It still works as a layer.
        portal.opacity = 0.5;
        EXPECT(portal.opacity == 0.5, "a portal works as a layer");
    }
    if (failures == 0) printf("PASS: GUESS: CAPortalLayer properties, weak source, copy and archive\n");
    return failures ? 1 : 0;
}
