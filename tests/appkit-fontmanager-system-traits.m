// Copyright (C) 2026 Lubos Dolezel
//
// NSFontManager on a font no family lists (the system font, "San Francisco", has no NSFontTypeface):
//  - -convertFont:toNotHaveTrait: finds the family by typeface name and invents none, so the family
//    list is unchanged and the font comes back unchanged (it has no family to convert within);
//  - -traitsOfFont: and the descriptor's NSFontSymbolicTrait report the traits CoreText gives the
//    font rather than 0.
#import <AppKit/AppKit.h>
#include <CoreText/CTFont.h>
#include <stdio.h>

static int failures;
static void expect(BOOL pass, const char *name) {
    fprintf(stderr, "%s %s\n", pass ? "PASS" : "FAIL", name);
    if (!pass)
        failures++;
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSFontManager *fm = [NSFontManager sharedFontManager];
        NSFont *plain = [NSFont systemFontOfSize: 13];
        // NSFontFamily is private; look the typeface up through the runtime.
        if ([NSClassFromString(@"NSFontFamily") performSelector: @selector(fontTypefaceWithName:)
                                                       withObject: [plain fontName]] != nil) {
            fprintf(stderr, "SKIP the system font has a typeface here\n");
            return 0;
        }

        NSUInteger families = [[fm availableFontFamilies] count];
        NSFont *same = [fm convertFont: plain toNotHaveTrait: NSBoldFontMask];
        expect(same == plain, "toNotHaveTrait: returns an unlisted font unchanged");
        expect([[fm availableFontFamilies] count] == families, "toNotHaveTrait: adds no font family");

        NSFontTraitMask coreText = (NSFontTraitMask) CTFontGetSymbolicTraits((CTFontRef) plain);
        expect([fm traitsOfFont: plain] == coreText, "traitsOfFont: reports the CoreText traits");
        NSNumber *symbolic = [[[plain fontDescriptor] fontAttributes] objectForKey: NSFontTraitsAttribute];
        symbolic = [(NSDictionary *) symbolic objectForKey: NSFontSymbolicTrait];
        expect([symbolic unsignedIntValue] == coreText, "the descriptor reports the CoreText traits");

        fprintf(stderr, "RESULT failures=%d\n", failures);
    }
    return failures ? 1 : 0;
}
