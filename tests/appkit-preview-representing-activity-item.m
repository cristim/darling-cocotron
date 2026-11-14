#import <AppKit/AppKit.h>
#import <objc/runtime.h>
#include <stdio.h>

#define EXPECT(cond, msg) do { if (!(cond)) { printf("FAIL: %s\n", msg); return 1; } } while (0)

// The members are the ones Apple's documentation lists for NSPreviewRepresentingActivityItem and
// NSPreviewRepresentableActivityItem. What is not in the public documentation is marked GUESS: how an image becomes a
// provider, that this tree's Foundation (an NSItemProvider without -initWithObject:) makes the image form raise when a
// provider is read, and the exception names. Classes are resolved by name so that a build without them prints a FAIL
// line instead of failing to link.
static NSString *raisedName(void (^block)(void)) {
    @try {
        block();
    } @catch (NSException *exception) {
        return [exception name];
    }
    return nil;
}

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    Class cls = NSClassFromString(@"NSPreviewRepresentingActivityItem");
    Protocol *proto = NSProtocolFromString(@"NSPreviewRepresentableActivityItem");
    EXPECT(cls != Nil && proto != NULL, "NSPreviewRepresentingActivityItem and NSPreviewRepresentableActivityItem exist");
    EXPECT(class_conformsToProtocol(cls, proto), "the class adopts the protocol");
    EXPECT(protocol_getMethodDescription(proto, @selector(item), YES, YES).name != NULL, "item is a required protocol property");
    EXPECT(protocol_getMethodDescription(proto, @selector(title), NO, YES).name != NULL &&
           protocol_getMethodDescription(proto, @selector(imageProvider), NO, YES).name != NULL &&
           protocol_getMethodDescription(proto, @selector(iconProvider), NO, YES).name != NULL,
           "title, imageProvider and iconProvider are optional protocol properties");

    // The designated initialiser keeps what it is given.
    NSItemProvider *imageProvider = [[[NSItemProvider alloc] init] autorelease];
    NSItemProvider *iconProvider = [[[NSItemProvider alloc] init] autorelease];
    NSMutableString *title = [NSMutableString stringWithString: @"Note"];
    id payload = @"payload";
    id<NSPreviewRepresentableActivityItem> byProviders =
        [[[cls alloc] initWithItem: payload title: title imageProvider: imageProvider iconProvider: iconProvider] autorelease];
    EXPECT(byProviders.item == payload, "the item is kept");
    [title setString: @"changed"];
    EXPECT([byProviders.title isEqual: @"Note"], "the title is copied");
    EXPECT(byProviders.imageProvider == imageProvider, "the image provider is kept");
    EXPECT(byProviders.iconProvider == iconProvider, "the icon provider is kept, not swapped with the image provider");

    id<NSPreviewRepresentableActivityItem> bare = [[[cls alloc] initWithItem: payload title: nil imageProvider: nil iconProvider: nil] autorelease];
    EXPECT(bare.item == payload && bare.title == nil && bare.imageProvider == nil && bare.iconProvider == nil,
           "title and both providers may be nil");

    // The item is required.
    EXPECT([raisedName(^{ [[cls alloc] initWithItem: nil title: @"t" imageProvider: nil iconProvider: nil]; })
               isEqual: NSInvalidArgumentException],
           "GUESS: a nil item raises NSInvalidArgumentException (providers form)");
    EXPECT([raisedName(^{ [[cls alloc] initWithItem: nil title: @"t" image: nil icon: nil]; })
               isEqual: NSInvalidArgumentException],
           "GUESS: a nil item raises NSInvalidArgumentException (image form)");

    // The image form.
    id<NSPreviewRepresentableActivityItem> noImages = [[[cls alloc] initWithItem: payload title: @"Note" image: nil icon: nil] autorelease];
    EXPECT(noImages.item == payload && [noImages.title isEqual: @"Note"], "the image form keeps the item and the title");
    EXPECT(noImages.imageProvider == nil && noImages.iconProvider == nil, "a nil image and a nil icon give nil providers");

    NSImage *image = [[[NSImage alloc] initWithSize: NSMakeSize(4, 4)] autorelease];
    NSImage *icon = [[[NSImage alloc] initWithSize: NSMakeSize(2, 2)] autorelease];
    id<NSPreviewRepresentableActivityItem> withImages = [[[cls alloc] initWithItem: payload title: @"Note" image: image icon: icon] autorelease];
    EXPECT(withImages.item == payload, "building the item from images never raises");
    if ([NSItemProvider instancesRespondToSelector: NSSelectorFromString(@"initWithObject:")]) {
        EXPECT(withImages.imageProvider != nil && withImages.imageProvider == withImages.imageProvider,
               "GUESS: an image becomes a provider, the same one on every read");
        EXPECT(withImages.iconProvider != nil && withImages.iconProvider != withImages.imageProvider,
               "GUESS: an icon becomes its own provider");
    } else {
        EXPECT([raisedName(^{ (void) withImages.imageProvider; }) isEqual: NSInternalInconsistencyException],
               "GUESS: reading the image provider raises where NSItemProvider has no -initWithObject:");
        EXPECT([raisedName(^{ (void) withImages.iconProvider; }) isEqual: NSInternalInconsistencyException],
               "GUESS: reading the icon provider raises where NSItemProvider has no -initWithObject:");
    }
    id<NSPreviewRepresentableActivityItem> iconOnly = [[[cls alloc] initWithItem: payload title: nil image: nil icon: icon] autorelease];
    EXPECT(iconOnly.imageProvider == nil, "only a non-nil image makes the image provider");

    // The share picker accepts these items (it stores them; the picker here shows no preview).
    NSSharingServicePicker *picker = [[[NSSharingServicePicker alloc] initWithItems: [NSArray arrayWithObjects: byProviders, nil]] autorelease];
    EXPECT(picker != nil, "NSSharingServicePicker takes an activity item");

    [pool drain];
    printf("PASS: NSPreviewRepresentingActivityItem\n");
    return 0;
}
