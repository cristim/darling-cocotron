/*
 This file is part of Darling.

 Darling is free software; you can redistribute it and/or modify
 it under the terms of the GNU General Public License as published by
 the Free Software Foundation, either version 3 of the License, or
 (at your option) any later version.

 Darling is distributed in the hope that it will be useful,
 but WITHOUT ANY WARRANTY; without even the implied warranty of
 MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 GNU General Public License for more details.

 You should have received a copy of the GNU General Public License
 along with Darling.  If not, see <http://www.gnu.org/licenses/>.
*/

#import <AppKit/NSFont.h>
#import <AppKit/NSFontDescriptor.h>

@interface NSFont (NSFontTextStyle)
+ (NSFont *) preferredFontForTextStyle: (NSFontTextStyle) style
                               options: (NSDictionary *) options;
+ (NSFont *) preferredFontForTextStyle: (NSFontTextStyle) style
                  addingSymbolicTraits: (NSFontSymbolicTraits) traits;
@end

@implementation NSFont (NSFontTextStyle)

// Point sizes of the macOS text styles in Apple's Human Interface Guidelines
// (typography, built-in text styles); headline is the bold 13 point style.
// The system's "preferred size" setting does not exist here, so this is always
// the default size. An unknown style gets the body font, as the system does
// for a style it cannot place. The options are ignored: the only documented
// key concerns adaptive image glyphs.
+ (NSFont *) preferredFontForTextStyle: (NSFontTextStyle) style
                               options: (NSDictionary *) options {
    static const struct { NSString *const *style; CGFloat size; } sizes[] = {
        { &NSFontTextStyleLargeTitle, 26 },
        { &NSFontTextStyleTitle1, 22 },
        { &NSFontTextStyleTitle2, 17 },
        { &NSFontTextStyleTitle3, 15 },
        { &NSFontTextStyleSubheadline, 11 },
        { &NSFontTextStyleBody, 13 },
        { &NSFontTextStyleCallout, 12 },
        { &NSFontTextStyleFootnote, 10 },
        { &NSFontTextStyleCaption1, 10 },
        { &NSFontTextStyleCaption2, 10 },
    };

    if ([style isEqualToString: NSFontTextStyleHeadline])
        return [NSFont boldSystemFontOfSize: 13];
    for (size_t i = 0; i < sizeof(sizes) / sizeof(sizes[0]); i++)
        if ([style isEqualToString: *sizes[i].style])
            return [NSFont systemFontOfSize: sizes[i].size];
    return [NSFont systemFontOfSize: 13];
}

// GUESS, not in the public documentation: a private class method an app was
// seen to send. The signature is unverified. Answered as the style's preferred
// font with the traits added to the ones it has.
+ (NSFont *) preferredFontForTextStyle: (NSFontTextStyle) style
                  addingSymbolicTraits: (NSFontSymbolicTraits) traits {
    NSFont *font = [self preferredFontForTextStyle: style options: nil];
    NSFontDescriptor *descriptor = [[font fontDescriptor]
            fontDescriptorWithSymbolicTraits: [[font fontDescriptor] symbolicTraits] | traits];
    NSFont *result = [NSFont fontWithDescriptor: descriptor size: [font pointSize]];
    return result != nil ? result : font;
}

@end
