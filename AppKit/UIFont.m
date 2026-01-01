#import <AppKit/UIFont.h>
#import <AppKit/NSFontManager.h>

@implementation UIFontDescriptor

// GUESS: the UIKit attribute keys are taken to be the NSFontDescriptor ones; their values are not public.
- (NSString *) postscriptName {
    return [self objectForKey: NSFontNameAttribute];
}

@end

@implementation UIFont

// NSFont's own factories build plain NSFonts, so every font a UIFont method answers is rebuilt as a UIFont of the
// same face and size.
static UIFont *wrap(NSFont *font) {
    if (font == nil) {
        return nil;
    }
    return [[[UIFont alloc] initWithName: [font fontName] size: [font pointSize]] autorelease];
}

+ (UIFont *) fontWithName: (NSString *) fontName size: (CGFloat) fontSize {
    return [[[UIFont alloc] initWithName: fontName size: fontSize] autorelease];
}

// UIKit: a size of 0 takes the descriptor's own size.
+ (UIFont *) fontWithDescriptor: (NSFontDescriptor *) descriptor size: (CGFloat) pointSize {
    return wrap([NSFont fontWithDescriptor: descriptor size: pointSize == 0 ? [descriptor pointSize] : pointSize]);
}

+ (UIFont *) systemFontOfSize: (CGFloat) fontSize {
    return wrap([NSFont systemFontOfSize: fontSize]);
}

+ (UIFont *) systemFontOfSize: (CGFloat) fontSize weight: (CGFloat) weight {
    return wrap([NSFont systemFontOfSize: fontSize weight: weight]);
}

+ (UIFont *) boldSystemFontOfSize: (CGFloat) fontSize {
    return wrap([NSFont boldSystemFontOfSize: fontSize]);
}

+ (UIFont *) italicSystemFontOfSize: (CGFloat) fontSize {
    // -fontWithDescriptor:size: resolves by name and ignores a trait-only change, so the font manager adds the trait.
    NSFont *system = [NSFont systemFontOfSize: fontSize];
    return wrap([[NSFontManager sharedFontManager] convertFont: system toHaveTrait: NSItalicFontMask]);
}

+ (UIFont *) monospacedSystemFontOfSize: (CGFloat) fontSize weight: (CGFloat) weight {
    return wrap([NSFont monospacedSystemFontOfSize: fontSize weight: weight]);
}

+ (UIFont *) monospacedDigitSystemFontOfSize: (CGFloat) fontSize weight: (CGFloat) weight {
    return wrap([NSFont monospacedDigitSystemFontOfSize: fontSize weight: weight]);
}

+ (NSArray *) familyNames {
    return [[NSFontManager sharedFontManager] availableFontFamilies];
}

// -availableMembersOfFontFamily: answers one array per member, whose first element is the PostScript name.
+ (NSArray *) fontNamesForFamilyName: (NSString *) familyName {
    NSMutableArray *names = [NSMutableArray array];
    for (NSArray *member in [[NSFontManager sharedFontManager] availableMembersOfFontFamily: familyName]) {
        [names addObject: [member objectAtIndex: 0]];
    }
    return names;
}

// GUESS: UIKit does not document the formula; AppKit's default line height (ascent + descent + leading) is used.
- (CGFloat) lineHeight {
    return [self defaultLineHeightForFont];
}

- (UIFont *) fontWithSize: (CGFloat) fontSize {
    return [[[UIFont alloc] initWithName: [self fontName] size: fontSize] autorelease];
}

- (UIFontDescriptor *) fontDescriptor {
    return [UIFontDescriptor fontDescriptorWithFontAttributes: [[super fontDescriptor] fontAttributes]];
}

// NSFont has no -isEqual:; two fonts are equal when they have the same face name and size.
- (BOOL) isEqual: (id) other {
    if (other == self) {
        return YES;
    }
    if (![other isKindOfClass: [NSFont class]]) {
        return NO;
    }
    return [[self fontName] isEqualToString: [other fontName]] && [self pointSize] == [other pointSize];
}

- (NSUInteger) hash {
    return [[self fontName] hash] ^ (NSUInteger) ([self pointSize] * 64);
}

@end
