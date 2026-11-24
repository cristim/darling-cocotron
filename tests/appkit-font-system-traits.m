/*
Guest test: the system font ("San Francisco", no family lists it) can be made bold and italic.
Notes' Title, Heading and Subheading are the system font from a descriptor that asks for bold (name plus symbolic bold trait);
-[NSFont fontWithDescriptor:size:] took the name alone and answered the regular face, so the headings were regular weight, and
-[NSFontManager convertFont:toHaveTrait:] logged "failed" for the same reason (no typeface to look the variant up in).
The variants are asked for in the font's fontconfig pattern. The weight and slant themselves are fontconfig's (Liberation Sans on
the test machine); the checks compare advances (bold is wider) and the drawn shape (italic differs).
Deletion probe: remove the typeface == nil fallbacks in NSFontManager.m and the bold/italic checks report FAIL.
*/
#import <AppKit/AppKit.h>
#include <stdio.h>

static int failures;
static void expect(BOOL pass, const char *name) {
    fprintf(stderr, "%s %s\n", pass ? "PASS" : "FAIL", name);
    if (!pass) failures++;
}
static CGFloat width(NSFont *font) {
    return [@"Hamburgefonstiv Wide Mmm" sizeWithAttributes:@{NSFontAttributeName: font}].width;
}

// The glyphs of "Hill" drawn in the font, as bitmap bytes.
static NSData *ink(NSFont *font) {
    NSBitmapImageRep *rep = [[[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:100 pixelsHigh:40 bitsPerSample:8
        samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0] autorelease];
    [NSGraphicsContext saveGraphicsState];
    [NSGraphicsContext setCurrentContext:[NSGraphicsContext graphicsContextWithBitmapImageRep:rep]];
    [@"Hill" drawAtPoint:NSMakePoint(5, 5) withAttributes:@{NSFontAttributeName: font, NSForegroundColorAttributeName: [NSColor blackColor]}];
    [NSGraphicsContext restoreGraphicsState];
    return [NSData dataWithBytes:[rep bitmapData] length:[rep bytesPerRow] * 40];
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSFontManager *manager = [NSFontManager sharedFontManager];
        NSFont *regular = [NSFont systemFontOfSize:16];
        CGFloat regularWidth = width(regular);

        expect(width([NSFont boldSystemFontOfSize:16]) > regularWidth + 1, "boldSystemFontOfSize: is wider than the regular system font");
        NSFont *bold = [manager convertFont:regular toHaveTrait:NSBoldFontMask];
        expect(width(bold) > regularWidth + 1, "convertFont:toHaveTrait: bold makes the system font bold");
        expect(fabs(width([manager convertFont:bold toNotHaveTrait:NSBoldFontMask]) - regularWidth) < 0.5, "toNotHaveTrait: bold returns to the regular width");
        NSFont *italic = [manager convertFont:regular toHaveTrait:NSItalicFontMask];
        expect(![ink(italic) isEqualToData:ink(regular)], "convertFont:toHaveTrait: italic draws a different shape than the regular system font");

        NSFont *boldItalic = [manager convertFont:italic toHaveTrait:NSBoldFontMask];
        expect(width(boldItalic) > regularWidth + 1 && ![ink(boldItalic) isEqualToData:ink(bold)], "asking for bold on an italic font keeps the italic");

        NSMutableDictionary *attrs = [NSMutableDictionary dictionaryWithObject:[regular fontName] forKey:NSFontNameAttribute];
        NSFontDescriptor *plain = [NSFontDescriptor fontDescriptorWithFontAttributes:attrs];
        expect(fabs(width([NSFont fontWithDescriptor:plain size:16]) - regularWidth) < 0.5, "a descriptor with only the name is the regular font");
        [attrs setObject:@{NSFontSymbolicTrait: @(NSFontBoldTrait)} forKey:NSFontTraitsAttribute];
        NSFontDescriptor *boldByTrait = [NSFontDescriptor fontDescriptorWithFontAttributes:attrs];
        expect(width([NSFont fontWithDescriptor:boldByTrait size:16]) > regularWidth + 1, "a descriptor with the bold symbolic trait is bold");
        [attrs setObject:@{NSFontWeightTrait: @(NSFontWeightBold)} forKey:NSFontTraitsAttribute];
        NSFontDescriptor *boldByWeight = [NSFontDescriptor fontDescriptorWithFontAttributes:attrs];
        expect(width([NSFont fontWithDescriptor:boldByWeight size:16]) > regularWidth + 1, "a descriptor with a bold weight is bold");
        [attrs setObject:@{NSFontWeightTrait: @5} forKey:NSFontTraitsAttribute];
        NSFontDescriptor *managerScale = [NSFontDescriptor fontDescriptorWithFontAttributes:attrs];
        expect(fabs(width([NSFont fontWithDescriptor:managerScale size:16]) - regularWidth) < 0.5,
               "a weight trait on NSFontManager's 0-15 scale (5, the normal weight) stays regular");
        [attrs setObject:@{NSFontWeightTrait: @(NSFontWeightRegular)} forKey:NSFontTraitsAttribute];
        NSFontDescriptor *regularByWeight = [NSFontDescriptor fontDescriptorWithFontAttributes:attrs];
        expect(fabs(width([NSFont fontWithDescriptor:regularByWeight size:16]) - regularWidth) < 0.5, "a descriptor with the regular weight stays regular");
        fprintf(stderr, "RESULT failures=%d\n", failures);
    }
    return failures ? 1 : 0;
}
