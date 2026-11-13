#import <AppKit/AppKitExport.h>
#import <AppKit/NSFont.h>
#import <AppKit/NSFontDescriptor.h>
#import <CoreGraphics/CGBase.h>
#import <Foundation/NSObject.h>

NS_ASSUME_NONNULL_BEGIN

// The UIKit font classes that AppKit exports for UIKit-for-Mac clients. UIFont is an NSFont and UIFontDescriptor
// an NSFontDescriptor, so a UIFont works wherever AppKit takes an NSFont (an NSFontAttributeName run, text
// measuring and drawing) and answers from the same font set and metrics.

typedef uint32_t UIFontDescriptorSymbolicTraits;
enum {
    UIFontDescriptorTraitItalic = 1u << 0,
    UIFontDescriptorTraitBold = 1u << 1,
    UIFontDescriptorTraitExpanded = 1u << 5,
    UIFontDescriptorTraitCondensed = 1u << 6,
    UIFontDescriptorTraitMonoSpace = 1u << 10,
    UIFontDescriptorTraitVertical = 1u << 11,
    UIFontDescriptorTraitUIOptimized = 1u << 12,
    UIFontDescriptorTraitTightLeading = 1u << 15,
    UIFontDescriptorTraitLooseLeading = 1u << 16,
};

@interface UIFontDescriptor : NSFontDescriptor

@property(readonly, nullable) NSString *postscriptName;

@end

@interface UIFont : NSFont

+ (nullable UIFont *) fontWithName: (NSString *) fontName size: (CGFloat) fontSize;
+ (UIFont *) fontWithDescriptor: (NSFontDescriptor *) descriptor size: (CGFloat) pointSize;
+ (UIFont *) systemFontOfSize: (CGFloat) fontSize;
+ (UIFont *) systemFontOfSize: (CGFloat) fontSize weight: (CGFloat) weight;
+ (UIFont *) boldSystemFontOfSize: (CGFloat) fontSize;
+ (UIFont *) italicSystemFontOfSize: (CGFloat) fontSize;
+ (UIFont *) monospacedSystemFontOfSize: (CGFloat) fontSize weight: (CGFloat) weight;
+ (UIFont *) monospacedDigitSystemFontOfSize: (CGFloat) fontSize weight: (CGFloat) weight;
+ (NSArray<NSString *> *) familyNames;
+ (NSArray<NSString *> *) fontNamesForFamilyName: (NSString *) familyName;

@property(readonly) CGFloat lineHeight;

- (UIFont *) fontWithSize: (CGFloat) fontSize;
- (UIFontDescriptor *) fontDescriptor;

@end

NS_ASSUME_NONNULL_END
