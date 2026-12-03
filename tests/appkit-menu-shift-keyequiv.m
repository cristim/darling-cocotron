/*
Guest test: Shift modifier on non-letter NSMenuItem key equivalents (description and performKeyEquivalent:).
Deletion probe: drop NSShiftKeyMask from _keyEquivalentDescription or unshifted matching from NSMenu and both checks fail.
*/
#import <AppKit/AppKit.h>
#include <stdio.h>

static int failures;
static void expect(BOOL pass, const char *name) {
    fprintf(stderr, "%s %s\n", pass ? "PASS" : "FAIL", name);
    if (!pass) failures++;
}

@interface NSMenuItem (TestingDescription)
- (NSString *)_keyEquivalentDescription;
@end

@interface NSEvent (TestingUnshifted)
- (void)_setUnshiftedCharacters:(NSString *)characters;
@end

@interface ActionSpy : NSObject {
@public
    int hits;
}
- (void)fire:(id)sender;
@end

@implementation ActionSpy
- (void)fire:(id)sender { hits++; }
@end

static NSEvent *makeKeyEvent(NSEventModifierFlags flags, NSString *charsIg) {
    return [NSEvent keyEventWithType:NSKeyDown
                            location:NSZeroPoint
                       modifierFlags:flags
                           timestamp:0
                        windowNumber:0
                             context:nil
                          characters:charsIg
         charactersIgnoringModifiers:charsIg
                           isARepeat:NO
                             keyCode:26];
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        ActionSpy *spy = [[[ActionSpy alloc] init] autorelease];

        NSMenu *menu = [[[NSMenu alloc] initWithTitle:@"Format"] autorelease];
        NSMenuItem *item = [[[NSMenuItem alloc] initWithTitle:@"Bulleted List"
                                                       action:@selector(fire:)
                                                keyEquivalent:@"7"] autorelease];
        [item setTarget:spy];
        [item setKeyEquivalentModifierMask:NSCommandKeyMask | NSShiftKeyMask];
        [menu addItem:item];

        NSString *desc = [item _keyEquivalentDescription];
        expect([desc hasPrefix:@"Shift+"] &&
               [desc rangeOfString:@"Shift+Shift+"].location == NSNotFound &&
               [desc hasSuffix:@"7"],
               "description includes single Shift+ for non-letter key equivalent 7");

        NSMenuItem *upperItem = [[[NSMenuItem alloc] initWithTitle:@"Upper"
                                                            action:@selector(fire:)
                                                     keyEquivalent:@"A"] autorelease];
        [upperItem setKeyEquivalentModifierMask:NSCommandKeyMask | NSShiftKeyMask];
        NSString *upperDesc = [upperItem _keyEquivalentDescription];
        expect([upperDesc hasPrefix:@"Shift+"] &&
               [upperDesc rangeOfString:@"Shift+Shift+"].location == NSNotFound &&
               [upperDesc hasSuffix:@"A"],
               "uppercase key equivalent with NSShiftKeyMask does not duplicate Shift+");

        NSMenuItem *emptyItem = [[[NSMenuItem alloc] initWithTitle:@"Empty"
                                                            action:@selector(fire:)
                                                     keyEquivalent:@""] autorelease];
        [emptyItem setKeyEquivalentModifierMask:NSCommandKeyMask | NSShiftKeyMask];
        expect([[emptyItem _keyEquivalentDescription] isEqualToString:@""],
               "empty key equivalent with Shift mask has empty description");

        expect(![menu performKeyEquivalent:makeKeyEvent(NSControlKeyMask, @"7")] && spy->hits == 0,
               "Ctrl+7 without Shift does not fire Shift+Cmd+7 item");

        expect([menu performKeyEquivalent:makeKeyEvent(NSControlKeyMask | NSShiftKeyMask, @"&")] && spy->hits == 1,
               "Shift+Ctrl+7 with shifted charactersIgnoringModifiers '&' fires item '7'");

        NSEvent *germanShift7 = makeKeyEvent(NSControlKeyMask | NSShiftKeyMask, @"/");
        [germanShift7 _setUnshiftedCharacters:@"7"];
        expect([menu performKeyEquivalent:germanShift7] && spy->hits == 2,
               "non-US Shift+Ctrl+7 matches via backend unshifted character");

        NSEvent *germanShift6 = makeKeyEvent(NSControlKeyMask | NSShiftKeyMask, @"&");
        [germanShift6 _setUnshiftedCharacters:@"6"];
        expect(![menu performKeyEquivalent:germanShift6] && spy->hits == 2,
               "non-US Shift+Ctrl+6 ('&' with unshifted '6') does not falsely fire Shift+Cmd+7");

        NSEvent *unmapped = makeKeyEvent(NSControlKeyMask | NSShiftKeyMask, @"&");
        [unmapped _setUnshiftedCharacters:@""];
        expect(![menu performKeyEquivalent:unmapped] && spy->hits == 2,
               "empty backend unshifted characters does not fall back to US table");

        // Shifted punctuation equivalent declared with only NSCommandKeyMask (e.g. Cmd+?).
        ActionSpy *helpSpy = [[[ActionSpy alloc] init] autorelease];
        NSMenu *helpMenu = [[[NSMenu alloc] initWithTitle:@"Help"] autorelease];
        NSMenuItem *helpItem = [[[NSMenuItem alloc] initWithTitle:@"Help"
                                                           action:@selector(fire:)
                                                    keyEquivalent:@"?"] autorelease];
        [helpItem setTarget:helpSpy];
        [helpItem setKeyEquivalentModifierMask:NSCommandKeyMask];
        [helpMenu addItem:helpItem];
        expect([helpMenu performKeyEquivalent:makeKeyEvent(NSControlKeyMask | NSShiftKeyMask, @"?")] &&
               helpSpy->hits == 1,
               "shifted symbol equivalent '?' without NSShiftKeyMask matches Shift+Ctrl+/");

        // Plain Cmd+a must still reject Shift+Ctrl+A.
        ActionSpy *letterSpy = [[[ActionSpy alloc] init] autorelease];
        NSMenu *editMenu = [[[NSMenu alloc] initWithTitle:@"Edit"] autorelease];
        NSMenuItem *selectAll = [[[NSMenuItem alloc] initWithTitle:@"Select All"
                                                            action:@selector(fire:)
                                                     keyEquivalent:@"a"] autorelease];
        [selectAll setTarget:letterSpy];
        [selectAll setKeyEquivalentModifierMask:NSCommandKeyMask];
        [editMenu addItem:selectAll];
        expect(![editMenu performKeyEquivalent:makeKeyEvent(NSControlKeyMask | NSShiftKeyMask, @"A")] &&
               letterSpy->hits == 0,
               "lowercase Cmd+a rejects Shift+Ctrl+A");

        fprintf(stderr, "RESULT failures=%d\n", failures);
    }
    return failures ? 1 : 0;
}
