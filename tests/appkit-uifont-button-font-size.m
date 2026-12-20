// +[UIFont _setButtonFontSize:], the second UIKit-private class method UIKitCore sends while an application starts
// (after +_setLabelFontSize:), and the public +[UIFont buttonFontSize] it feeds (documented only as "the standard
// font size, in points, for buttons": https://developer.apple.com/documentation/uikit/uifont/buttonfontsize).
// Nothing public gives the private setter's contract; the expectations are the GUESSES recorded in UIFont.h:
// it stores the size buttonFontSize answers (process-wide, last call wins, any value as given), independently of the
// label size, and buttonFontSize raises while no size was stored. The selectors are reached through
// respondsToSelector: and objc_msgSend so an AppKit without them prints FAIL lines instead of crashing. The process
// starts with no stored size, so the "before" checks run first.
#import <Foundation/Foundation.h>
#import <AppKit/AppKit.h>
#include <objc/message.h>
#include <stdio.h>

static int failed;

static id uifontClass(void) { return NSClassFromString(@"UIFont"); }

static void expectThat(BOOL ok, NSString *message) {
    if (!ok) { printf("FAIL: %s\n", [message UTF8String]); failed = 1; }
}

typedef void (*SetterFn)(id, SEL, CGFloat);
typedef CGFloat (*GetterFn)(id, SEL);

static void setSize(NSString *setter, CGFloat size) {
    ((SetterFn) objc_msgSend)(uifontClass(), NSSelectorFromString(setter), size);
}

// Returns whether the read answered; a raised exception is reported through *name.
static BOOL readSize(NSString *getter, CGFloat *size, NSString **name) {
    @try {
        *size = ((GetterFn) objc_msgSend)(uifontClass(), NSSelectorFromString(getter));
        return YES;
    } @catch (NSException *e) {
        *name = [e name];
        return NO;
    }
}

@interface ButtonSetter : NSObject
+ (void) run: (id) unused;
@end
@implementation ButtonSetter
+ (void) run: (id) unused {
    @autoreleasepool { setSize(@"_setButtonFontSize:", 23.0); }
}
@end

int main(void) {
    @autoreleasepool {
        id uifont = uifontClass();
        expectThat(uifont != nil, @"UIFont is exported");
        if (uifont == nil) { return 1; }
        BOOL hasSetter = [uifont respondsToSelector: NSSelectorFromString(@"_setButtonFontSize:")];
        BOOL hasGetter = [uifont respondsToSelector: NSSelectorFromString(@"buttonFontSize")];
        expectThat(hasSetter, @"+[UIFont _setButtonFontSize:] is recognized");
        expectThat(hasGetter, @"+[UIFont buttonFontSize] is recognized");
        if (!hasSetter || !hasGetter) { return 1; }
        // The label pair exists (it is checked by appkit-uifont-label-font-size); it is used here for independence.
        expectThat([uifont respondsToSelector: NSSelectorFromString(@"_setLabelFontSize:")], @"+[UIFont _setLabelFontSize:] is recognized");

        CGFloat size = -1;
        NSString *name = nil;
        BOOL answered = readSize(@"buttonFontSize", &size, &name);
        expectThat(!answered, @"buttonFontSize raises while no size was stored (GUESS: no default is documented)");
        expectThat(answered || [name isEqualToString: NSInternalInconsistencyException],
                   [NSString stringWithFormat: @"the raised exception is NSInternalInconsistencyException, not %@", name]);

        // A stored label size does not make the button size set.
        setSize(@"_setLabelFontSize:", 17.0);
        answered = readSize(@"buttonFontSize", &size, &name);
        expectThat(!answered, @"a stored label size does not answer buttonFontSize");

        // Not an exactly representable single: a float round trip would change the value.
        setSize(@"_setButtonFontSize:", 14.3);
        answered = readSize(@"buttonFontSize", &size, &name);
        expectThat(answered && size == 14.3, [NSString stringWithFormat: @"the stored size 14.3 is answered unchanged, not %.17g", size]);
        answered = readSize(@"labelFontSize", &size, &name);
        expectThat(answered && size == 17.0, [NSString stringWithFormat: @"the label size is still 17 after a button size was stored, not %.17g", size]);

        setSize(@"_setButtonFontSize:", 15.0);
        answered = readSize(@"buttonFontSize", &size, &name);
        expectThat(answered && size == 15.0, [NSString stringWithFormat: @"the last stored size wins: 15, not %.17g", size]);

        setSize(@"_setLabelFontSize:", 9.0);
        answered = readSize(@"buttonFontSize", &size, &name);
        expectThat(answered && size == 15.0, [NSString stringWithFormat: @"a later label size does not change the button size: 15, not %.17g", size]);

        // GUESS: no argument range is observed, so zero is stored like any other value.
        setSize(@"_setButtonFontSize:", 0.0);
        answered = readSize(@"buttonFontSize", &size, &name);
        expectThat(answered && size == 0.0, @"a stored zero is answered as zero and does not count as unset");

        // One process-wide setting: a size stored on another thread is read here.
        NSThread *thread = [[NSThread alloc] initWithTarget: [ButtonSetter class] selector: @selector(run:) object: nil];
        [thread start];
        while (![thread isFinished]) { [NSThread sleepForTimeInterval: 0.01]; }
        answered = readSize(@"buttonFontSize", &size, &name);
        expectThat(answered && size == 23.0, [NSString stringWithFormat: @"a size stored on another thread is visible here: 23, not %.17g", size]);
    }
    if (!failed) { printf("PASS\n"); }
    return failed;
}
