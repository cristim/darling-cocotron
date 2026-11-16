// The four UIKit class-level font size properties (labelFontSize, buttonFontSize, systemFontSize,
// smallSystemFontSize; documented only as "the standard font size, in points, for labels", "... for buttons", "the
// size, in points, of the standard system font" and "... of the standard small system font":
// https://developer.apple.com/documentation/uikit/uifont/labelfontsize and its three siblings) and the UIKit-private
// class methods that UIKitCore sends while an application starts to store them (+_setLabelFontSize: and its three
// siblings; not in the public documentation, observed only as selector names in guest exception text).
//
// QUIRK test: nothing public gives the private setters' contract, so the expectations are the GUESSES recorded in
// UIFont.m, and the only ones the code is held to:
//   - a setter stores the size its getter answers: process-wide, last call wins, any value as given (zero, negative
//     and NaN included: no argument range is observed, so none is enforced);
//   - a getter raises NSInternalInconsistencyException while no size was stored (no default is documented);
//   - the four sizes are independent;
//   - an unknown private selector stays unrecognized.
// Thread safety is NOT claimed beyond "one process-wide setting that every thread sees"; the test cannot detect a
// missing lock. It does detect a lock left held after the getter raised (a worker thread that cannot store in 5 s).
//
// The selectors are reached through respondsToSelector: and objc_msgSend, so an AppKit without them prints FAIL lines
// instead of crashing. The process starts with no stored size, so the "unset" checks run first.
#import <Foundation/Foundation.h>
#import <AppKit/AppKit.h>
#include <math.h>
#include <objc/message.h>
#include <stdio.h>
#include <stdlib.h>

static int failed;

static id uifontClass(void) { return NSClassFromString(@"UIFont"); }

static void expectThat(BOOL ok, NSString *message) {
    if (!ok) { printf("FAIL: %s\n", [message UTF8String]); failed = 1; }
}

typedef void (*SetterFn)(id, SEL, CGFloat);
typedef CGFloat (*GetterFn)(id, SEL);

typedef struct { const char *getter; const char *setter; double stored; } Row;
static Row rows[] = {
    { "labelFontSize", "_setLabelFontSize:", 14.3 },
    { "buttonFontSize", "_setButtonFontSize:", 17.1 },
    { "systemFontSize", "_setSystemFontSize:", 11.7 },
    { "smallSystemFontSize", "_setSmallSystemFontSize:", 9.9 },
};
#define ROWS ((int) (sizeof rows / sizeof rows[0]))

static void setSize(const Row *r, CGFloat size) {
    ((SetterFn) objc_msgSend)(uifontClass(), sel_registerName(r->setter), size);
}

// Whether the read answered; a raised exception is reported through *name.
static BOOL readSize(const Row *r, CGFloat *size, NSString **name) {
    @try {
        *size = ((GetterFn) objc_msgSend)(uifontClass(), sel_registerName(r->getter));
        return YES;
    } @catch (NSException *e) {
        *name = [e name];
        return NO;
    }
}

static NSString *fmt(const char *format, ...);
static NSString *fmt(const char *format, ...) {
    va_list args;
    va_start(args, format);
    NSString *s = [[[NSString alloc] initWithFormat: [NSString stringWithUTF8String: format] arguments: args] autorelease];
    va_end(args);
    return s;
}

// Stores a size on another thread. A bounded wait, because the guest has no timeout(1): a lock left held makes the
// worker block forever.
@interface Worker : NSObject {
@public
    const Row *row;
    CGFloat value;
    volatile BOOL done;
}
- (void) run: (id) unused;
@end
@implementation Worker
- (void) run: (id) unused {
    @autoreleasepool { setSize(row, value); }
    done = YES;
}
@end

static BOOL storeOnOtherThread(const Row *r, CGFloat value) {
    Worker *worker = [[[Worker alloc] init] autorelease];
    worker->row = r;
    worker->value = value;
    NSThread *thread = [[[NSThread alloc] initWithTarget: worker selector: @selector(run:) object: nil] autorelease];
    [thread start];
    for (int i = 0; i < 500 && !worker->done; i++) { [NSThread sleepForTimeInterval: 0.01]; }
    return worker->done;
}

int main(void) {
    @autoreleasepool {
        id uifont = uifontClass();
        expectThat(uifont != nil, @"UIFont is exported");
        if (uifont == nil) { return 1; }
        BOOL missing = NO;
        for (int i = 0; i < ROWS; i++) {
            BOOL hasGetter = [uifont respondsToSelector: sel_registerName(rows[i].getter)];
            BOOL hasSetter = [uifont respondsToSelector: sel_registerName(rows[i].setter)];
            expectThat(hasGetter, fmt("+[UIFont %s] is recognized", rows[i].getter));
            expectThat(hasSetter, fmt("+[UIFont %s] is recognized", rows[i].setter));
            missing = missing || !hasGetter || !hasSetter;
        }
        if (missing) { return 1; }
        CGFloat appKitLabel = [NSFont labelFontSize];

        // Unset: every getter raises, and the raise leaves the lock released.
        for (int i = 0; i < ROWS; i++) {
            CGFloat size = -1;
            NSString *name = nil;
            BOOL answered = readSize(&rows[i], &size, &name);
            expectThat(!answered, fmt("%s raises while no size was stored (GUESS: no default is documented)", rows[i].getter));
            expectThat(answered || [name isEqualToString: NSInternalInconsistencyException],
                       fmt("the exception raised by %s is NSInternalInconsistencyException, not %s", rows[i].getter, [name UTF8String]));
        }
        BOOL released = storeOnOtherThread(&rows[0], 5.0);
        expectThat(released, @"the lock is released after the unset read raised (a worker could not store within 5 s)");
        if (!released) { return 1; }

        // Store each size in turn; every other size keeps its own state (unset stays unset, stored stays stored).
        for (int i = 0; i < ROWS; i++) {
            setSize(&rows[i], rows[i].stored);
            for (int j = 0; j < ROWS; j++) {
                CGFloat size = -1;
                NSString *name = nil;
                BOOL answered = readSize(&rows[j], &size, &name);
                if (j <= i) {
                    expectThat(answered && size == rows[j].stored,
                               fmt("after %s the stored size %.17g of %s is answered unchanged, not %.17g",
                                   rows[i].setter, rows[j].stored, rows[j].getter, size));
                } else {
                    expectThat(!answered, fmt("%s does not answer %s", rows[i].setter, rows[j].getter));
                }
            }
        }

        for (int i = 0; i < ROWS; i++) {
            CGFloat size = -1;
            NSString *name = nil;
            BOOL answered;

            setSize(&rows[i], 99.0);
            setSize(&rows[i], 15.0);
            answered = readSize(&rows[i], &size, &name);
            expectThat(answered && size == 15.0, fmt("%s: the last stored size wins: 15, not %.17g", rows[i].getter, size));

            // GUESS: no argument range is observed, so zero, a negative size and NaN are stored as given.
            setSize(&rows[i], 0.0);
            answered = readSize(&rows[i], &size, &name);
            expectThat(answered && size == 0.0, fmt("%s: a stored zero is answered as zero and does not count as unset", rows[i].getter));
            setSize(&rows[i], -3.5);
            answered = readSize(&rows[i], &size, &name);
            expectThat(answered && size == -3.5, fmt("%s: a negative size is stored as given, not as %.17g", rows[i].getter, size));
            setSize(&rows[i], NAN);
            answered = readSize(&rows[i], &size, &name);
            expectThat(answered && isnan(size), fmt("%s: NaN is stored as given, not as %.17g", rows[i].getter, size));

            // One process-wide setting: a size stored on another thread is read here.
            BOOL stored = storeOnOtherThread(&rows[i], 23.0 + i);
            expectThat(stored, fmt("%s: a worker could not store within 5 s", rows[i].setter));
            answered = readSize(&rows[i], &size, &name);
            expectThat(answered && size == 23.0 + i, fmt("%s: a size stored on another thread is visible here: %g, not %.17g", rows[i].getter, 23.0 + i, size));
            rows[i].stored = 23.0 + i;
        }
        // The last round left every size at its own value: no setter reached another size.
        for (int i = 0; i < ROWS; i++) {
            CGFloat size = -1;
            NSString *name = nil;
            BOOL answered = readSize(&rows[i], &size, &name);
            expectThat(answered && size == rows[i].stored, fmt("%s is still %g after the other setters ran, not %.17g", rows[i].getter, rows[i].stored, size));
        }

        // The UIKit setters leave AppKit's own label size and existing fonts alone.
        expectThat([NSFont labelFontSize] == appKitLabel, @"the NSFont label size is not changed by the UIKit setters");
        id font = [uifont systemFontOfSize: 17];
        expectThat([(id) font pointSize] == 17, @"fonts made after the setters keep the requested size");

        // Fail loud: a private selector nobody has named is not answered.
        SEL unknown = sel_registerName("_setNoSuchFontSize:");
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
