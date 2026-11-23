// An image view that gets its image as its object value (a "value" binding sets the object value) draws that image, so it
// also lays out by that image's size: Notes' folder rows have an image view with a width constraint and no height constraint,
// and with no intrinsic height it was laid out 0 points high and drew nothing.
//
// Deletion probe: make -[NSImageView intrinsicContentSize] read [_cell image] again and the object value and binding checks fail.
#import <AppKit/AppKit.h>
#import <Foundation/NSLayoutAnchor.h>
#include <stdio.h>

static int failures;
static void expectTrue(BOOL pass, const char *name) {
    fprintf(stderr, "%s %s\n", pass ? "PASS" : "FAIL", name);
    if (!pass) failures++;
}

@interface IconHolder : NSObject {
    NSImage *_icon;
}
@property (retain) NSImage *icon;
@end
@implementation IconHolder
@synthesize icon = _icon;
@end

// A folder row: an image view 22 points wide, leading edge on the row, first baseline on its label's, the label centered.
static NSImageView *makeRow(NSView *root) {
    NSImageView *icon = [[[NSImageView alloc] initWithFrame: NSZeroRect] autorelease];
    NSTextField *label = [[[NSTextField alloc] initWithFrame: NSZeroRect] autorelease];
    [label setBezeled: NO];
    [label setEditable: NO];
    [label setDrawsBackground: NO];
    [label setStringValue: @"Notes"];
    for (NSView *view in @[icon, label]) {
        [view setTranslatesAutoresizingMaskIntoConstraints: NO];
        [root addSubview: view];
    }
    [NSLayoutConstraint activateConstraints: @[
        [[icon widthAnchor] constraintEqualToConstant: 22],
        [[icon leadingAnchor] constraintEqualToAnchor: [root leadingAnchor]],
        [[icon firstBaselineAnchor] constraintEqualToAnchor: [label firstBaselineAnchor]],
        [[label centerYAnchor] constraintEqualToAnchor: [root centerYAnchor]],
        [[label leadingAnchor] constraintEqualToAnchor: [icon trailingAnchor] constant: 5]]];
    return icon;
}

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    NSApplicationLoad();
    NSImage *image = [[[NSImage alloc] initWithSize: NSMakeSize(16, 14)] autorelease];

    NSImageView *empty = [[[NSImageView alloc] initWithFrame: NSZeroRect] autorelease];
    expectTrue([empty intrinsicContentSize].height == NSViewNoIntrinsicMetric, "no image, no intrinsic size");

    NSImageView *byImage = [[[NSImageView alloc] initWithFrame: NSZeroRect] autorelease];
    [byImage setImage: image];
    expectTrue([byImage intrinsicContentSize].width == 16 && [byImage intrinsicContentSize].height == 14, "the image's size");

    NSImageView *byValue = [[[NSImageView alloc] initWithFrame: NSZeroRect] autorelease];
    [byValue setObjectValue: image];
    expectTrue([byValue intrinsicContentSize].width == 16 && [byValue intrinsicContentSize].height == 14, "an image object value's size");

    NSView *root = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 200, 30)] autorelease];
    NSImageView *icon = makeRow(root);
    [root layoutSubtreeIfNeeded];
    expectTrue([icon frame].size.width == 22 && [icon frame].size.height == 0, "a row laid out with no image: the icon is 22 wide and 0 high");
    [icon setObjectValue: image];
    [root layoutSubtreeIfNeeded];
    expectTrue([icon frame].size.height == 14, "the icon is laid out again at its image's height once it has one");

    NSView *bound = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 200, 30)] autorelease];
    NSImageView *boundIcon = makeRow(bound);
    IconHolder *holder = [[[IconHolder alloc] init] autorelease];
    [boundIcon bind: @"value" toObject: holder withKeyPath: @"icon" options: nil];
    [holder setIcon: image];
    [bound layoutSubtreeIfNeeded];
    expectTrue([boundIcon objectValue] == image || [[boundIcon objectValue] isKindOfClass: [NSImage class]], "the value binding sets the image as the object value");
    expectTrue([boundIcon frame].size.width == 22 && [boundIcon frame].size.height == 14, "a bound icon takes its image's height");

    fprintf(stderr, "RESULT failures=%d\n", failures);
    [pool drain];
    return failures ? 1 : 0;
}
