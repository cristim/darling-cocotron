#import <AppKit/AppKit.h>
#include <stdio.h>

// NSTintConfiguration (macOS 11): the two shared configurations, the preferred and fixed color constructors and
// the properties the header documents. QUIRK (inference): the equivalent color of the default and monochrome
// configurations is nil, the others answer their base color; the archive round trips.
#define CHECK(c) do { if (!(c)) { printf("FAIL line %d: %s\n", __LINE__, #c); failures++; } } while (0)

int main(void) {
    int failures = 0;
    @autoreleasepool {
        NSTintConfiguration *standard = NSTintConfiguration.defaultTintConfiguration;
        NSTintConfiguration *mono = NSTintConfiguration.monochromeTintConfiguration;
        CHECK(standard != nil && mono != nil && standard != mono);
        CHECK(standard == NSTintConfiguration.defaultTintConfiguration && mono == NSTintConfiguration.monochromeTintConfiguration);
        CHECK(standard.baseTintColor == nil && mono.baseTintColor == nil);
        CHECK(standard.equivalentContentTintColor == nil && mono.equivalentContentTintColor == nil);
        CHECK(standard.adaptsToUserAccentColor && !mono.adaptsToUserAccentColor);

        NSColor *orange = [NSColor colorWithSRGBRed:1 green:0.5 blue:0 alpha:1];
        NSTintConfiguration *preferred = [NSTintConfiguration tintConfigurationWithPreferredColor:orange];
        NSTintConfiguration *fixed = [NSTintConfiguration tintConfigurationWithFixedColor:orange];
        CHECK([preferred.baseTintColor isEqual:orange] && [fixed.baseTintColor isEqual:orange]);
        CHECK([preferred.equivalentContentTintColor isEqual:orange] && [fixed.equivalentContentTintColor isEqual:orange]);
        CHECK(preferred.adaptsToUserAccentColor && !fixed.adaptsToUserAccentColor);
        CHECK(![preferred isEqual:fixed] && [fixed isEqual:[NSTintConfiguration tintConfigurationWithFixedColor:orange]]);
        CHECK([fixed copy] == fixed);
        CHECK([NSTintConfiguration supportsSecureCoding]);

        NSData *data = [NSKeyedArchiver archivedDataWithRootObject:fixed requiringSecureCoding:YES error:NULL];
        NSTintConfiguration *decoded = [NSKeyedUnarchiver unarchivedObjectOfClass:[NSTintConfiguration class] fromData:data error:NULL];
        CHECK(decoded != nil && [decoded isEqual:fixed] && !decoded.adaptsToUserAccentColor);
        data = [NSKeyedArchiver archivedDataWithRootObject:mono requiringSecureCoding:YES error:NULL];
        decoded = [NSKeyedUnarchiver unarchivedObjectOfClass:[NSTintConfiguration class] fromData:data error:NULL];
        CHECK(decoded != nil && decoded.baseTintColor == nil && !decoded.adaptsToUserAccentColor);
    }
    if (failures == 0) printf("PASS: NSTintConfiguration\n");
    return failures ? 1 : 0;
}
