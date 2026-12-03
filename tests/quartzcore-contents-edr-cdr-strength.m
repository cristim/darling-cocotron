#import <QuartzCore/QuartzCore.h>
#include <stdio.h>

// QUIRK test (inference tier): CALayer's private contentsEDRStrength and contentsCDRStrength read back as set, 0 until then.
#define CHECK(c) do { if (!(c)) { printf("FAIL line %d: %s\n", __LINE__, #c); failures++; } } while (0)

@interface CALayer (Private)
@property CGFloat contentsEDRStrength, contentsCDRStrength;
@end

int main(void) {
    int failures = 0;
    @autoreleasepool {
        CALayer *layer = [CALayer layer];
        CHECK(layer.contentsEDRStrength == 0 && layer.contentsCDRStrength == 0);
        layer.contentsEDRStrength = 1.5; layer.contentsCDRStrength = 0.25;
        CHECK(layer.contentsEDRStrength == 1.5 && layer.contentsCDRStrength == 0.25);
        layer.contentsEDRStrength = 0;
        CHECK(layer.contentsEDRStrength == 0 && layer.contentsCDRStrength == 0.25);
    }
    if (failures == 0) printf("PASS: CALayer EDR and CDR strength\n");
    return failures ? 1 : 0;
}
