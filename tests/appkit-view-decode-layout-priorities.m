/*
Guest test: a view decoded from a keyed archive (a nib) takes its content hugging and compression resistance priorities from the
archive. The keys NSHuggingPriority and NSAntiCompressionPriority, each holding a string "{horizontal, vertical}", are the names the
nib archive of an application uses (seen at run time); before this every decoded view had the defaults (250 and 750), and a row of
labels whose nib sets different priorities was left with ambiguous widths. A view without the keys keeps the defaults, and a component that is not in (0, 1000] is ignored.

Deletion probe: remove the two decodes in -[NSView initWithCoder:] and the priority checks fail.
*/
#import <AppKit/AppKit.h>
#include <stdio.h>

static int failures;
static void expect(BOOL pass, const char *name) {
    fprintf(stderr, "%s %s\n", pass ? "PASS" : "FAIL", name);
    if (!pass) failures++;
}

// Writes the keys a nib archive holds for a view; plain -[NSView encodeWithCoder:] does not.
@interface PriorityView : NSView { @public NSString *hugging; NSString *compression; } @end
@implementation PriorityView
- (void)encodeWithCoder:(NSCoder *)coder {
    [super encodeWithCoder:coder];
    if (hugging) [coder encodeObject:hugging forKey:@"NSHuggingPriority"];
    if (compression) [coder encodeObject:compression forKey:@"NSAntiCompressionPriority"];
}
@end

static NSView *roundTrip(NSString *hugging, NSString *compression) {
    PriorityView *view = [[[PriorityView alloc] initWithFrame:NSMakeRect(0, 0, 40, 20)] autorelease];
    view->hugging = hugging;
    view->compression = compression;
    NSData *data = [NSKeyedArchiver archivedDataWithRootObject:view];
    return [NSKeyedUnarchiver unarchiveObjectWithData:data];
}

static NSLayoutPriority hug(NSView *v, NSLayoutConstraintOrientation o) { return [v contentHuggingPriorityForOrientation:o]; }
static NSLayoutPriority resist(NSView *v, NSLayoutConstraintOrientation o) { return [v contentCompressionResistancePriorityForOrientation:o]; }

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];

    const NSLayoutConstraintOrientation H = NSLayoutConstraintOrientationHorizontal, V = NSLayoutConstraintOrientationVertical;
    NSView *decoded = roundTrip(@"{1000, 251}", @"{300, 999}");
    expect(decoded != nil, "the archive decodes");
    expect(hug(decoded, H) == 1000, "horizontal hugging comes from the archive");
    expect(hug(decoded, V) == 251, "vertical hugging comes from the archive");
    expect(resist(decoded, H) == 300, "horizontal compression resistance comes from the archive");
    expect(resist(decoded, V) == 999, "vertical compression resistance comes from the archive");

    NSView *plain = roundTrip(nil, nil);
    expect(hug(plain, H) == 250 && hug(plain, V) == 250, "without the keys hugging stays at the default");
    expect(resist(plain, H) == 750 && resist(plain, V) == 750, "without the keys compression resistance stays at the default");

    // Each component must be a priority, (0, 1000]; one that is not keeps its default and does not spoil the other.
    NSView *zero = roundTrip(@"{900, 0}", @"{750, 0}");
    expect(hug(zero, H) == 900 && hug(zero, V) == 250, "a zero vertical hugging is ignored, the horizontal one is kept");
    expect(resist(zero, H) == 750 && resist(zero, V) == 750, "a zero vertical resistance is ignored");
    NSView *negative = roundTrip(@"{-5, 600}", @"{600, -1}");
    expect(hug(negative, H) == 250 && hug(negative, V) == 600, "a negative horizontal hugging is ignored, the vertical one is kept");
    expect(resist(negative, H) == 600 && resist(negative, V) == 750, "a negative vertical resistance is ignored");
    NSView *large = roundTrip(@"{2000, 500}", @"{1001, 1000}");
    expect(hug(large, H) == 250 && hug(large, V) == 500, "a component above 1000 is ignored");
    expect(resist(large, H) == 750 && resist(large, V) == 1000, "1000 itself is a valid priority");
    NSView *short_ = roundTrip(@"{250}", @"{400}");
    expect(hug(short_, V) == 250 && resist(short_, V) == 750, "a pair with one number leaves the vertical priority at its default");
    NSView *garbage = roundTrip(@"nonsense", @"");
    expect(hug(garbage, H) == 250 && resist(garbage, H) == 750, "text that is not a pair leaves the defaults");

    fprintf(stderr, "RESULT failures=%d\n", failures);
    [pool drain];
    return failures ? 1 : 0;
}
