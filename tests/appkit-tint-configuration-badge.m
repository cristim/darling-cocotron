#import <AppKit/AppKit.h>
#include <stdio.h>

#define EXPECT(cond, msg) do { if (!(cond)) { printf("FAIL: %s\n", msg); return 1; } } while (0)

// The members are the ones Apple's documentation lists. What is not in the public documentation is marked GUESS:
// adaptsToUserAccentColor and equivalentContentTintColor for each configuration, the raw values of the badge types,
// the decimal stringValue of a count badge. Classes are resolved by name so that a build without them prints a FAIL
// line instead of failing to link.
// NSColor has no isEqual: here, so colors that went through a copy or an archive are compared by components.
static BOOL sameColor(NSColor *a, NSColor *b) {
    NSColor *x = [a colorUsingColorSpaceName: NSCalibratedRGBColorSpace], *y = [b colorUsingColorSpaceName: NSCalibratedRGBColorSpace];
    return x != nil && y != nil && [x redComponent] == [y redComponent] && [x greenComponent] == [y greenComponent] &&
           [x blueComponent] == [y blueComponent] && [x alphaComponent] == [y alphaComponent];
}

// An archive of a configuration whose kind is not one of the four: the only way to reach the decoder's validation.
@interface Forged : NSObject <NSCoding>
@end
@implementation Forged
- (void) encodeWithCoder: (NSCoder *) coder { [coder encodeInteger: 99 forKey: @"kind"]; }
- (id) initWithCoder: (NSCoder *) coder { return [super init]; }
@end

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    Class tint = NSClassFromString(@"NSTintConfiguration");
    Class badge = NSClassFromString(@"NSMenuItemBadge");
    EXPECT(tint != Nil, "NSTintConfiguration is a class");
    EXPECT(badge != Nil, "NSMenuItemBadge is a class");

    NSTintConfiguration *def = [tint defaultTintConfiguration], *mono = [tint monochromeTintConfiguration];
    EXPECT(def != nil && mono != nil && def != mono, "default and monochrome are two configurations");
    EXPECT(def == [tint defaultTintConfiguration] && mono == [tint monochromeTintConfiguration],
           "GUESS: the two shared configurations are singletons");
    EXPECT(def.baseTintColor == nil && mono.baseTintColor == nil, "default and monochrome have no base color");
    EXPECT(def.adaptsToUserAccentColor && !mono.adaptsToUserAccentColor,
           "GUESS: default adapts to the accent color, monochrome does not");
    EXPECT(def.equivalentContentTintColor == nil && mono.equivalentContentTintColor == nil,
           "GUESS: default and monochrome have no equivalent color");

    NSColor *red = [NSColor colorWithCalibratedRed: 1 green: 0 blue: 0 alpha: 1];
    NSTintConfiguration *preferred = [tint tintConfigurationWithPreferredColor: red];
    NSTintConfiguration *fixed = [tint tintConfigurationWithFixedColor: red];
    EXPECT([preferred.baseTintColor isEqual: red] && [fixed.baseTintColor isEqual: red], "the base color is the given color");
    EXPECT(preferred.adaptsToUserAccentColor && !fixed.adaptsToUserAccentColor,
           "GUESS: a preferred color adapts to the accent color, a fixed color does not");
    EXPECT([preferred.equivalentContentTintColor isEqual: red] && [fixed.equivalentContentTintColor isEqual: red],
           "GUESS: a color-based configuration's equivalent color is its base color");
    EXPECT([fixed copy] != nil && [[fixed copy] adaptsToUserAccentColor] == NO, "a copy keeps the configuration");

    NSData *data = [NSKeyedArchiver archivedDataWithRootObject: fixed];
    NSTintConfiguration *decoded = [NSKeyedUnarchiver unarchiveObjectWithData: data];
    EXPECT([decoded isKindOfClass: tint] && sameColor(decoded.baseTintColor, red) && !decoded.adaptsToUserAccentColor,
           "a fixed configuration survives an archive round trip");
    decoded = [NSKeyedUnarchiver unarchiveObjectWithData: [NSKeyedArchiver archivedDataWithRootObject: preferred]];
    EXPECT(sameColor(decoded.baseTintColor, red) && decoded.adaptsToUserAccentColor, "a preferred configuration survives an archive round trip");
    decoded = [NSKeyedUnarchiver unarchiveObjectWithData: [NSKeyedArchiver archivedDataWithRootObject: mono]];
    EXPECT(decoded != nil && decoded.baseTintColor == nil && !decoded.adaptsToUserAccentColor, "monochrome survives an archive round trip");
    decoded = [NSKeyedUnarchiver unarchiveObjectWithData: [NSKeyedArchiver archivedDataWithRootObject: def]];
    EXPECT(decoded != nil && decoded.baseTintColor == nil && decoded.adaptsToUserAccentColor, "default survives an archive round trip");
    NSKeyedArchiver *forger = [[NSKeyedArchiver alloc] initForWritingWithMutableData: [NSMutableData data]];
    [forger setClassName: @"NSTintConfiguration" forClass: [Forged class]];
    [forger encodeObject: [[Forged alloc] init] forKey: @"root"];
    [forger finishEncoding];
    NSKeyedUnarchiver *reader = [[NSKeyedUnarchiver alloc] initForReadingWithData: [forger encodedData]];
    EXPECT([reader decodeObjectForKey: @"root"] == nil, "GUESS: a configuration archive with an unknown kind decodes to nil");

    NSMenuItemBadge *updates = [badge updatesWithCount: 3], *alerts = [badge alertsWithCount: 12];
    NSMenuItemBadge *newItems = [badge newItemsWithCount: 0], *plain = [[badge alloc] initWithCount: 7];
    EXPECT(updates.itemCount == 3 && alerts.itemCount == 12 && newItems.itemCount == 0, "item counts");
    EXPECT(updates.type == NSMenuItemBadgeTypeUpdates && alerts.type == NSMenuItemBadgeTypeAlerts &&
           newItems.type == NSMenuItemBadgeTypeNewItems, "factory types");
    EXPECT(NSMenuItemBadgeTypeNone == 0 && NSMenuItemBadgeTypeAlerts == 1 && NSMenuItemBadgeTypeNewItems == 2 &&
           NSMenuItemBadgeTypeUpdates == 3, "GUESS: raw values none 0, alerts 1, newItems 2, updates 3");
    EXPECT([plain.stringValue isEqual: @""], "initWithCount: makes a badge with a count and an empty string (documented)");
    EXPECT([alerts.stringValue isEqual: @""] && [updates.stringValue isEqual: @""] && [newItems.stringValue isEqual: @""],
           "GUESS: the predefined strings are unknown, so a typed badge's stringValue is empty, never the bare count");
    EXPECT(plain.itemCount == 7 && plain.type == NSMenuItemBadgeTypeNone, "GUESS: a count badge without a type has type none");
    NSMenuItemBadge *text = [[badge alloc] initWithString: @"New"];
    EXPECT([text.stringValue isEqual: @"New"] && text.itemCount == 0 && text.type == NSMenuItemBadgeTypeNone,
           "GUESS: a string badge keeps its string, has no count and type none");
    NSMenuItemBadge *explicit = [[badge alloc] initWithCount: 5 type: NSMenuItemBadgeTypeAlerts];
    EXPECT(explicit.itemCount == 5 && explicit.type == NSMenuItemBadgeTypeAlerts, "initWithCount:type:");

    [pool drain];
    printf("PASS: NSTintConfiguration, NSMenuItemBadge\n");
    return 0;
}
