/*
Guest test: NSKeyboardBindingManager + StandardKeyBindings.keybindings:
- 0x007F (NSDeleteCharacter) maps to deleteBackward: (not literal insertion)
- alt+0x007F maps to deleteWordBackward:
- alt+shift+0x007F maps to deleteToBeginningOfLine:
- NSFunctionKeyMask on arrow keys (0xF702) still matches moveLeft:
*/
#import <AppKit/AppKit.h>
#include <stdio.h>

static int failures;
static void expect(BOOL pass, const char *name) {
    fprintf(stderr, "%s %s\n", pass ? "PASS" : "FAIL", name);
    if (!pass) failures++;
}

static NSEvent *keyDownEvent(unichar ch, NSEventModifierFlags flags) {
    NSString *s = [NSString stringWithCharacters:&ch length:1];
    return [NSEvent keyEventWithType:NSKeyDown
                            location:NSZeroPoint
                       modifierFlags:flags
                           timestamp:0.0
                        windowNumber:0
                             context:nil
                          characters:s
         charactersIgnoringModifiers:s
                           isARepeat:NO
                             keyCode:0];
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSTextView *tv = [[[NSTextView alloc] initWithFrame:NSMakeRect(0, 0, 300, 100)] autorelease];
        [tv setString:@"hello worldx"];
        [tv setSelectedRange:NSMakeRange(12, 0)];

        // 0x007F deletes 'x' backward instead of inserting U+007F.
        [tv keyDown:keyDownEvent(0x007F, 0)];
        expect([[tv string] isEqualToString:@"hello world"],
               "0x007F triggers deleteBackward: instead of inserting DEL");

        // NSFunctionKeyMask + Left arrow moves caret left instead of inserting U+F702.
        [tv keyDown:keyDownEvent(NSLeftArrowFunctionKey, NSFunctionKeyMask)];
        expect([tv selectedRange].location == 10 && [[tv string] isEqualToString:@"hello world"],
               "NSLeftArrowFunctionKey with NSFunctionKeyMask moves caret left");

        // alt+0x007F deletes word backward from end.
        [tv setSelectedRange:NSMakeRange(11, 0)];
        [tv keyDown:keyDownEvent(0x007F, NSAlternateKeyMask)];
        expect([[tv string] isEqualToString:@"hello "],
               "alt+0x007F triggers deleteWordBackward:");

        // alt+shift+0x007F deletes to beginning of line.
        [tv keyDown:keyDownEvent(0x007F, NSAlternateKeyMask | NSShiftKeyMask)];
        expect([[tv string] isEqualToString:@""],
               "alt+shift+0x007F triggers deleteToBeginningOfLine:");

        fprintf(stderr, "RESULT failures=%d\n", failures);
    }
    return failures ? 1 : 0;
}
