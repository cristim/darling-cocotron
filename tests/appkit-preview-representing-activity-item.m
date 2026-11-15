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

// Reads a provider property inside @try so that a raise is a name, never a crash.
static char wrappedKey;
static NSString *readProvider(id item, SEL getter, id *out) {
    *out = nil;
    @try {
        *out = [item performSelector: getter];
    } @catch (NSException *exception) {
        return [exception name];
    }
    return nil;
}

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    SEL initWithObject = NSSelectorFromString(@"initWithObject:");
    Class cls = NSClassFromString(@"NSPreviewRepresentingActivityItem");
    Protocol *proto = NSProtocolFromString(@"NSPreviewRepresentableActivityItem");
    EXPECT(cls != Nil && proto != NULL, "NSPreviewRepresentingActivityItem and NSPreviewRepresentableActivityItem exist");
    EXPECT(class_conformsToProtocol(cls, proto), "the class adopts the protocol");
    EXPECT(protocol_getMethodDescription(proto, @selector(item), YES, YES).name != NULL, "item is a required protocol property");
    EXPECT(protocol_getMethodDescription(proto, @selector(title), NO, YES).name != NULL &&
           protocol_getMethodDescription(proto, @selector(imageProvider), NO, YES).name != NULL &&
           protocol_getMethodDescription(proto, @selector(iconProvider), NO, YES).name != NULL,
           "title, imageProvider and iconProvider are optional protocol properties");

    // The designated initialiser keeps what it is given, and keeps it alive.
    NSItemProvider *imageProvider = [[NSItemProvider alloc] init];
    NSItemProvider *iconProvider = [[NSItemProvider alloc] init];
    NSMutableString *title = [NSMutableString stringWithString: @"Note"];
    id payload = [[NSObject alloc] init];
    id<NSPreviewRepresentableActivityItem> byProviders =
        [[[cls alloc] initWithItem: payload title: title imageProvider: imageProvider iconProvider: iconProvider] autorelease];
    EXPECT(byProviders.item == payload, "the item is kept");
    [title setString: @"changed"];
    EXPECT([byProviders.title isEqual: @"Note"], "the title is copied");
    id read = nil;
    EXPECT(readProvider(byProviders, @selector(imageProvider), &read) == nil && read == imageProvider, "the image provider is kept");
    EXPECT(readProvider(byProviders, @selector(iconProvider), &read) == nil && read == iconProvider,
           "the icon provider is kept, not swapped with the image provider");
    EXPECT([payload retainCount] == 2 && [imageProvider retainCount] == 2 && [iconProvider retainCount] == 2,
           "the item and both providers are retained by the activity item");
    [payload release];
    [imageProvider release];
    [iconProvider release];

    imageProvider = [[[NSItemProvider alloc] init] autorelease];
    iconProvider = [[[NSItemProvider alloc] init] autorelease];
    payload = @"payload";
    id<NSPreviewRepresentableActivityItem> bare = [[[cls alloc] initWithItem: payload title: nil imageProvider: nil iconProvider: nil] autorelease];
    EXPECT(bare.item == payload && bare.title == nil && readProvider(bare, @selector(imageProvider), &read) == nil && read == nil &&
           readProvider(bare, @selector(iconProvider), &read) == nil && read == nil,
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
    EXPECT(readProvider(noImages, @selector(imageProvider), &read) == nil && read == nil &&
           readProvider(noImages, @selector(iconProvider), &read) == nil && read == nil,
           "a nil image and a nil icon give nil providers");

    NSImage *image = [[[NSImage alloc] initWithSize: NSMakeSize(4, 4)] autorelease];
    NSImage *icon = [[[NSImage alloc] initWithSize: NSMakeSize(2, 2)] autorelease];
    id<NSPreviewRepresentableActivityItem> withImages = [[[cls alloc] initWithItem: payload title: @"Note" image: image icon: icon] autorelease];
    EXPECT(withImages.item == payload, "building the item from images never raises");
    BOOL installed = NO;
    if (![NSItemProvider instancesRespondToSelector: initWithObject]) {
        EXPECT([readProvider(withImages, @selector(imageProvider), &read) isEqual: NSInternalInconsistencyException],
               "GUESS: reading the image provider raises where NSItemProvider has no -initWithObject:");
        EXPECT([readProvider(withImages, @selector(iconProvider), &read) isEqual: NSInternalInconsistencyException],
               "GUESS: reading the icon provider raises where NSItemProvider has no -initWithObject:");
        // The test supplies -initWithObject: itself (the process ends with the test), recording what it was given.
        IMP record = imp_implementationWithBlock(^id(id provider, id object) {
            objc_setAssociatedObject(provider, &wrappedKey, object, OBJC_ASSOCIATION_RETAIN);
            return provider;
        });
        EXPECT(class_addMethod([NSItemProvider class], initWithObject, record, "@@:@"), "the test can add -initWithObject: to NSItemProvider");
        installed = YES;
    }
    id<NSPreviewRepresentableActivityItem> mapped = [[[cls alloc] initWithItem: payload title: @"Note" image: image icon: icon] autorelease];
    EXPECT(readProvider(mapped, @selector(imageProvider), &read) == nil && read != nil, "GUESS: an image becomes a provider");
    id firstImage = read;
    EXPECT(readProvider(mapped, @selector(iconProvider), &read) == nil && read != nil && read != firstImage,
           "GUESS: an icon becomes its own provider");
    id firstIcon = read;
    if (installed) { // what a provider wraps can only be read back from the test's own -initWithObject:
        EXPECT(objc_getAssociatedObject(firstImage, &wrappedKey) == image, "GUESS: the image provider wraps the image");
        EXPECT(objc_getAssociatedObject(firstIcon, &wrappedKey) == icon, "GUESS: the icon provider wraps the icon");
    }
    EXPECT(readProvider(mapped, @selector(imageProvider), &read) == nil && read == firstImage &&
           readProvider(mapped, @selector(iconProvider), &read) == nil && read == firstIcon,
           "GUESS: a second read returns the same provider");
    id<NSPreviewRepresentableActivityItem> imageOnly = [[[cls alloc] initWithItem: payload title: nil image: image icon: nil] autorelease];
    EXPECT(readProvider(imageOnly, @selector(imageProvider), &read) == nil && read != nil &&
           readProvider(imageOnly, @selector(iconProvider), &read) == nil && read == nil,
           "only a non-nil image makes the image provider, and a nil icon gives a nil icon provider");
    id<NSPreviewRepresentableActivityItem> iconOnly = [[[cls alloc] initWithItem: payload title: nil image: nil icon: icon] autorelease];
    EXPECT(readProvider(iconOnly, @selector(imageProvider), &read) == nil && read == nil &&
           readProvider(iconOnly, @selector(iconProvider), &read) == nil && read != nil,
           "only a non-nil icon makes the icon provider");

    // The share picker accepts these items (it stores them; the picker here shows no preview).
    NSSharingServicePicker *picker = [[[NSSharingServicePicker alloc] initWithItems: [NSArray arrayWithObjects: byProviders, nil]] autorelease];
    EXPECT(picker != nil, "NSSharingServicePicker takes an activity item");

    [pool drain];
    printf("PASS: NSPreviewRepresentingActivityItem\n");
    return 0;
}
