/*
 * Copyright (C) 2026 Darling Developers
 */
#import <objc/runtime.h>
#import "NSAssetCatalog.h"
#import <AppKit/NSAppearance.h>
#import <AppKit/NSColor.h>
#import <AppKit/NSColor_catalog.h>
#import <AppKit/NSColorSpace.h>

@interface NSColor (NSAssetCatalog)
+ (NSColor *) _colorNamedInAssetCatalog: (NSString *) name bundle: (NSBundle *) bundle;
@end

static NSColor *colorFromCatalogValue(NSAssetCatalogColor *value) {
    double *c = value->components;

    switch (value->colorSpace) {
    case NSAssetCatalogColorSpaceDisplayP3:
        return [NSColor colorWithDisplayP3Red: c[0] green: c[1] blue: c[2] alpha: c[3]];
    case NSAssetCatalogColorSpaceGrayGamma22:
        // Calibrated spaces: AppKit's color conversions don't handle the space +colorWithSRGBRed: tags colors with.
        return [NSColor colorWithCalibratedWhite: c[0] alpha: c[1]];
    default:
        return [NSColor colorWithCalibratedRed: c[0] green: c[1] blue: c[2] alpha: c[3]];
    }
}

static char placeholderColorKey;

@implementation NSColor (NSAssetCatalog)

- (BOOL) _isPlaceholderColor {
    return objc_getAssociatedObject(self, &placeholderColorKey) != nil;
}


// A color with one stored value is a catalog color of the bundle; one with default and dark values follows
// the appearance it is used with.
+ (NSColor *) _colorNamedInAssetCatalog: (NSString *) name bundle: (NSBundle *) bundle {
    NSArray *values = [[NSAssetCatalog catalogForBundle: bundle] colorsNamed: name];
    if ([values count] == 0) {
        if (![[NSAssetCatalog catalogForBundle: bundle] _listsName: name])
            return nil;
        // QUIRK: a name the catalog lists but of which this reader finds no readable color gives a flagged
        // neutral grey (white 0.5) instead of nil, so callers that treat nil as a missing asset can go on. Not
        // documented. Evidence: inference (weakest tier), an application launched under Darling aborted on a
        // nil color for a listed name whose renditions the reader does not index; that macOS never answers nil
        // for it is not observed. Set DARLING_LOG_IMAGE_PLACEHOLDER to log. Test: appkit-catalog-placeholder-color.m
        if (getenv("DARLING_LOG_IMAGE_PLACEHOLDER") != NULL)
            NSLog(@"NSColor: '%@' is listed but has no readable color, returning a grey placeholder", name);
        NSColor *grey = [NSColor colorWithCalibratedWhite: 0.5 alpha: 1];
        objc_setAssociatedObject(grey, &placeholderColorKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return grey;
    }

    NSColor *normal = colorFromCatalogValue([values objectAtIndex: 0]);
    if ([values count] > 1) {
        NSColor *dark = colorFromCatalogValue([values objectAtIndex: 1]);
        return [NSColor colorWithName: name
                      dynamicProvider: ^NSColor *(NSAppearance *appearance) {
                          NSAppearanceName best = [appearance bestMatchFromAppearancesWithNames:
                                  [NSArray arrayWithObjects: NSAppearanceNameAqua, NSAppearanceNameDarkAqua, nil]];
                          return [best isEqualToString: NSAppearanceNameDarkAqua] ? dark : normal;
                      }];
    }

    NSString *identifier = [(bundle ? bundle : [NSBundle mainBundle]) bundleIdentifier];
    NSString *catalogName = [@"$assets-" stringByAppendingString: identifier ? identifier : @""];
    return [NSColor_catalog colorWithCatalogName: catalogName colorName: name color: normal];
}

@end
