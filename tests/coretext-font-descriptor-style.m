// The descriptor of a font carries its style name (kCTFontStyleNameAttribute), as CTFontDescriptorCopyAttribute reads it.
// Before, CTFontCopyFontDescriptor set no style, so the attribute was NULL for every font.
//
// GUESS (not in the public documentation): the style names. This CoreText has no style name for a face, so it derives one
// from the symbolic traits: "Regular", "Bold", "Italic", "Bold Italic". A real-Mac probe (mac-probe/guess_notes_fontdesc_attrs.m)
// shows what Apple answers.
// kCTFontURLAttribute and kCTFontFormatAttribute stay NULL: this CoreText keeps no file or format for a font. The test pins that
// so a later change that adds them has to update it.
#import <CoreText/CoreText.h>
#import <Foundation/Foundation.h>
#include <stdlib.h>

static void expect(BOOL c, NSString *m)
{
    if (!c)
    {
        NSLog(@"FAIL: %@", m);
        exit(1);
    }
}

static NSString *styleOf(CTFontRef font)
{
    CTFontDescriptorRef descriptor = CTFontCopyFontDescriptor(font);
    expect(descriptor != NULL, @"a font has a descriptor");
    CFTypeRef style = CTFontDescriptorCopyAttribute(descriptor, kCTFontStyleNameAttribute);
    CFTypeRef url = CTFontDescriptorCopyAttribute(descriptor, kCTFontURLAttribute);
    CFTypeRef format = CTFontDescriptorCopyAttribute(descriptor, kCTFontFormatAttribute);
    expect(url == NULL && format == NULL, @"no file URL or format is kept for a font, so the attributes are absent");
    CFRelease(descriptor);
    NSString *result = style != NULL ? [NSString stringWithString:(NSString *)style] : nil;
    if (style != NULL)
        CFRelease(style);
    return result;
}

int main(void)
{
    @autoreleasepool
    {
        // Fontconfig pattern names, the form this stack gives its own fonts ("Liberation Sans:style=Bold:..." is the bold system font).
        CTFontRef regular = CTFontCreateWithName(CFSTR("Liberation Sans"), 14, NULL);
        expect(regular != NULL && !(CTFontGetSymbolicTraits(regular) & (kCTFontTraitBold | kCTFontTraitItalic)), @"a regular font");
        expect([styleOf(regular) isEqualToString:@"Regular"], @"the descriptor of a regular font names its style Regular");

        CTFontRef bold = CTFontCreateWithName(CFSTR("Liberation Sans:style=Bold"), 14, NULL);
        expect(bold != NULL && (CTFontGetSymbolicTraits(bold) & kCTFontTraitBold), @"a bold font");
        expect([styleOf(bold) isEqualToString:@"Bold"], @"the descriptor of a bold font names its style Bold");

        CTFontRef italic = CTFontCreateWithName(CFSTR("Liberation Sans:style=Italic"), 14, NULL);
        expect(italic != NULL && (CTFontGetSymbolicTraits(italic) & kCTFontTraitItalic), @"an italic font");
        expect([styleOf(italic) isEqualToString:@"Italic"], @"the descriptor of an italic font names its style Italic");

        CFRelease(italic);
        CFRelease(bold);
        CFRelease(regular);
        NSLog(@"coretext-font-descriptor-style: ok");
    }
    return 0;
}
