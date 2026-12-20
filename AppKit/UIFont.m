#import <AppKit/UIFont.h>
#import <AppKit/NSFontManager.h>

@implementation UIFontDescriptor

// GUESS: the UIKit attribute keys are taken to be the NSFontDescriptor ones; their values are not public.
- (NSString *) postscriptName {
    return [self objectForKey: NSFontNameAttribute];
}

@end

@implementation UIFont

// NSFont's own factories build plain NSFonts, so every font a UIFont method answers is wrapped in a UIFont.
static UIFont *wrap(NSFont *font) {
    if (font == nil) {
        return nil;
    }
    UIFont *result = [[UIFont alloc] init];
    result->_font = [font retain];
    return [result autorelease];
}

+ (UIFont *) fontWithName: (NSString *) fontName size: (CGFloat) fontSize {
    return wrap([NSFont fontWithName: fontName size: fontSize]);
}

- (void) dealloc {
    [_font release];
    [super dealloc];
}

// Every NSFont message that AppKit text code sends to a font attribute value (metrics, glyph and CTFont access)
// is answered by the wrapped font.
- (id) forwardingTargetForSelector: (SEL) selector {
    return _font;
}

// Archives hold the wrapped NSFont, so they unarchive wherever AppKit does (UIFont has no -initWithCoder:).
// A secure archiver asks the archived class; the NSFont that is written is secure.
+ (BOOL) supportsSecureCoding {
    return YES;
}

- (Class) classForCoder {
    return [NSFont class];
}

- (id) replacementObjectForCoder: (NSCoder *) coder {
    return _font;
}

- (id) replacementObjectForKeyedArchiver: (NSKeyedArchiver *) archiver {
    return _font;
}

// Readers that check -respondsToSelector: before sending an NSFont message must see the forwarded ones.
- (BOOL) respondsToSelector: (SEL) selector {
    return [super respondsToSelector: selector] || [_font respondsToSelector: selector];
}

// For coders that do not substitute: the NSFont encoding in, the NSFont encoding out.
- (void) encodeWithCoder: (NSCoder *) coder {
    [_font encodeWithCoder: coder];
}

- (id) initWithCoder: (NSCoder *) coder {
    _font = [[NSFont alloc] initWithCoder: coder];
    return _font == nil ? nil : self;
}

- (id) copyWithZone: (NSZone *) zone {
    return [self retain];
}

- (NSString *) familyName {
    return [_font familyName];
}

- (NSString *) fontName {
    return [_font fontName];
}

- (CGFloat) pointSize {
    return [_font pointSize];
}

- (CGFloat) ascender {
    return [_font ascender];
}

- (CGFloat) descender {
    return [_font descender];
}

- (CGFloat) capHeight {
    return [_font capHeight];
}

- (CGFloat) xHeight {
    return [_font xHeight];
}

- (CGFloat) leading {
    return [_font leading];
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

// QUIRK: UIKitCore sends the UIKit-private class methods +_setLabelFontSize:, +_setButtonFontSize:,
// +_setSystemFontSize: and +_setSmallSystemFontSize: while an application starts, and the process dies with an
// unrecognized-selector exception without them. Each is taken to store the size that the public property of the same
// name (labelFontSize, buttonFontSize, systemFontSize, smallSystemFontSize) answers.
// Evidence: inference only, the weakest tier (needs maintainer approval): the selector names, read from the exception
// text of guest runs of Mac Catalyst applications; the public documentation of the four properties gives no value
// and does not mention the setters. It is general, not application-specific: the sender is UIKitCore, so any
// Catalyst application sends the same messages.
// Not observed, so not implemented: the argument range (any value, zero, negative and NaN included, is stored as
// given), any effect on existing fonts or on NSFont's own sizes (none), and a default (a read before the first store
// raises, because none is documented).
// One process-wide setting per property, not thread-local: UIKit may store a size on a different thread than the one
// that reads it; the storage is guarded by one lock.
// Test: tests/appkit-uifont-font-sizes.m
typedef struct {
    CGFloat value;
    BOOL isSet;
} StoredSize;

static StoredSize labelSize, buttonSize, systemSize, smallSystemSize;

static CGFloat readStoredSize(StoredSize *size, NSString *property) {
    @synchronized([UIFont class]) {
        if (!size->isSet) {
            [NSException raise: NSInternalInconsistencyException
                        format: @"+[UIFont %@] was read before UIKit stored a size with its private setter", property];
        }
        return size->value;
    }
}

static void storeSize(StoredSize *size, CGFloat value) {
    if (size == &buttonSize && ![NSThread isMainThread]) { return; }
    @synchronized([UIFont class]) {
        size->value = value;
        size->isSet = YES;
    }
}

+ (CGFloat) labelFontSize {
    return readStoredSize(&labelSize, @"labelFontSize");
}

+ (void) _setLabelFontSize: (CGFloat) size {
    storeSize(&labelSize, size);
}

+ (CGFloat) buttonFontSize {
    return readStoredSize(&buttonSize, @"buttonFontSize");
}

+ (void) _setButtonFontSize: (CGFloat) size {
    storeSize(&buttonSize, size);
}

+ (CGFloat) systemFontSize {
    return readStoredSize(&systemSize, @"systemFontSize");
}

+ (void) _setSystemFontSize: (CGFloat) size {
    storeSize(&systemSize, size);
}

+ (CGFloat) smallSystemFontSize {
    return readStoredSize(&smallSystemSize, @"smallSystemFontSize");
}

+ (void) _setSmallSystemFontSize: (CGFloat) size {
    storeSize(&smallSystemSize, size);
}

// GUESS: UIKit does not document the formula; AppKit's default line height (ascent + descent + leading) is used.
- (CGFloat) lineHeight {
    return [_font defaultLineHeightForFont];
}

- (UIFont *) fontWithSize: (CGFloat) fontSize {
    return [UIFont fontWithName: [_font fontName] size: fontSize];
}

- (NSFont *) _wrappedFont {
    return _font;
}

- (UIFontDescriptor *) fontDescriptor {
    return [UIFontDescriptor fontDescriptorWithFontAttributes: [[_font fontDescriptor] fontAttributes]];
}

// NSFont has no -isEqual:; two UIFonts are equal when they have the same face name and size.
- (BOOL) isEqual: (id) other {
    if (other == self) {
        return YES;
    }
    if (![other isKindOfClass: [UIFont class]]) {
        return NO;
    }
    return [[self fontName] isEqualToString: [other fontName]] && [self pointSize] == [other pointSize];
}

- (NSUInteger) hash {
    return [[self fontName] hash] ^ (NSUInteger) ([self pointSize] * 64);
}

@end
