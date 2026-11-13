// Link with candidate AppKit; no windows are needed.
#import <AppKit/AppKit.h>
#include <stdlib.h>

static void expect(BOOL condition, NSString *message) {
    if (!condition) { NSLog(@"FAIL: %@", message); exit(1); }
}

// UIFont and UIFontDescriptor (UIKit documentation) answer from the font set and metrics of NSFont and
// NSFontDescriptor, which the AppKit-exported classes wrap; the expected values here come from NSFont.
int main(void) {
    @autoreleasepool {
        NSFont *reference = [NSFont systemFontOfSize:17];
        UIFont *font = [UIFont systemFontOfSize:17];
        expect(font != nil, @"the system font exists");
        expect([font pointSize] == 17, @"the point size is the requested one");
        expect([[font fontName] isEqualToString:[reference fontName]], @"the font name is the NSFont one");
        expect([[font familyName] isEqualToString:[reference familyName]], @"the family name is the NSFont one");
        expect([font ascender] == [reference ascender] && [font descender] == [reference descender], @"vertical metrics are the NSFont ones");
        expect([font capHeight] == [reference capHeight] && [font xHeight] == [reference xHeight], @"height metrics are the NSFont ones");
        expect([font leading] == [reference leading], @"leading is the NSFont one");
        expect([font lineHeight] > 0, @"a line has a height");

        UIFont *resized = [font fontWithSize:30];
        expect([resized pointSize] == 30 && [[resized fontName] isEqualToString:[font fontName]], @"fontWithSize: keeps the face");

        UIFont *bold = [UIFont boldSystemFontOfSize:17];
        expect(([[bold fontDescriptor] symbolicTraits] & UIFontDescriptorTraitBold) != 0, @"the bold system font has the bold trait");
        UIFont *named = [UIFont fontWithName:[font fontName] size:12];
        expect(named != nil && [named pointSize] == 12, @"a font is found by its own name");
        expect([[UIFont familyNames] count] > 0, @"the family list is not empty");

        UIFontDescriptor *descriptor = [UIFontDescriptor fontDescriptorWithName:[font fontName] size:21];
        expect([descriptor pointSize] == 21, @"the descriptor keeps its size");
        expect([[descriptor postscriptName] isEqualToString:[font fontName]], @"the descriptor keeps its name");
        expect([[descriptor fontDescriptorWithSize:9] pointSize] == 9, @"fontDescriptorWithSize: changes the size");
        expect([[descriptor fontDescriptorWithSymbolicTraits:UIFontDescriptorTraitItalic] symbolicTraits] & UIFontDescriptorTraitItalic, @"the italic trait is applied");
        expect([[UIFont fontWithDescriptor:descriptor size:0] pointSize] == 21, @"size 0 takes the descriptor size");
        expect([[UIFont fontWithDescriptor:descriptor size:11] pointSize] == 11, @"an explicit size wins");
        expect([[UIFont italicSystemFontOfSize:17] pointSize] == 17, @"the italic system font has the requested size");
        // A UIFont stands in for an NSFont where AppKit takes one.
        UIFont *twin = [UIFont systemFontOfSize:17];
        expect([font isEqual:twin] && [font hash] == [twin hash], @"two fonts of one face and size are equal");
        expect(![font isEqual:resized], @"fonts of different sizes differ");
        expect([font isEqual:reference], @"a UIFont equals the NSFont of its face and size");
        expect([font isKindOfClass:[NSFont class]] && [[font fontDescriptor] isKindOfClass:[NSFontDescriptor class]], @"a UIFont is an NSFont and its descriptor an NSFontDescriptor");
        NSMutableAttributedString *text = [[NSMutableAttributedString alloc] initWithString:@"Hello"];
        [text addAttribute:NSFontAttributeName value:font range:NSMakeRange(0, 5)];
        expect([text attribute:NSFontAttributeName atIndex:0 effectiveRange:NULL] == font, @"the attribute keeps the UIFont");
        NSMutableAttributedString *plain = [[NSMutableAttributedString alloc] initWithString:@"Hello"];
        [plain addAttribute:NSFontAttributeName value:reference range:NSMakeRange(0, 5)];
        NSSize uiSize = [text size], nsSize = [plain size];
        expect(uiSize.width > 0 && uiSize.width == nsSize.width && uiSize.height == nsSize.height, @"text measures the same with a UIFont as with its NSFont");
        NSLog(@"PASS: UIFont and UIFontDescriptor");
    }
    return 0;
}
