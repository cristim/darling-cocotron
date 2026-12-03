/*
Guest test: NSFont/NSFontManager traits, menu validation, mixed-selection Bold toggle, and caret changeFont: updates.
Deletion probe: revert traitsOfFont:/_canConvertFont:/isMultiple/toNotHaveTrait: handling and the checks fail.
*/
#import <AppKit/AppKit.h>
#include <stdio.h>

static int failures;
static void expect(BOOL pass, const char *name) {
    fprintf(stderr, "%s %s\n", pass ? "PASS" : "FAIL", name);
    if (!pass) failures++;
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSFontManager *fm = [NSFontManager sharedFontManager];
        NSFont *plain = [NSFont systemFontOfSize:13];
        NSFont *bold = [fm convertFont:plain toHaveTrait:NSBoldFontMask];
        NSFont *italic = [fm convertFont:plain toHaveTrait:NSItalicFontMask];
        NSFont *boldItalic = [fm convertFont:bold toHaveTrait:NSItalicFontMask];

        expect([fm traitsOfFont:nil] == 0, "traitsOfFont:nil returns 0");
        expect(([fm traitsOfFont:plain] & NSBoldFontMask) == 0, "plain system font is not bold");
        expect(([fm traitsOfFont:bold] & NSBoldFontMask) != 0, "bold system font reports NSBoldFontMask");
        expect(([fm traitsOfFont:italic] & NSItalicFontMask) != 0, "italic system font reports NSItalicFontMask");
        expect(([[bold fontDescriptor] symbolicTraits] & NSFontBoldTrait) != 0,
               "bold system font descriptor reports NSFontBoldTrait");
        expect(([[italic fontDescriptor] symbolicTraits] & NSFontItalicTrait) != 0,
               "italic system font descriptor reports NSFontItalicTrait");

        // Removing bold from bold+italic system font must keep italic and stay on the system pattern family.
        NSFont *unboldItalic = [fm convertFont:boldItalic toNotHaveTrait:NSBoldFontMask];
        expect(([fm traitsOfFont:unboldItalic] & NSBoldFontMask) == 0 &&
               ([fm traitsOfFont:unboldItalic] & NSItalicFontMask) != 0,
               "convertFont:toNotHaveTrait:Bold keeps italic on system font");

        NSMenu *mainMenu = [[[NSMenu alloc] initWithTitle:@"Main"] autorelease];
        NSMenuItem *formatItem = [[[NSMenuItem alloc] initWithTitle:@"Format" action:NULL keyEquivalent:@""] autorelease];
        NSMenu *fontMenu = [[[NSMenu alloc] initWithTitle:@"Font"] autorelease];
        NSMenuItem *boldItem = [[[NSMenuItem alloc] initWithTitle:@"Bold"
                                                           action:@selector(addFontTrait:)
                                                    keyEquivalent:@"b"] autorelease];
        [boldItem setTarget:fm];
        [boldItem setTag:NSBoldFontMask];
        NSMenuItem *italicItem = [[[NSMenuItem alloc] initWithTitle:@"Italic"
                                                             action:@selector(addFontTrait:)
                                                      keyEquivalent:@"i"] autorelease];
        [italicItem setTarget:fm];
        [italicItem setTag:NSItalicFontMask];
        [fontMenu addItem:boldItem];
        [fontMenu addItem:italicItem];
        [formatItem setSubmenu:fontMenu];
        [mainMenu addItem:formatItem];
        [NSApp setMainMenu:mainMenu];

        [fm setSelectedFont:plain isMultiple:NO];
        expect([fm validateMenuItem:boldItem], "validateMenuItem: enables Bold for system font");
        expect([boldItem tag] == NSBoldFontMask && [italicItem tag] == NSItalicFontMask,
               "plain selection keeps Bold and Italic tags");

        NSMenuItem *badItem = [[[NSMenuItem alloc] initWithTitle:@"Bad"
                                                          action:@selector(addFontTrait:)
                                                   keyEquivalent:@""] autorelease];
        [badItem setTarget:fm];
        [badItem setTag:NSExpandedFontMask];
        expect(![fm validateMenuItem:badItem], "validateMenuItem: rejects unsupported pattern trait");
        [badItem setTag:0];
        expect(![fm validateMenuItem:badItem], "validateMenuItem: rejects zero trait tag");
        [badItem setTag:NSBoldFontMask | NSUnboldFontMask];
        expect(![fm validateMenuItem:badItem], "validateMenuItem: rejects contradictory bold/unbold pair");
        [fm setSelectedFont:nil isMultiple:NO];
        expect(![fm validateMenuItem:boldItem], "validateMenuItem: rejects nil selectedFont");

        [fm setSelectedFont:bold isMultiple:NO];
        expect([boldItem tag] == NSUnboldFontMask, "uniform bold selection sets Unbold tag");
        [fm setSelectedFont:italic isMultiple:NO];
        expect([italicItem tag] == NSUnitalicFontMask, "uniform italic selection sets Unitalic tag");

        // Mixed selection starting with bold font keeps Bold, then unifying flips to Unbold so second toggle unbolds.
        NSTextView *view = [[[NSTextView alloc] initWithFrame:NSMakeRect(0, 0, 300, 100)] autorelease];
        [view setRichText:YES];
        [view setEditable:YES];
        [view setUsesFontPanel:YES];
        NSMutableAttributedString *mixed = [[[NSMutableAttributedString alloc]
                initWithString:@"bold plain" attributes:@{NSFontAttributeName : plain}] autorelease];
        [mixed addAttribute:NSFontAttributeName value:bold range:NSMakeRange(0, 4)];
        [[view textStorage] setAttributedString:mixed];
        [fm setTarget:view];
        [view setSelectedRange:NSMakeRange(0, [mixed length])];
        expect([boldItem tag] == NSBoldFontMask, "mixed bold+plain selection keeps Bold tag");

        [fm addFontTrait:boldItem];
        NSFont *afterFirst = [[view textStorage] attribute:NSFontAttributeName atIndex:5 effectiveRange:NULL];
        expect(([fm traitsOfFont:afterFirst] & NSBoldFontMask) != 0,
               "first Bold on mixed selection bolds plain run");
        expect([boldItem tag] == NSUnboldFontMask,
               "uniformly bold selection flips menu item to Unbold");

        [fm addFontTrait:boldItem];
        NSFont *afterSecond0 = [[view textStorage] attribute:NSFontAttributeName atIndex:0 effectiveRange:NULL];
        NSFont *afterSecond5 = [[view textStorage] attribute:NSFontAttributeName atIndex:5 effectiveRange:NULL];
        expect(([fm traitsOfFont:afterSecond0] & NSBoldFontMask) == 0 &&
               ([fm traitsOfFont:afterSecond5] & NSBoldFontMask) == 0,
               "second toggle unbolds unified selection");

        // Caret-only addFontTrait:Bold updates typingAttributes, selectedFont, and menu tag.
        [[view textStorage] setAttributedString:[[[NSAttributedString alloc]
                initWithString:@"hello" attributes:@{NSFontAttributeName : plain}] autorelease]];
        [view setSelectedRange:NSMakeRange(5, 0)];
        expect([boldItem tag] == NSBoldFontMask, "caret on plain text resets Bold tag");

        [fm addFontTrait:boldItem];
        NSFont *typingFont = [[view typingAttributes] objectForKey:NSFontAttributeName];
        expect(([fm traitsOfFont:typingFont] & NSBoldFontMask) != 0,
               "caret addFontTrait:Bold makes typingAttributes font bold");
        expect(([fm traitsOfFont:[fm selectedFont]] & NSBoldFontMask) != 0,
               "caret addFontTrait:Bold updates NSFontManager selectedFont");
        expect([boldItem tag] == NSUnboldFontMask,
               "caret addFontTrait:Bold flips menu tag to Unbold");

        // Bigger on caret steps both selectedFont and typingAttributes size once (+1, not +2).
        NSMenuItem *biggerItem = [[[NSMenuItem alloc] initWithTitle:@"Bigger"
                                                             action:@selector(modifyFont:)
                                                      keyEquivalent:@""] autorelease];
        [biggerItem setTag:NSSizeUpFontAction];
        CGFloat beforeSize = [[fm selectedFont] pointSize];
        [fm modifyFont:biggerItem];
        expect([[fm selectedFont] pointSize] == beforeSize + 1 &&
               [[[view typingAttributes] objectForKey:NSFontAttributeName] pointSize] == beforeSize + 1,
               "modifyFont:Bigger steps selectedFont and typingAttributes size once");

        // Bigger on selection also steps selectedFont once (not double-converted).
        [view setSelectedRange:NSMakeRange(0, 5)];
        beforeSize = [[fm selectedFont] pointSize];
        [fm modifyFont:biggerItem];
        expect([[fm selectedFont] pointSize] == beforeSize + 1,
               "modifyFont:Bigger on selection steps selectedFont size once");

        [fm setTarget:nil];
        [NSApp setMainMenu:nil];
        fprintf(stderr, "RESULT failures=%d\n", failures);
    }
    return failures ? 1 : 0;
}
