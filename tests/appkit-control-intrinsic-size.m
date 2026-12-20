// A control's intrinsic size follows its content: a text field that gets its string after it was laid out is laid out again, and an
// image view asks for its image's size, or for none when it has no image (the cell's 10000 by 10000 is not a size to lay out by).
//
// Deletion probe: remove -[NSControl setStringValue:]'s -invalidateIntrinsicContentSize and the first check fails; remove
// -[NSImageView intrinsicContentSize] and the image view checks fail.
#import <AppKit/AppKit.h>
#import <Foundation/NSLayoutAnchor.h>
#include <math.h>
#include <stdio.h>

static int failures;
static void expectTrue(BOOL pass, const char *name) {
    fprintf(stderr, "%s %s\n", pass ? "PASS" : "FAIL", name);
    if (!pass) failures++;
}

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    NSView *root = [[[NSView alloc] initWithFrame:NSMakeRect(0, 0, 400, 100)] autorelease];
    NSTextField *label = [[[NSTextField alloc] initWithFrame:NSZeroRect] autorelease];
    [label setTranslatesAutoresizingMaskIntoConstraints:NO];
    [label setBezeled:NO]; [label setEditable:NO]; [label setDrawsBackground:NO];
    [root addSubview:label];
    [NSLayoutConstraint activateConstraints:@[
        [[label leadingAnchor] constraintEqualToAnchor:[root leadingAnchor]],
        [[label topAnchor] constraintEqualToAnchor:[root topAnchor]]]];
    [root layoutSubtreeIfNeeded];
    CGFloat emptyWidth = [label frame].size.width;
    [label setStringValue:@"A folder with a long name"];
    [root layoutSubtreeIfNeeded];
    expectTrue([label frame].size.width > emptyWidth + 40, "a text field laid out empty is laid out again when it gets its string");
    [label setFont:[NSFont systemFontOfSize:30]];
    CGFloat small = [label frame].size.width;
    [root layoutSubtreeIfNeeded];
    expectTrue([label frame].size.width > small, "and again when its font grows");

    NSImageView *empty = [[[NSImageView alloc] initWithFrame:NSZeroRect] autorelease];
    expectTrue([empty intrinsicContentSize].width == NSViewNoIntrinsicMetric && [empty intrinsicContentSize].height == NSViewNoIntrinsicMetric,
               "an image view without an image has no intrinsic size");
    NSImage *image = [[[NSImage alloc] initWithSize:NSMakeSize(22, 11)] autorelease];
    NSImageView *filled = [[[NSImageView alloc] initWithFrame:NSZeroRect] autorelease];
    [filled setImage:image];
    expectTrue([filled intrinsicContentSize].width == 22 && [filled intrinsicContentSize].height == 11, "an image view's intrinsic size is its image's");
    fprintf(stderr, "RESULT failures=%d\n", failures);
    [pool drain];
    return failures ? 1 : 0;
}
