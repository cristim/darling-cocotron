// The descriptor of a font carries its style name (kCTFontStyleNameAttribute), as CTFontDescriptorCopyAttribute reads it. Before,
// CTFontCopyFontDescriptor set no style, so the attribute was NULL for every font.
//
// The style is the style name of the font's face as FreeType reads it from the font file; only a face with no style name is
// named from the font's symbolic traits (KTFontStyleNameForTraits). GUESS (not in the public documentation): that this is the
// style a Mac gives; a real-Mac probe (mac-probe/guess_notes_fontdesc_attrs.m) shows what Apple answers.
// kCTFontURLAttribute and kCTFontFormatAttribute stay NULL: no accessor gives CoreText the file or format of a font. The test
// pins that so a later change that adds them has to update it.
#import <CoreText/CoreText.h>
#import <CoreText/KTFont.h>
#import <Foundation/Foundation.h>
#include <dlfcn.h>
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

// family is the family the font must come from: a missing test font is a failure, not a substitute that passes.
static void checkStyle(const char *name, const char *family, NSString *expected, uint32_t traits)
{
    CTFontRef font = CTFontCreateWithName((CFStringRef)@(name), 14, NULL);
    expect(font != NULL, @"font");
    CFStringRef familyName = CTFontCopyFamilyName(font);
    expect(familyName != NULL && [(NSString *)familyName isEqualToString:@(family)],
           [NSString stringWithFormat:@"the test font %s is installed (family %@)", name, familyName]);
    CFRelease(familyName);
    expect((CTFontGetSymbolicTraits(font) & (kCTFontTraitBold | kCTFontTraitItalic)) == traits,
           [NSString stringWithFormat:@"%s has the symbolic traits the test expects", name]);
    NSString *style = styleOf(font);
    expect([style isEqualToString:expected], [NSString stringWithFormat:@"the style of %s is %@, got %@", name, expected, style]);
    CFRelease(font);
}

// After the descriptor checks, so a build without KTFontCopyStyleName reports the descriptor failure first.
static void checkCopyStyleName(const char *name, NSString *expected)
{
    CTFontRef font = CTFontCreateWithName((CFStringRef)@(name), 14, NULL);
    CFStringRef copied = KTFontCopyStyleName(font);
    expect(copied != NULL && [(NSString *)copied isEqualToString:expected], @"KTFontCopyStyleName answers the style of the descriptor");
    CFRelease(copied);
    CFRelease(font);
}

// A style name from FreeType is UTF-8 or, when the bytes are not, ISO Latin 1: never dropped for its encoding.
static void checkEncoding(void)
{
    CFStringRef (*fromCString)(const char *) = (CFStringRef(*)(const char *))dlsym(RTLD_DEFAULT, "KTFontCopyStyleNameFromCString");
    expect(fromCString != NULL, @"KTFontCopyStyleNameFromCString exists");
    NSString *cafe = [NSString stringWithFormat:@"Caf%C", (unichar)0xe9];
    NSString *lightY = [NSString stringWithFormat:@"Light%C", (unichar)0xff];
    CFStringRef plain = fromCString("Bold");
    expect(plain != NULL && [(NSString *)plain isEqualToString:@"Bold"], @"an ASCII name");
    CFRelease(plain);
    CFStringRef utf8 = fromCString("Caf\xc3\xa9");
    expect(utf8 != NULL && [(NSString *)utf8 isEqualToString:cafe], @"a UTF-8 name is decoded as UTF-8");
    CFRelease(utf8);
    CFStringRef latin1 = fromCString("Light\xff");
    expect(latin1 != NULL && [(NSString *)latin1 isEqualToString:lightY], @"a name that is not UTF-8 is decoded as Latin 1, not dropped");
    CFRelease(latin1);
    expect(fromCString(NULL) == NULL, @"no name, no style");
}

int main(void)
{
    @autoreleasepool
    {
        checkEncoding();
        // Fontconfig pattern names, the form this stack gives its own fonts ("Liberation Sans:style=Bold:..." is the bold system font).
        checkStyle("Liberation Sans", "Liberation Sans", @"Regular", 0);
        checkStyle("Liberation Sans:style=Bold", "Liberation Sans", @"Bold", kCTFontTraitBold);
        checkStyle("Liberation Sans:style=Italic", "Liberation Sans", @"Italic", kCTFontTraitItalic);
        checkStyle("Liberation Sans:style=Bold Italic", "Liberation Sans", @"Bold Italic", kCTFontTraitBold | kCTFontTraitItalic);
        // Styles the traits cannot name: the face's own name, not the traits' "Regular".
        checkStyle("C059", "C059", @"Roman", 0);
        checkStyle("Z003:style=Medium Italic", "Z003", @"Medium Italic", kCTFontTraitItalic);
        checkStyle("URW Bookman:style=Light", "URW Bookman", @"Light", 0);
        checkCopyStyleName("Liberation Sans:style=Bold Italic", @"Bold Italic");
        checkCopyStyleName("URW Bookman:style=Light", @"Light");

        // The names for traits, used only when a face has no style name.
        expect([(NSString *)KTFontStyleNameForTraits(0) isEqualToString:@"Regular"], @"no traits: Regular");
        expect([(NSString *)KTFontStyleNameForTraits(kCTFontTraitBold) isEqualToString:@"Bold"], @"bold: Bold");
        expect([(NSString *)KTFontStyleNameForTraits(kCTFontTraitItalic) isEqualToString:@"Italic"], @"italic: Italic");
        expect([(NSString *)KTFontStyleNameForTraits(kCTFontTraitBold | kCTFontTraitItalic) isEqualToString:@"Bold Italic"], @"bold and italic: Bold Italic");
        expect([(NSString *)KTFontStyleNameForTraits(kCTFontTraitMonoSpace) isEqualToString:@"Regular"], @"other traits do not name a style");

        NSLog(@"coretext-font-descriptor-style: ok");
    }
    return 0;
}
