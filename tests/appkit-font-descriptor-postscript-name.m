// NSFontDescriptor.postscriptName (public documentation: "The PostScript name of the receiver", type String?, so nil when
// the descriptor has none).
//
// GUESS (not in the public documentation): that a descriptor with no PostScript name attribute answers its font name
// attribute, which is the PostScript name of the font for the descriptor of an NSFont (as in this stack, where -fontName is
// the PostScript name). The macOS version that introduced the property is not stated in the documentation page fetched.
#import <AppKit/AppKit.h>
#import <CoreText/CoreText.h>
#include <stdlib.h>

static void expect(BOOL c, NSString *m)
{
    if (!c)
    {
        NSLog(@"FAIL: %@", m);
        exit(1);
    }
}

int main(void)
{
    @autoreleasepool
    {
        [NSApplication sharedApplication];
        SEL postscriptName = NSSelectorFromString(@"postscriptName");
        expect([NSFontDescriptor instancesRespondToSelector:postscriptName], @"NSFontDescriptor answers postscriptName");

        NSFontDescriptor *named = [NSFontDescriptor fontDescriptorWithFontAttributes:@{NSFontNameAttribute : @"Foo-Bold"}];
        expect([[named performSelector:postscriptName] isEqualToString:@"Foo-Bold"],
               @"the font name attribute is the PostScript name when none is given");

        NSFontDescriptor *both = [NSFontDescriptor
                fontDescriptorWithFontAttributes:@{NSFontNameAttribute : @"Foo Bold", (id)kCTFontPostScriptNameAttribute : @"Foo-Bold"}];
        expect([[both performSelector:postscriptName] isEqualToString:@"Foo-Bold"], @"an explicit PostScript name wins");

        NSFontDescriptor *none = [NSFontDescriptor fontDescriptorWithFontAttributes:@{NSFontFamilyAttribute : @"Foo"}];
        expect([none performSelector:postscriptName] == nil, @"a descriptor with no name has no PostScript name (the property is optional)");

        NSFont *system = [NSFont systemFontOfSize:13];
        NSString *fontPS = [(id)CTFontCopyPostScriptName((CTFontRef)system) autorelease];
        NSString *descriptorPS = [[system fontDescriptor] performSelector:postscriptName];
        expect(fontPS != nil && [descriptorPS isEqualToString:fontPS], @"the descriptor of a font has that font's PostScript name");
        NSLog(@"appkit-font-descriptor-postscript-name: ok (%@)", descriptorPS);
    }
    return 0;
}
