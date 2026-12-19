// CALayer private SwiftUI SPI shadowPathIsBounds: default, set/get with BOOL normalization, KVC,
// and NSSecureCoding round-trip. Marker: QC_SHADOWPATHISBOUNDS_PASS
// Build: clang -fno-objc-arc -framework QuartzCore -framework Foundation quartzcore-shadowpathisbounds.m
#import <Foundation/Foundation.h>
#import <QuartzCore/QuartzCore.h>
#include <stdio.h>

@interface CALayer (ShadowPathIsBoundsSPI)
@property BOOL shadowPathIsBounds;
@end

static int failures;
#define CHECK(c) do { \
    if (!(c)) { fprintf(stderr, "FAIL line %d: %s\n", __LINE__, #c); failures++; } \
} while (0)

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    CALayer *layer = [CALayer layer];

    CHECK([layer respondsToSelector: @selector(shadowPathIsBounds)]);
    CHECK([layer respondsToSelector: @selector(setShadowPathIsBounds:)]);
    if (failures) { printf("QC_SHADOWPATHISBOUNDS_FAIL\n"); return 1; }

    CHECK([layer shadowPathIsBounds] == NO);
    CHECK([[CALayer defaultValueForKey: @"shadowPathIsBounds"] isEqual: @NO]);

    [layer setShadowPathIsBounds: (BOOL)2];
    CHECK([layer shadowPathIsBounds] == YES);
    CHECK([[layer valueForKey: @"shadowPathIsBounds"] isEqual: @YES]);
    [layer setShadowPathIsBounds: NO];
    CHECK([layer shadowPathIsBounds] == NO);
    [layer setValue: @YES forKey: @"shadowPathIsBounds"];
    CHECK([layer shadowPathIsBounds] == YES);

    NSError *error = nil;
    NSData *data = [NSKeyedArchiver archivedDataWithRootObject: layer requiringSecureCoding: YES error: &error];
    CHECK(data != nil && error == nil);
    CALayer *dec = data ? [NSKeyedUnarchiver unarchivedObjectOfClass: [CALayer class] fromData: data error: &error] : nil;
    CHECK(dec != nil && [dec shadowPathIsBounds] == YES);

    [layer setShadowPathIsBounds: NO];
    data = [NSKeyedArchiver archivedDataWithRootObject: layer requiringSecureCoding: YES error: &error];
    dec = data ? [NSKeyedUnarchiver unarchivedObjectOfClass: [CALayer class] fromData: data error: &error] : nil;
    CHECK(dec != nil && [dec shadowPathIsBounds] == NO);

    [pool drain];
    if (failures) { printf("QC_SHADOWPATHISBOUNDS_FAIL\n"); return 1; }
    printf("QC_SHADOWPATHISBOUNDS_PASS\n");
    return 0;
}
