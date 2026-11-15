// -[NSFontDescriptor fontDescriptorWithDesign:] returns nil for a design it cannot give (public documentation: the result
// is optional) but says why, once per process and reason, instead of failing silently.
//
// What it returns is unchanged (tests/appkit-font-system-design.m pins it). GUESS (not in the public documentation;
// mac-probe/guess_notes_fontdesc_attrs.m asks a real Mac): that Apple also answers nil for the rounded design when it has no
// rounded system font, and answers a monospaced or rounded descriptor for a font that is not the system font.
#import <AppKit/AppKit.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

static void expect(BOOL c, NSString *m)
{
    if (!c)
    {
        printf("FAIL: %s\n", [m UTF8String]);
        fflush(stdout);
        exit(1);
    }
}

static NSString *readFile(const char *path)
{
    NSData *data = [NSData dataWithContentsOfFile:@(path)];
    return data ? [[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] autorelease] : @"";
}

static NSUInteger count(NSString *haystack, NSString *needle)
{
    return [[haystack componentsSeparatedByString:needle] count] - 1;
}

int main(void)
{
    @autoreleasepool
    {
        [NSApplication sharedApplication];
        NSFontDescriptor *system = [[NSFont systemFontOfSize:13] fontDescriptor];
        // A font that is not the system font: the fixed-pitch font, whose family differs from the system family.
        NSString *otherFamily = [[NSFont userFixedPitchFontOfSize:13] familyName];
        expect(otherFamily != nil && ![otherFamily isEqualToString:[[NSFont systemFontOfSize:0] familyName]], @"a font other than the system font");
        NSFontDescriptor *plain = [NSFontDescriptor fontDescriptorWithFontAttributes:@{NSFontFamilyAttribute : otherFamily}];

        char path[] = "/tmp/design-fail-loud-XXXXXX";
        int fd = mkstemp(path);
        expect(fd >= 0, @"temporary file");
        close(fd);
        expect(freopen(path, "w", stderr) != NULL, @"redirect stderr");

        // A design that cannot be a design: nil, reported once however often it is asked.
        expect([system fontDescriptorWithDesign:@"NSCTFontUIFontDesignBogus"] == nil, @"unknown design is nil");
        expect([system fontDescriptorWithDesign:@"NSCTFontUIFontDesignBogus"] == nil, @"unknown design is nil again");
        // Not the system font: no designs, reported once per design.
        expect([plain fontDescriptorWithDesign:NSFontDescriptorSystemDesignMonospaced] == nil, @"non-system font, monospaced");
        expect([plain fontDescriptorWithDesign:NSFontDescriptorSystemDesignMonospaced] == nil, @"non-system font, monospaced again");
        // The design stock fontconfig has no family for (ui-rounded, see appkit-font-system-design.md).
        BOOL roundedNil = [system fontDescriptorWithDesign:NSFontDescriptorSystemDesignRounded] == nil;
        BOOL roundedNilAgain = [system fontDescriptorWithDesign:NSFontDescriptorSystemDesignRounded] == nil;
        fflush(stderr);

        NSString *log = readFile(path);
        unlink(path);
        expect(count(log, @"fontDescriptorWithDesign:") > 0, @"the nil results are reported");
        expect(count(log, @"NSCTFontUIFontDesignBogus") == 1, @"an unknown design is reported once");
        expect(count(log, @"NSCTFontUIFontDesignMonospaced") == 1, @"a monospaced design of a non-system font is reported once");
        if (roundedNil && roundedNilAgain)
            expect(count(log, @"NSCTFontUIFontDesignRounded") == 1, @"the rounded design with no family is reported once");
        printf("appkit-font-descriptor-design-fail-loud: ok\n");
    }
    return 0;
}
