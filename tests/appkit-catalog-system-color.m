/*
Guest test: a named colour of the System catalog decoded from a nib carries the value the nib was saved with (Notes' note list pane,
scroll view, clip view and table all hold controlBackgroundColor with a stored mid grey of 0.603, which painted the pane grey). A
System colour is identified by its name: it takes this display's value, not the stored one. Colours of other catalogs keep theirs.

Deletion probe: remove the 'else if System' branch in +[NSColor_catalog colorWithCatalogName:colorName:color:] and the first two checks fail.
*/
#import <AppKit/AppKit.h>
#include <stdio.h>
#include <math.h>

@interface NSObject (CatalogDecodeProbe)
+ (id)colorWithCatalogName:(NSString *)catalog colorName:(NSString *)name color:(NSColor *)color;
@end

static int failures;
static void expect(BOOL pass, const char *name) {
    fprintf(stderr, "%s %s\n", pass ? "PASS" : "FAIL", name);
    if (!pass) failures++;
}

static CGFloat whiteOf(NSColor *c) {
    return [[c colorUsingColorSpaceName:NSCalibratedWhiteColorSpace] whiteComponent];
}

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    Class catalog = NSClassFromString(@"NSColor_catalog");
    NSColor *stored = [NSColor colorWithCalibratedWhite:0.603 alpha:1.0];

    NSColor *decoded = [catalog colorWithCatalogName:@"System" colorName:@"controlBackgroundColor" color:stored];
    expect(fabs(whiteOf(decoded) - whiteOf([NSColor controlBackgroundColor])) < 0.01, "a decoded System colour takes the display's value");
    expect(whiteOf(decoded) > 0.9, "the decoded control background colour is light, not the stored grey");

    // A System name the display does not define: each decode keeps the value of its own nib.
    NSColor *u1 = [catalog colorWithCatalogName:@"System" colorName:@"darlingProbeUnregisteredColor" color:[NSColor colorWithCalibratedWhite:0.2 alpha:1.0]];
    NSColor *u2 = [catalog colorWithCatalogName:@"System" colorName:@"darlingProbeUnregisteredColor" color:[NSColor colorWithCalibratedWhite:0.8 alpha:1.0]];
    expect(fabs(whiteOf(u1) - 0.2) < 0.01 && fabs(whiteOf(u2) - 0.8) < 0.01, "an unregistered System name keeps the value of its own decode");

    NSColor *other = [catalog colorWithCatalogName:@"DarlingProbeCatalog" colorName:@"probe" color:stored];
    expect(fabs(whiteOf(other) - 0.603) < 0.01, "a colour of another catalog keeps its stored value");
    NSColor *otherAgain = [catalog colorWithCatalogName:@"DarlingProbeCatalog" colorName:@"probe" color:[NSColor colorWithCalibratedWhite:0.2 alpha:1.0]];
    expect(fabs(whiteOf(otherAgain) - 0.2) < 0.01, "so does the next one with a different stored value");

    fprintf(stderr, "RESULT failures=%d\n", failures);
    [pool drain];
    return failures ? 1 : 0;
}
