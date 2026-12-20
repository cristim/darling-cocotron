// +[UIFont _setLabelFontSize:], the UIKit-private class method UIKitCore sends while an application starts, and the
// public +[UIFont labelFontSize] it feeds (documented only as "the standard font size, in points, for labels":
// https://developer.apple.com/documentation/uikit/uifont/labelfontsize). Nothing public gives the private setter's
// contract; the expectations below are the GUESSES recorded in UIFont.h and are the only ones the code is held to:
//   - the setter stores the size labelFontSize answers (process-wide, last call wins, any value as given);
//   - labelFontSize raises while no size was stored (no invented default);
//   - an unknown private selector stays unrecognized.
// The test is built against the tree's headers and run against AppKit images with and without the change, so the
// new selectors are reached through respondsToSelector: and objc_msgSend: a base image prints FAIL lines, not a crash.
// The process starts with no stored size, so the "before" check must run first.
#import <Foundation/Foundation.h>
#import <AppKit/AppKit.h>
#include <objc/message.h>
#include <stdio.h>

static int failed;

// Looked up by name so the test links against an AppKit that has no UIFont (the proof harness links against one).
static id uifontClass(void) { return NSClassFromString(@"UIFont"); }

static void expectThat(BOOL ok, NSString *message) {
    if (!ok) { printf("FAIL: %s\n", [message UTF8String]); failed = 1; }
}

typedef void (*SetterFn)(id, SEL, CGFloat);
typedef CGFloat (*GetterFn)(id, SEL);

static void setLabel(CGFloat size) {
    ((SetterFn) objc_msgSend)(uifontClass(), NSSelectorFromString(@"_setLabelFontSize:"), size);
}

// Returns whether the read answered; a raised exception is reported through *name.
static BOOL readLabel(CGFloat *size, NSString **name) {
    @try {
        *size = ((GetterFn) objc_msgSend)(uifontClass(), NSSelectorFromString(@"labelFontSize"));
        return YES;
    } @catch (NSException *e) {
        *name = [e name];
        return NO;
    }
}

@interface SetFromOtherThread : NSObject
+ (void) run: (id) unused;
@end
@implementation SetFromOtherThread
+ (void) run: (id) unused {
    @autoreleasepool { setLabel(23.0); }
}
@end

int main(void) {
    @autoreleasepool {
        id uifont = uifontClass();
        expectThat(uifont != nil, @"UIFont is exported");
        if (uifont == nil) { return 1; }
        BOOL hasSetter = [uifont respondsToSelector: NSSelectorFromString(@"_setLabelFontSize:")];
        BOOL hasGetter = [uifont respondsToSelector: NSSelectorFromString(@"labelFontSize")];
        expectThat(hasSetter, @"+[UIFont _setLabelFontSize:] is recognized");
        expectThat(hasGetter, @"+[UIFont labelFontSize] is recognized");
        if (!hasSetter || !hasGetter) { return 1; }

        CGFloat appKitLabel = [NSFont labelFontSize];

        CGFloat size = -1;
        NSString *name = nil;
        BOOL answered = readLabel(&size, &name);
        expectThat(!answered, @"labelFontSize raises while no size was stored (GUESS: no default is documented)");
        expectThat(answered || [name isEqualToString: NSInternalInconsistencyException],
              [NSString stringWithFormat: @"the raised exception is NSInternalInconsistencyException, not %@", name]);

        // Not an exactly representable single: a float round trip would change the value.
        setLabel(14.3);
        answered = readLabel(&size, &name);
        expectThat(answered, @"labelFontSize answers once a size was stored");
        expectThat(answered && size == 14.3, [NSString stringWithFormat: @"the stored size 14.3 is answered unchanged, not %.17g", size]);
        expectThat(answered && size != appKitLabel, @"the stored size is the answer, not the NSFont label size");

        setLabel(17.0);
        answered = readLabel(&size, &name);
        expectThat(answered && size == 17.0, [NSString stringWithFormat: @"the last stored size wins: 17, not %.17g", size]);

        // GUESS: no argument range is observed, so zero is stored like any other value.
        setLabel(0.0);
        answered = readLabel(&size, &name);
        expectThat(answered && size == 0.0, @"a stored zero is answered as zero and does not count as unset");

        // One process-wide setting: a size stored on another thread is read here.
        setLabel(11.0);
        NSThread *thread = [[NSThread alloc] initWithTarget: [SetFromOtherThread class] selector: @selector(run:) object: nil];
        [thread start];
        while (![thread isFinished]) { [NSThread sleepForTimeInterval: 0.01]; }
        answered = readLabel(&size, &name);
        expectThat(answered && size == 23.0, [NSString stringWithFormat: @"a size stored on another thread is visible here: 23, not %.17g", size]);

        // The setting is the label size only: the AppKit label size and existing fonts are untouched.
        expectThat([NSFont labelFontSize] == appKitLabel, @"the NSFont label size is not changed by the UIKit setter");
        id font = [uifont systemFontOfSize: 17];
        expectThat([(id) font pointSize] == 17, @"fonts made after the setter keep the requested size");

        // Fail loud: a private selector nobody has named is not answered.
        SEL unknown = NSSelectorFromString(@"_setNoSuchFontSize:");
        expectThat(![uifont respondsToSelector: unknown], @"an unknown private selector is not recognized");
        BOOL raised = NO;
        @try {
            ((SetterFn) objc_msgSend)(uifont, unknown, 9.0);
        } @catch (NSException *e) {
            raised = [[e name] isEqualToString: NSInvalidArgumentException] && [[e reason] containsString: @"unrecognized selector"];
        }
        expectThat(raised, @"sending an unknown private selector raises NSInvalidArgumentException (unrecognized selector)");
    }
    if (!failed) { printf("PASS\n"); }
    return failed;
}
