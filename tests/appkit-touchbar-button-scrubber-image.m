#import <AppKit/AppKit.h>
#include <stdio.h>

#define EXPECT(cond, msg) do { if (!(cond)) { printf("FAIL: %s\n", msg); return 1; } } while (0)

// The members are the ones Apple's documentation lists. What is not in the public documentation is marked GUESS:
// the Objective-C factory spellings of the Swift initializers, the defaults, and the forwarding of the image view.
// Classes are resolved by name so that a build without them prints a FAIL line instead of failing to link.
int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    Class button = NSClassFromString(@"NSButtonTouchBarItem"), imageItem = NSClassFromString(@"NSScrubberImageItemView");
    Class attributes = NSClassFromString(@"NSScrubberLayoutAttributes");
    EXPECT(button != Nil && imageItem != Nil && attributes != Nil, "the three classes exist");
    EXPECT([button isSubclassOfClass: [NSTouchBarItem class]] && [imageItem isSubclassOfClass: [NSScrubberItemView class]],
           "superclasses: NSTouchBarItem, NSScrubberItemView");

    id target = [[NSObject new] autorelease];
    NSImage *image = [[[NSImage alloc] initWithSize: NSMakeSize(4, 4)] autorelease];
    NSColor *red = [NSColor colorWithCalibratedRed: 1 green: 0 blue: 0 alpha: 1];
    NSButtonTouchBarItem *item = [button buttonTouchBarItemWithIdentifier: @"id.a" title: @"Go" image: image target: target action: @selector(description)];
    EXPECT([item.identifier isEqual: @"id.a"] && [item.title isEqual: @"Go"] && item.image == image && item.target == target &&
           item.action == @selector(description), "GUESS: the factory stores identifier, title, image, target, action");
    NSButtonTouchBarItem *titleOnly = [button buttonTouchBarItemWithIdentifier: @"id.b" title: @"T" target: nil action: NULL];
    NSButtonTouchBarItem *imageOnly = [button buttonTouchBarItemWithIdentifier: @"id.c" image: image target: nil action: NULL];
    EXPECT(titleOnly.image == nil && [titleOnly.title isEqual: @"T"], "GUESS: title-only factory");
    EXPECT(imageOnly.image == image && [imageOnly.title isEqual: @""], "GUESS: image-only factory has an empty title");
    EXPECT(item.enabled && item.bezelColor == nil && [item.customizationLabel isEqual: @""],
           "GUESS: a new item is enabled with no bezel color and an empty customization label");
    item.enabled = NO;
    item.bezelColor = red;
    item.customizationLabel = @"Label";
    item.title = nil;
    EXPECT(!item.enabled && [item.bezelColor isEqual: red] && [item.customizationLabel isEqual: @"Label"] &&
           [item.title isEqual: @""], "the properties are stored; GUESS: a nil title becomes empty");

    NSScrubberImageItemView *view = [[imageItem alloc] initWithFrame: NSMakeRect(0, 0, 30, 20)];
    EXPECT(view.imageView != nil && [view.imageView superview] == view && NSEqualRects([view.imageView frame], [view bounds]),
           "GUESS: the image view is a subview filling the item view");
    view.image = image;
    view.imageAlignment = NSImageAlignTopLeft;
    EXPECT(view.image == image && view.imageView.image == image && view.imageAlignment == NSImageAlignTopLeft &&
           view.imageView.imageAlignment == NSImageAlignTopLeft, "GUESS: image and imageAlignment forward to the image view");

    NSScrubberLayoutAttributes *layout = [attributes layoutAttributesForItemAtIndex: 3];
    EXPECT(layout.itemIndex == 3 && layout.alpha == 1 && NSEqualRects(layout.frame, NSZeroRect),
           "GUESS: a new attributes object has a zero frame and alpha 1");
    layout.frame = NSMakeRect(1, 2, 3, 4);
    layout.alpha = 0.5;
    NSScrubberLayoutAttributes *copy = [layout copy];
    EXPECT(copy != layout && copy.itemIndex == 3 && copy.alpha == 0.5 && NSEqualRects(copy.frame, NSMakeRect(1, 2, 3, 4)),
           "copying keeps the index, frame and alpha");
    EXPECT([copy isEqual: layout] && [copy hash] == [layout hash], "a copy is equal to the original and hashes the same");
    NSScrubberLayoutAttributes *other = [copy copy];
    ((NSScrubberLayoutAttributes *) other).alpha = 0.25;
    EXPECT(![other isEqual: layout], "attributes that differ in alpha are not equal");
    other.alpha = 0.5;
    other.itemIndex = 4;
    EXPECT(![other isEqual: layout], "attributes that differ in item index are not equal");
    other.itemIndex = 3;
    other.frame = NSMakeRect(1, 2, 3, 5);
    EXPECT(![other isEqual: layout], "attributes that differ in frame are not equal");

    [pool drain];
    printf("PASS: NSButtonTouchBarItem, NSScrubberImageItemView, NSScrubberLayoutAttributes\n");
    return 0;
}
