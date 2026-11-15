/* Copyright (c) 2007 Christopher J. W. Lloyd

Permission is hereby granted, free of charge, to any person obtaining a copy of
this software and associated documentation files (the "Software"), to deal in
the Software without restriction, including without limitation the rights to
use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of
the Software, and to permit persons to whom the Software is furnished to do so,
subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS
FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR
COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER
IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN
CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import "UIFAppKit.h"
#import <AppKit/NSDisplay.h>
#import <AppKit/NSFont.h>
#import <AppKit/NSFontDescriptor.h>
#import <AppKit/NSRaise.h>
#import <Foundation/NSDictionary.h>
#import <Foundation/NSString.h>
#import <Foundation/NSValue.h>
#import <CoreText/CTFontDescriptor.h>
#import <CoreText/KTFont.h>

NSFontDescriptorAttributeName NSFontFamilyAttribute = @"NSFontFamilyAttribute";
NSFontDescriptorAttributeName NSFontNameAttribute = @"NSFontNameAttribute";
NSFontDescriptorAttributeName NSFontFaceAttribute = @"NSFontFaceAttribute";
NSFontDescriptorAttributeName NSFontSizeAttribute = @"NSFontSizeAttribute";
NSFontDescriptorAttributeName NSFontVisibleNameAttribute = @"NSFontVisibleNameAttribute";
NSFontDescriptorAttributeName NSFontMatrixAttribute = @"NSFontMatrixAttribute";
NSFontDescriptorAttributeName NSFontVariationAttribute = @"NSCTFontVariationAttribute";
NSFontDescriptorAttributeName NSFontCharacterSetAttribute = @"NSCTFontCharacterSetAttribute";
NSFontDescriptorAttributeName NSFontCascadeListAttribute = @"NSCTFontCascadeListAttribute";
NSFontDescriptorAttributeName NSFontTraitsAttribute = @"NSCTFontTraitsAttribute";
NSFontDescriptorAttributeName NSFontFixedAdvanceAttribute = @"NSCTFontFixedAdvanceAttribute";
NSFontDescriptorAttributeName NSFontFeatureSettingsAttribute = @"NSCTFontFeatureSettingsAttribute";

NSFontDescriptorFeatureKey NSFontFeatureSelectorIdentifierKey = @"CTFeatureSelectorIdentifier";
NSFontDescriptorFeatureKey NSFontFeatureTypeIdentifierKey = @"CTFeatureTypeIdentifier";

NSFontDescriptorTraitKey NSFontSymbolicTrait = @"NSCTFontSymbolicTrait";
NSFontDescriptorTraitKey NSFontWeightTrait = @"NSCTFontWeightTrait";
NSFontDescriptorTraitKey NSFontWidthTrait = @"NSCTFontProportionTrait";
NSFontDescriptorTraitKey NSFontSlantTrait = @"NSCTFontSlantTrait";

// Single-precision values widened to CGFloat, as the real Mac holds them (mac-probe darling_probe_a1.txt lines 92-100); the
// copies in AppKit/NSTextSystemConstants.m are the exported ones and must agree (tests/font-weight-source-agree.rb).
const NSFontWeight NSFontWeightThin = -0.6f;
const NSFontWeight NSFontWeightLight = -0.4f;
const NSFontWeight NSFontWeightUltraLight = -0.8f;
const NSFontWeight NSFontWeightBlack = 0.62f;
const NSFontWeight NSFontWeightHeavy = 0.56f;
const NSFontWeight NSFontWeightSemibold = 0.3f;
const NSFontWeight NSFontWeightBold = 0.4f;
const NSFontWeight NSFontWeightMedium = 0.23f;
const NSFontWeight NSFontWeightRegular = 0.0;

NSFontDescriptorSystemDesign const NSFontDescriptorSystemDesignDefault = @"NSCTFontUIFontDesignDefault";
NSFontDescriptorSystemDesign const NSFontDescriptorSystemDesignSerif = @"NSCTFontUIFontDesignSerif";
NSFontDescriptorSystemDesign const NSFontDescriptorSystemDesignMonospaced = @"NSCTFontUIFontDesignMonospaced";
NSFontDescriptorSystemDesign const NSFontDescriptorSystemDesignRounded = @"NSCTFontUIFontDesignRounded";

static NSString *const NSFontUIFontDesignTrait = @"NSCTFontUIFontDesignTrait";

// Says, once per process and (design, reason), why fontDescriptorWithDesign: answers nil. The result is optional in the public
// documentation, so nil stays the answer; the report keeps it from being a silent one.
static void reportNoDesign(NSFontDescriptorSystemDesign design, NSString *reason) {
    static NSMutableSet *reported;
    NSString *shown = design != nil ? design : @"(nil design)";
    @synchronized([NSFontDescriptor class]) {
        if (reported == nil) {
            reported = [[NSMutableSet alloc] init];
        }
        NSString *key = [NSString stringWithFormat: @"%@|%@", shown, reason];
        if ([reported containsObject: key]) {
            return;
        }
        [reported addObject: key];
    }
    NSLog(@"NSFontDescriptor: fontDescriptorWithDesign: %@ returns nil: %@", shown, reason);
}

@implementation NSFontDescriptor : NSObject

// Every CoreText font descriptor is an NSFontDescriptor while UIFoundation is loaded, so a CTFontDescriptorRef that
// code casts to NSFontDescriptor answers its methods. GUESS (not in the public documentation; needs a real-Mac probe of
// class(CTFontDescriptorRef) and isKindOfClass: NSFontDescriptor): that the two are the same objects on macOS.
+ (void) load {
    _CTFontDescriptorSetConcreteClass(self);
}

// CF asks an Objective-C object for its type through this method, for CFGetTypeID. The attributes of two descriptors
// decide equality, as they did when a CTFontDescriptor was a plain CF object, so CFEqual and CFHash (which send
// -isEqual: and -hash to an Objective-C object) agree with that.
- (CFTypeID) _cfTypeID {
    return CTFontDescriptorGetTypeID();
}

- (BOOL) isEqual: (id) other {
    if (other == self) {
        return YES;
    }
    if (![other isKindOfClass: [NSFontDescriptor class]]) {
        return NO;
    }
    return [_attributes isEqual: ((NSFontDescriptor *) other)->_attributes];
}

- (NSUInteger) hash {
    return [_attributes hash];
}

- initWithFontAttributes: (NSDictionary *) attributes {
    _attributes = [attributes copy];
    return self;
}

- (void) dealloc {
    [_attributes release];
    [super dealloc];
}

- copyWithZone: (NSZone *) zone {
    return [self retain];
}

- (NSString *) description {
    return [NSString stringWithFormat: @"<%@ %@>", [self class], _attributes];
}

+ fontDescriptorWithFontAttributes: (NSDictionary *) attributes {
    return [[[self allocWithZone: NULL] initWithFontAttributes: attributes]
            autorelease];
}

+ fontDescriptorWithName: (NSString *) name
                  matrix: (NSAffineTransform *) matrix
{
    NSDictionary *attributes = [NSDictionary
            dictionaryWithObjectsAndKeys: name, NSFontNameAttribute, matrix,
                                          NSFontMatrixAttribute, nil];
    return [[[self allocWithZone: NULL] initWithFontAttributes: attributes]
            autorelease];
}

+ fontDescriptorWithName: (NSString *) name size: (CGFloat) pointSize {
    NSDictionary *attributes = [NSDictionary
            dictionaryWithObjectsAndKeys: name, NSFontNameAttribute,
                                          [[NSNumber numberWithFloat: pointSize]
                                                  stringValue],
                                          NSFontSizeAttribute, nil];

    return [[[self allocWithZone: NULL] initWithFontAttributes: attributes]
            autorelease];
}

- (NSDictionary *) fontAttributes {
    return _attributes;
}

- objectForKey: (NSString *) attributeKey {
    return [_attributes objectForKey: attributeKey];
}

- (CGFloat) pointSize {
    return [[_attributes objectForKey: NSFontSizeAttribute] floatValue];
}

- (NSAffineTransform *) matrix {
    return [_attributes objectForKey: NSFontMatrixAttribute];
}

// The PostScript name attribute when the descriptor has one, else its font name attribute: the name of the descriptor of an
// NSFont is its PostScript name. GUESS (not in the public documentation): the fallback. nil when it has neither (the
// property is optional).
- (NSString *) postscriptName {
    NSString *name = [_attributes objectForKey: (id) kCTFontPostScriptNameAttribute];
    return name != nil ? name : [_attributes objectForKey: NSFontNameAttribute];
}

- (NSFontSymbolicTraits) symbolicTraits {
    NSDictionary *fontTraits =
            [_attributes objectForKey: NSFontTraitsAttribute];
    return [[fontTraits objectForKey: NSFontSymbolicTrait] unsignedIntValue];
}

- (NSFontDescriptor *) fontDescriptorByAddingAttributes:
        (NSDictionary *) attributes
{
    NSMutableDictionary *copy =
            [NSMutableDictionary dictionaryWithDictionary: _attributes];

    [copy addEntriesFromDictionary: attributes];

    return [[self class] fontDescriptorWithFontAttributes: copy];
}

- (NSFontDescriptor *) fontDescriptorWithFace: (NSString *) face {
    NSMutableDictionary *copy =
            [NSMutableDictionary dictionaryWithDictionary: _attributes];

    [copy setObject: face forKey: NSFontFaceAttribute];

    return [[self class] fontDescriptorWithFontAttributes: copy];
}

- (NSFontDescriptor *) fontDescriptorWithFamily: (NSString *) family {
    NSMutableDictionary *copy =
            [NSMutableDictionary dictionaryWithDictionary: _attributes];

    [copy setObject: family forKey: NSFontFamilyAttribute];

    return [[self class] fontDescriptorWithFontAttributes: copy];
}

- (NSFontDescriptor *) fontDescriptorWithMatrix: (NSAffineTransform *) matrix {
    NSMutableDictionary *copy =
            [NSMutableDictionary dictionaryWithDictionary: _attributes];

    [copy setObject: matrix forKey: NSFontMatrixAttribute];

    return [[self class] fontDescriptorWithFontAttributes: copy];
}

- (NSFontDescriptor *) fontDescriptorWithSize: (CGFloat) pointSize {
    NSMutableDictionary *copy =
            [NSMutableDictionary dictionaryWithDictionary: _attributes];

    [copy setObject: [NSNumber numberWithFloat: pointSize]
             forKey: NSFontSizeAttribute];

    return [[self class] fontDescriptorWithFontAttributes: copy];
}

- (NSFontDescriptor *) fontDescriptorWithSymbolicTraits:
        (NSFontSymbolicTraits) traits
{
    NSMutableDictionary *copy =
            [NSMutableDictionary dictionaryWithDictionary: _attributes];

    NSMutableDictionary *traitsCopy = [NSMutableDictionary
            dictionaryWithDictionary:
                    [_attributes objectForKey: NSFontTraitsAttribute]];
    [traitsCopy setObject: [NSNumber numberWithUnsignedInt: traits]
                   forKey: NSFontSymbolicTrait];
    [copy setObject: traitsCopy forKey: NSFontTraitsAttribute];

    return [[self class] fontDescriptorWithFontAttributes: copy];
}

// Only system font descriptors and their design variants have designs;
// non-default designs map to fontconfig's CSS generic families.
- (NSFontDescriptor *) fontDescriptorWithDesign:
        (NSFontDescriptorSystemDesign) design
{
    NSString *systemFamily = [[NSFont systemFontOfSize: 0] familyName];
    if (systemFamily == nil) {
        // Defensive: -[NSFont familyName] falls back to the font name, so there is always a system family.
        reportNoDesign(design, @"there is no system font family");
        return nil;
    }
    NSDictionary *traits = [_attributes objectForKey: NSFontTraitsAttribute];
    if ([traits objectForKey: NSFontUIFontDesignTrait] == nil) {
        NSFont *font = [NSFont fontWithDescriptor: self size: [self pointSize]];
        if (![[font familyName] isEqualToString: systemFamily]) {
            reportNoDesign(design, @"designs apply only to the system font and this descriptor is another font");
            return nil;
        }
    }

    NSString *generic = nil;
    if ([design isEqualToString: NSFontDescriptorSystemDesignSerif]) {
        generic = @"serif";
    } else if ([design isEqualToString: NSFontDescriptorSystemDesignMonospaced]) {
        generic = @"monospace";
    } else if ([design isEqualToString: NSFontDescriptorSystemDesignRounded]) {
        generic = @"ui-rounded";
    } else if (![design isEqualToString: NSFontDescriptorSystemDesignDefault]) {
        reportNoDesign(design, @"not a system design");
        return nil;
    }

    NSString *family = systemFamily;
    if (generic != nil) {
        family = [[UIFAppKitClass(NSDisplay) currentDisplay] fontFamilyNameForGenericFamily: generic];
        if (family == nil) {
            reportNoDesign(design, [NSString stringWithFormat: @"no installed family answers the %@ generic family", generic]);
            return nil;
        }
    }

    NSMutableDictionary *attributes =
            [NSMutableDictionary dictionaryWithDictionary: _attributes];
    [attributes removeObjectsForKeys: @[
        NSFontNameAttribute, NSFontVisibleNameAttribute, NSFontFaceAttribute,
        NSFontFixedAdvanceAttribute
    ]];
    [attributes setObject: family forKey: NSFontFamilyAttribute];
    NSMutableDictionary *designTraits =
            [NSMutableDictionary dictionaryWithDictionary: traits];
    [designTraits setObject: design forKey: NSFontUIFontDesignTrait];
    [attributes setObject: designTraits forKey: NSFontTraitsAttribute];

    return [[self class] fontDescriptorWithFontAttributes: attributes];
}

- (NSArray *) matchingFontDescriptorsWithMandatoryKeys: (NSSet *) keys {
    NSUnimplementedMethod();
    return nil;
}

- (NSFontDescriptor *) matchingFontDescriptorWithMandatoryKeys: (NSSet *) keys {
    NSUnimplementedMethod();
    return nil;
}

@end
