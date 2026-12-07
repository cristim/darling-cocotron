/* Copyright (c) 2006-2007 Christopher J. W. Lloyd <cjwl@objc.net>

Permission is hereby granted, free of charge, to any person obtaining a copy of
this software and associated documentation files (the "Software"), to deal in
the Software without restriction, including without limitation the rights to
use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of
the Software, and to permit persons to whom the Software is furnished to do so,
subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS
FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR
COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER
IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN
CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import <AppKit/NSAlert.h>
#import <AppKit/NSApplication.h>
#import <AppKit/NSEvent.h>
#import <AppKit/NSGraphics.h>
#import <AppKit/NSKeyboardBinding.h>
#import <AppKit/NSKeyboardBindingManager.h>
#import <AppKit/NSRaise.h>
#import <AppKit/NSResponder.h>
#import <Foundation/NSKeyedArchiver.h>
#import <objc/message.h>
#import <objc/runtime.h>

@interface NSResponder (NSTextInputClientInsertion)
- (void) insertText: (id) string replacementRange: (NSRange) range;
@end

@implementation NSResponder

- (void) encodeWithCoder: (NSCoder *) coder {
    if (coder.allowsKeyedCoding) {
        [coder encodeObject: _nextResponder forKey: @"NSNextResponder"];
    } else {
        [NSException raise: NSInvalidArchiveOperationException
                    format: @"TODO: support unkeyed encoding in NSResponder"];
    }
}

- initWithCoder: (NSCoder *) coder {
    if ([coder allowsKeyedCoding]) {
        NSKeyedUnarchiver *keyed = (NSKeyedUnarchiver *) coder;

        _nextResponder = [keyed decodeObjectForKey: @"NSNextResponder"];
    } else {
        _nextResponder = [coder decodeObject];
    }
    return self;
}

- (void) dealloc {
    if (NS_EXTRA_ALLOCATED(NSResponder, self)) {
        [NS_EXTRA(NSResponder, self)->_touchBar release];
        [NS_EXTRA(NSResponder, self)->_userActivity release];
    }
    [super dealloc];
}

- (NSResponder *) nextResponder {
    return _nextResponder;
}

- (NSTouchBar *) touchBar {
    if (NS_EXTRA(NSResponder, self)->_touchBar == nil)
        NS_EXTRA(NSResponder, self)->_touchBar = [[self makeTouchBar] retain];
    return NS_EXTRA(NSResponder, self)->_touchBar;
}

- (void) setTouchBar: (NSTouchBar *) touchBar {
    [touchBar retain];
    [NS_EXTRA(NSResponder, self)->_touchBar release];
    NS_EXTRA(NSResponder, self)->_touchBar = touchBar;
}

- (NSTouchBar *) makeTouchBar {
    return nil;
}

- (NSMenu *) menu {
    NSInvalidAbstractInvocation();
    return nil;
}

- (NSUndoManager *) undoManager {
    return [_nextResponder performSelector: _cmd];
}

- (void) setNextResponder: (NSResponder *) responder {
    _nextResponder = responder;
}

- (void) setMenu: (NSMenu *) menu {
    NSInvalidAbstractInvocation();
}

- validRequestorForSendType: (NSString *) sendType
                 returnType: (NSString *) returnType
{
    return [_nextResponder validRequestorForSendType: sendType
                                          returnType: returnType];
}

- (void) doCommandBySelector: (SEL) selector {

    if ([self respondsToSelector: selector]) {
        [self performSelector: selector withObject: nil];
    } else
        [_nextResponder doCommandBySelector: selector];
}

- (void) interpretKeyEvents: (NSArray *) events {
    int i, icount = [events count];

    for (i = 0; i < icount; i++) {
        NSEvent *event = [events objectAtIndex: i];
        NSString *string = [event charactersIgnoringModifiers];
        NSKeyboardBinding *keyBinding =
                [[NSKeyboardBindingManager defaultKeyBindingManager]
                        keyBindingWithString: string
                               modifierFlags: [event modifierFlags]];
        NSArray *selectorNames = [keyBinding selectorNames];

        if (selectorNames != nil) {
            int j = 0, jcount = [selectorNames count];

            for (j = 0; j < jcount; ++j) {
                //  NSLog(@"doing %@ for %@", [selectorNames objectAtIndex:j],
                //  keyBinding);
                [self doCommandBySelector: NSSelectorFromString([selectorNames
                                                   objectAtIndex: j])];
            }
        } else if ([self respondsToSelector: @selector(insertText:)] ||
                   [self respondsToSelector: @selector(insertText:replacementRange:)]) {
            string = [event characters];

            if ([string length] >
                0) { // FIX THIS IN APPKIT shouldnt get 0 length

                unsigned j, length = [string length];
                unichar buffer[length];

                [string getCharacters: buffer];
                for (j = 0; j < length; j++) {
                    unichar check = buffer[j];

                    // Filter non char codes - Apple functions keys and ctrl
                    // chars
                    if (check >= NSUpArrowFunctionKey &&
                        check <= NSModeSwitchFunctionKey)
                        check = ' ';
                    else if (check < ' ')
                        check = ' ';

                    buffer[j] = check;
                }
                string = [NSString stringWithCharacters: buffer length: length];
                if ([self respondsToSelector: @selector(insertText:)])
                    [self insertText: string];
                else
                    [self insertText: string replacementRange: NSMakeRange(NSNotFound, 0)];
            }
        }
    }
}

- (BOOL) performKeyEquivalent: (NSEvent *) event {
    return NO;
}

extern BOOL DarlingUITraceKeyActive(void);
extern void DarlingUITrace(NSString *format, ...);

- (BOOL) tryToPerform: (SEL) action with: object {
    if ([self respondsToSelector: action]) {
        if (DarlingUITraceKeyActive()) DarlingUITrace(@"tryToPerform: %s performed by %@", sel_getName(action), NSStringFromClass([self class]));
        [self performSelector: action withObject: object];
        return YES;
    }

    return [_nextResponder tryToPerform: action with: object];
}

// Public since macOS 10.7. The base implementation returns nil and does not
// forward to the next responder (observed on macOS); a subclass names an object
// outside the responder chain (a window controller, a document) that handles
// the action by overriding this, for itself only.
- (id) supplementalTargetForAction: (SEL) action sender: (id) sender {
    return nil;
}

- (void) noResponderFor: (SEL) action {
    if (sel_isEqual(action, @selector(keyDown:)))
        NSBeep();
}

- (BOOL) acceptsFirstResponder {
    return NO;
}

- (BOOL) becomeFirstResponder {
    return YES;
}

- (BOOL) resignFirstResponder {
    return YES;
}

- (NSError *) willPresentError: (NSError *) error {
    // do nothing
    return error;
}

- (BOOL) presentError: (NSError *) error {
    BOOL result;
    if (self == NSApp) {
        result = NO;

        NSError *newError; // error after being modified by delegate
        id delegate = [NSApp delegate];
        if ([delegate respondsToSelector: @selector(application:
                                                  willPresentError:)])
            newError = [delegate application: NSApp willPresentError: error];
        else
            newError = error;

        NSError *strippedError; // newError stripped of its recovery options if
                                // necessary
        BOOL needToRemoveOptions = NO;
        BOOL validRecoveryAttempter = NO;
        id recoveryAttempter = [newError recoveryAttempter];
        NSArray *recoveryOptions = [newError localizedRecoveryOptions];
        if ([recoveryOptions count]) {
            if (!recoveryAttempter) {
                NSLog(@"There are recovery options but no recovery attempter "
                      @"to interpret the user's choice of one of them. "
                      @"Ignoring the recovery options and suggestion.");
                needToRemoveOptions = YES;
            } else if (![recoveryAttempter respondsToSelector: @selector
                                           (attemptRecoveryFromError:
                                                         optionIndex:)]) {
                NSLog(@"The recovery attempter %@ doesn't respond to "
                      @"-attemptRecoveryFromError:optionIndex:. Ignoring the "
                      @"recovery attempter, options, and suggestion.",
                      recoveryAttempter);
                needToRemoveOptions = YES;
            } else
                validRecoveryAttempter = YES;
        }
        if (needToRemoveOptions) {
            NSMutableDictionary *newUserInfo = [NSMutableDictionary
                    dictionaryWithDictionary: [newError userInfo]];
            [newUserInfo
                    removeObjectForKey: NSLocalizedRecoveryOptionsErrorKey];
            strippedError = [NSError errorWithDomain: [newError domain]
                                                code: [newError code]
                                            userInfo: newUserInfo];
        } else
            strippedError = newError;
        NSInteger alertButton =
                [[NSAlert alertWithError: strippedError] runModal];
        if (validRecoveryAttempter)
            result = [recoveryAttempter attemptRecoveryFromError: strippedError
                                                     optionIndex: alertButton];
    } else {
        // Forward message to nextResponder or to NSApp if there is no
        // nextResponder
        result = [_nextResponder ? _nextResponder : NSApp
                presentError: [self willPresentError: error]];
    }
    return result;
}

- (void) presentError: (NSError *) error
            modalForWindow: (NSWindow *) window
                  delegate: delegate
        didPresentSelector: (SEL) selector
               contextInfo: (void *) info
{
    // No document-modal sheets: the error is presented application-modally,
    // then the delegate gets -didPresentErrorWithRecovery:contextInfo:.
    BOOL recovered = [self presentError: error];
    if (delegate != nil && selector != NULL)
        ((void (*)(id, SEL, BOOL, void *)) objc_msgSend)(delegate, selector, recovered, info);
}

- (void) flagsChanged: (NSEvent *) event {
    [_nextResponder performSelector: _cmd withObject: event];
}

- (void) keyUp: (NSEvent *) event {
    [_nextResponder performSelector: _cmd withObject: event];
}

- (void) keyDown: (NSEvent *) event {
    [_nextResponder performSelector: _cmd withObject: event];
}

- (void) cursorUpdate: (NSEvent *) event {
    [_nextResponder performSelector: _cmd withObject: event];
}

- (void) scrollWheel: (NSEvent *) event {
    [_nextResponder performSelector: _cmd withObject: event];
}

- (void) magnifyWithEvent: (NSEvent *) event {
    [_nextResponder performSelector: _cmd withObject: event];
}

- (void) rotateWithEvent: (NSEvent *) event {
    [_nextResponder performSelector: _cmd withObject: event];
}

- (void) swipeWithEvent: (NSEvent *) event {
    [_nextResponder performSelector: _cmd withObject: event];
}

- (void) beginGestureWithEvent: (NSEvent *) event {
    [_nextResponder performSelector: _cmd withObject: event];
}

- (void) endGestureWithEvent: (NSEvent *) event {
    [_nextResponder performSelector: _cmd withObject: event];
}

- (void) pressureChangeWithEvent: (NSEvent *) event {
    [_nextResponder performSelector: _cmd withObject: event];
}

- (void) tabletPoint: (NSEvent *) event {
    [_nextResponder performSelector: _cmd withObject: event];
}

- (void) tabletProximity: (NSEvent *) event {
    [_nextResponder performSelector: _cmd withObject: event];
}

- (void) touchesBeganWithEvent: (NSEvent *) event {
    [_nextResponder performSelector: _cmd withObject: event];
}

- (void) touchesMovedWithEvent: (NSEvent *) event {
    [_nextResponder performSelector: _cmd withObject: event];
}

- (void) touchesEndedWithEvent: (NSEvent *) event {
    [_nextResponder performSelector: _cmd withObject: event];
}

- (void) touchesCancelledWithEvent: (NSEvent *) event {
    [_nextResponder performSelector: _cmd withObject: event];
}

- (void) mouseUp: (NSEvent *) event {
    [_nextResponder performSelector: _cmd withObject: event];
}

- (void) mouseDown: (NSEvent *) event {
    [_nextResponder performSelector: _cmd withObject: event];
}

- (void) mouseMoved: (NSEvent *) event {
    [_nextResponder performSelector: _cmd withObject: event];
}

- (void) mouseEntered: (NSEvent *) event {
    [_nextResponder performSelector: _cmd withObject: event];
}

- (void) mouseExited: (NSEvent *) event {
    [_nextResponder performSelector: _cmd withObject: event];
}

- (void) mouseDragged: (NSEvent *) event {
    [_nextResponder performSelector: _cmd withObject: event];
}

- (void) rightMouseUp: (NSEvent *) event {
    [_nextResponder performSelector: _cmd withObject: event];
}

- (void) rightMouseDown: (NSEvent *) event {
    [_nextResponder performSelector: _cmd withObject: event];
}

- (void) rightMouseDragged: (NSEvent *) event {
    [_nextResponder performSelector: _cmd withObject: event];
}

- (void) otherMouseUp: (NSEvent *) event {
    [_nextResponder performSelector: _cmd withObject: event];
}

- (void) otherMouseDown: (NSEvent *) event {
    [_nextResponder performSelector: _cmd withObject: event];
}

- (void) otherMouseDragged: (NSEvent *) event {
    [_nextResponder performSelector: _cmd withObject: event];
}

- (void) noop: sender {
}

+ (NSArray *) restorableStateKeyPaths {
    return [NSArray array];
}

- (void) encodeRestorableStateWithCoder: (NSCoder *) coder {
}

- (void) encodeRestorableStateWithCoder: (NSCoder *) coder backgroundQueue: (NSOperationQueue *) queue {
    [self encodeRestorableStateWithCoder: coder];
}

- (void) restoreStateWithCoder: (NSCoder *) coder {
}

// Marks the receiver's state as changed. State is only written when something
// calls -encodeRestorableStateWithCoder:, so there is nothing to schedule.
- (void) invalidateRestorableState {
}

- (NSUserActivity *) userActivity {
    return NS_EXTRA(NSResponder, self)->_userActivity;
}

- (void) setUserActivity: (NSUserActivity *) userActivity {
    [userActivity retain];
    [NS_EXTRA(NSResponder, self)->_userActivity release];
    NS_EXTRA(NSResponder, self)->_userActivity = userActivity;
}

- (void) updateUserActivityState: (NSUserActivity *) userActivity {
}

- (void) restoreUserActivityState: (NSUserActivity *) userActivity {
}


// DIAGNOSTIC AID, off by default, local use only. With DARLING_COLLECT_PRIVATE_SELECTORS=<file> in the environment,
// a message to a responder (or, see NSAppearance.m, an appearance) that nothing implements is answered with the
// NSInteger 0 instead of raising unrecognized selector, and "class<TAB>selector<TAB>private|public<TAB>count" lines
// are written to the file (rewritten on each new selector and at exit; private = the selector starts with an
// underscore). This lists the selectors an application needs in one run instead of one per run. Without the
// variable nothing changes: the overrides defer to the superclass. Test: tests/appkit-collect-private-selectors.m
static NSMutableDictionary *collectedSelectors;
static const char *collectorPath;

static void writeCollectedSelectors(void) {
    @synchronized([NSResponder class]) {
        NSMutableString *text = [NSMutableString string];
        for (NSString *key in [[collectedSelectors allKeys] sortedArrayUsingSelector: @selector(compare:)])
            [text appendFormat: @"%@\t%@\n", key, [collectedSelectors objectForKey: key]];
        NSError *error = nil;
        if (![text writeToFile: [NSString stringWithUTF8String: collectorPath] atomically: NO encoding: NSUTF8StringEncoding error: &error])
            NSLog(@"NSResponder: cannot write the selector list: %@", error);
    }
}

BOOL _DarlingCollectingSelectors(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        collectorPath = getenv("DARLING_COLLECT_PRIVATE_SELECTORS");
        if (collectorPath != NULL && collectorPath[0] != 0) {
            collectedSelectors = [[NSMutableDictionary alloc] init];
            atexit(writeCollectedSelectors);
        } else {
            collectorPath = NULL;
        }
    });
    return collectorPath != NULL;
}

// "private" or "public", plus NEEDS-TYPED for a name that suggests a struct or floating point return (read from other
// registers than the NSInteger 0 the collector answers), so such selectors are seen and typed by hand.
static NSString *collectorKind(SEL selector) {
    const char *name = sel_getName(selector);
    NSString *string = [NSString stringWithUTF8String: name];
    BOOL typed = [string hasPrefix: @"measure"];
    for (NSString *suffix in @[@"Size", @"Rect", @"Insets", @"Offsets", @"Strength", @"Scale", @"Alpha", @"Height", @"Width"])
        if ([string hasSuffix: suffix] || [string rangeOfString: [suffix stringByAppendingString: @":"]].location != NSNotFound)
            typed = YES;
    return [NSString stringWithFormat: @"%s%s", name[0] == '_' ? "private" : "public", typed ? " NEEDS-TYPED" : ""];
}

// A line is "class<TAB>selector<TAB>kind<TAB>superclass chain<TAB>contentView=Y/N,setContentView:=Y/N"; a class method
// (the receiver is a class) has a "+" in front of its class name.
void _DarlingCollectSelector(id object, SEL selector) {
    Class receiver = object_getClass(object);
    const char *prefix = class_isMetaClass(receiver) ? "+" : "";
    NSMutableString *chain = [NSMutableString string];
    for (Class c = receiver; c != Nil; c = class_getSuperclass(c))
        [chain appendFormat: @"%s%s", [chain length] ? ">" : "", class_getName(c)];
    NSString *key = [NSString stringWithFormat: @"%s%s\t%s\t%s\t%@\tcontentView=%c,setContentView:=%c",
            prefix, class_getName(receiver), sel_getName(selector), [collectorKind(selector) UTF8String], chain,
            [object respondsToSelector: sel_registerName("contentView")] ? 'Y' : 'N',
            [object respondsToSelector: sel_registerName("setContentView:")] ? 'Y' : 'N'];
    BOOL isNew;
    @synchronized([NSResponder class]) {
        NSNumber *count = [collectedSelectors objectForKey: key];
        isNew = count == nil;
        [collectedSelectors setObject: [NSNumber numberWithInteger: [count integerValue] + 1] forKey: key];
    }
    if (isNew)
        writeCollectedSelectors();
}

// The same overrides for NSParagraphStyle (UIFoundation, which cannot link to AppKit) and NSImage, added at load and
// only in collection mode; subclasses inherit them.
static IMP objectSignatureIMP, objectForwardIMP;

static NSMethodSignature *collectingSignature(id self, SEL _cmd, SEL selector) {
    NSMethodSignature *signature = ((NSMethodSignature *(*)(id, SEL, SEL)) objectSignatureIMP)(self, _cmd, selector);
    return signature != nil ? signature : [NSMethodSignature signatureWithObjCTypes: "q16@0:8"];
}

static void collectingForward(id self, SEL _cmd, NSInvocation *invocation) {
    if (collectedSelectors == nil)
        return ((void (*)(id, SEL, NSInvocation *)) objectForwardIMP)(self, _cmd, invocation);
    _DarlingCollectSelector(self, [invocation selector]);
    NSInteger zero = 0;
    [invocation setReturnValue: &zero];
}

__attribute__((constructor)) static void installParagraphStyleCollector(void) {
    if (!_DarlingCollectingSelectors())
        return;
    objectSignatureIMP = class_getMethodImplementation([NSObject class], @selector(methodSignatureForSelector:));
    objectForwardIMP = class_getMethodImplementation([NSObject class], @selector(forwardInvocation:));
    const char *names[] = {"NSParagraphStyle", "NSImage", "NSStringDrawingContext", "CALayer", "NSAppearance"};
    for (size_t i = 0; i < sizeof names / sizeof names[0]; i++) {
        Class collected = objc_getClass(names[i]);
        if (collected == Nil)
            continue;
        class_addMethod(collected, @selector(methodSignatureForSelector:), (IMP) collectingSignature, "@24@0:8:16");
        class_addMethod(collected, @selector(forwardInvocation:), (IMP) collectingForward, "v24@0:8@16");
        // class methods too (+imageWith..., a class method that is missing)
        class_addMethod(object_getClass(collected), @selector(methodSignatureForSelector:), (IMP) collectingSignature, "@24@0:8:16");
        class_addMethod(object_getClass(collected), @selector(forwardInvocation:), (IMP) collectingForward, "v24@0:8@16");
    }
}

- (NSMethodSignature *) methodSignatureForSelector: (SEL) selector {
    NSMethodSignature *signature = [super methodSignatureForSelector: selector];
    if (signature == nil && _DarlingCollectingSelectors())
        return [NSMethodSignature signatureWithObjCTypes: "q16@0:8"];
    return signature;
}

- (void) forwardInvocation: (NSInvocation *) invocation {
    if (!_DarlingCollectingSelectors()) {
        [super forwardInvocation: invocation];
        return;
    }
    _DarlingCollectSelector(self, [invocation selector]);
    NSInteger zero = 0;
    [invocation setReturnValue: &zero];
}

@end
