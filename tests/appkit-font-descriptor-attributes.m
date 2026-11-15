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
#import <CoreText/CoreText.h>
#include <stdlib.h>
#include <math.h>

static void expect(BOOL c, NSString *m)
{
    if (!c)
    {
        NSLog(@"FAIL: %@", m);
        exit(1);
    }
}

// fixed is whether the font is fixed pitch: only such a font has a fixed advance.
static void checkFont(NSString *label, NSFont *font, BOOL fixed)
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
    if (fixed) {
        // The advance of any glyph of a fixed-pitch font, derived from the glyphs and not from the attribute's own source.
        CGGlyph glyphs[2];
        UniChar chars[2] = {'i', 'M'};
        CGSize advances[2];
        expect(CTFontGetGlyphsForCharacters((CTFontRef)font, chars, glyphs, 2), [NSString stringWithFormat:@"%@: glyphs", label]);
        CTFontGetAdvancesForGlyphs((CTFontRef)font, kCTFontOrientationHorizontal, glyphs, advances, 2);
        expect(advances[0].width > 0 && fabs(advances[0].width - advances[1].width) < 0.01,
               [NSString stringWithFormat:@"%@: the font is fixed pitch", label]);
        expect([advance isKindOfClass:[NSNumber class]] && fabs([advance doubleValue] - advances[0].width) < 0.5,
               [NSString stringWithFormat:@"%@: fixed advance is the advance of its glyphs, got %@", label, advance]);
    } else {
        expect(advance == nil, [NSString stringWithFormat:@"%@: a proportional font has no fixed advance, got %@", label, advance]);
    }
    expect([d objectForKey:NSFontSizeAttribute] != nil && [d pointSize] == [font pointSize],
           [NSString stringWithFormat:@"%@: size attribute", label]);
    expect([[d objectForKey:NSFontTraitsAttribute] isKindOfClass:[NSDictionary class]],
           [NSString stringWithFormat:@"%@: traits attribute", label]);
    // CoreText names the style of the same font the same way.
    CTFontDescriptorRef cd = CTFontCopyFontDescriptor((CTFontRef)font);
    CFTypeRef style = CTFontDescriptorCopyAttribute(cd, kCTFontStyleNameAttribute);
    expect(style != NULL && [(NSString *)style isEqualToString:face],
           [NSString stringWithFormat:@"%@: NSFont face %@ and CoreText style %@ agree", label, face, style]);
    CFRelease(style);
    CFRelease(cd);
    NSLog(@"%@: face=%@ visible=%@", label, face, visible);
}

int main(void)
{
    @autoreleasepool
    {
        [NSApplication sharedApplication];
        NSFont *system = [NSFont systemFontOfSize:13];
        checkFont(@"system", system, NO);
        checkFont(@"bold system", [NSFont boldSystemFontOfSize:13], NO);
        checkFont(@"monospaced system", [NSFont monospacedSystemFontOfSize:13 weight:NSFontWeightRegular], YES);
        checkFont(@"user fixed pitch", [NSFont userFixedPitchFontOfSize:13], YES);
        // Fonts no family lists reach the fallback face: the face is the font's own style, not a constant.
        checkFont(@"proportional Bold Italic", [NSFont fontWithName:@"Liberation Sans:style=Bold Italic" size:13], NO);
        checkFont(@"proportional Italic", [NSFont fontWithName:@"Liberation Sans:style=Italic" size:13], NO);
        checkFont(@"proportional Light", [NSFont fontWithName:@"URW Bookman:style=Light" size:13], NO);
        checkFont(@"proportional Roman", [NSFont fontWithName:@"C059" size:13], NO);
        checkFont(@"monospaced Bold", [NSFont fontWithName:@"Liberation Mono:style=Bold" size:13], YES);
        expect([[[system fontDescriptor] objectForKey:NSFontFaceAttribute] isEqualToString:@"Regular"],
               @"the regular system font is in the Regular face");
        NSFontDescriptor *boldItalic = [[NSFont fontWithName:@"Liberation Sans:style=Bold Italic" size:13] fontDescriptor];
        expect([[boldItalic objectForKey:NSFontFaceAttribute] isEqualToString:@"Bold Italic"], @"a bold italic font is in the Bold Italic face");
        NSLog(@"appkit-font-descriptor-attributes: ok");
    }
    return 0;
}
