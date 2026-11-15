// -[NSFont fontDescriptor] keeps every attribute it has a value for. It built its dictionary with
// dictionaryWithObjectsAndKeys:, which stops at the first nil value: a font with no registered typeface (the system font, a
// monospaced system font) has no trait name, so the face, fixed advance and visible name were dropped, silently.
//
// GUESS (not in the public documentation; mac-probe/guess_notes_fontdesc_attrs.m asks a real Mac):
//  - that the descriptor of every font carries NSFontFaceAttribute, NSFontVisibleNameAttribute and NSFontFixedAdvanceAttribute;
//  - the style name used when the font has no typeface ("Regular", "Bold", "Italic", "Bold Italic", from the symbolic traits).
// The public documentation of NSFontDescriptor.AttributeName says only that face is "an optional string object that
// specifies the font face", visibleName "the font's visible name" and fixedAdvance "a floating-point value that overrides
// the glyph advancement specified by the font".
#import <AppKit/AppKit.h>
#include <stdlib.h>

static void expect(BOOL c, NSString *m)
{
    if (!c)
    {
        NSLog(@"FAIL: %@", m);
        exit(1);
    }
}

static void checkFont(NSString *label, NSFont *font)
{
    expect(font != nil, [NSString stringWithFormat:@"%@: font", label]);
    NSFontDescriptor *d = [font fontDescriptor];
    expect(d != nil, [NSString stringWithFormat:@"%@: descriptor", label]);
    NSString *face = [d objectForKey:NSFontFaceAttribute];
    NSString *visible = [d objectForKey:NSFontVisibleNameAttribute];
    NSNumber *advance = [d objectForKey:NSFontFixedAdvanceAttribute];
    expect([[d objectForKey:NSFontNameAttribute] isEqual:[font fontName]],
           [NSString stringWithFormat:@"%@: name attribute", label]);
    expect([[d objectForKey:NSFontFamilyAttribute] length] > 0, [NSString stringWithFormat:@"%@: family attribute", label]);
    expect([face isKindOfClass:[NSString class]] && [face length] > 0,
           [NSString stringWithFormat:@"%@: face attribute present", label]);
    expect([visible isKindOfClass:[NSString class]] && [visible length] > 0,
           [NSString stringWithFormat:@"%@: visible name attribute present", label]);
    expect([advance isKindOfClass:[NSNumber class]] && [advance doubleValue] > 0,
           [NSString stringWithFormat:@"%@: fixed advance attribute present", label]);
    expect([d objectForKey:NSFontSizeAttribute] != nil && [d pointSize] == [font pointSize],
           [NSString stringWithFormat:@"%@: size attribute", label]);
    expect([[d objectForKey:NSFontTraitsAttribute] isKindOfClass:[NSDictionary class]],
           [NSString stringWithFormat:@"%@: traits attribute", label]);
    NSLog(@"%@: face=%@ visible=%@", label, face, visible);
}

int main(void)
{
    @autoreleasepool
    {
        [NSApplication sharedApplication];
        NSFont *system = [NSFont systemFontOfSize:13];
        checkFont(@"system", system);
        checkFont(@"bold system", [NSFont boldSystemFontOfSize:13]);
        checkFont(@"monospaced system", [NSFont monospacedSystemFontOfSize:13 weight:NSFontWeightRegular]);
        checkFont(@"user fixed pitch", [NSFont userFixedPitchFontOfSize:13]);
        // The style of the system font follows its traits: regular here.
        expect([[[system fontDescriptor] objectForKey:NSFontFaceAttribute] isEqualToString:@"Regular"],
               @"the regular system font is in the Regular face");
        NSLog(@"appkit-font-descriptor-attributes: ok");
    }
    return 0;
}
