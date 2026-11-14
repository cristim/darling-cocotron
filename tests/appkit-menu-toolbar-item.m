// NSMenuToolbarItem: a subclassable NSToolbarItem with a menu and an indicator flag.
#import <AppKit/AppKit.h>
#include <objc/runtime.h>
#include <stdlib.h>

static void expect(BOOL condition, NSString *message)
{
    if (!condition)
    {
        NSLog(@"FAIL: %@", message);
        exit(1);
    }
}

@interface Sub : NSMenuToolbarItem {
    long _extra;
}
@end
@implementation Sub
@end

int main(void)
{
    @autoreleasepool
    {
        NSMenuToolbarItem *item = [[NSMenuToolbarItem alloc] initWithItemIdentifier:@"menu"];
        expect([item isKindOfClass:[NSToolbarItem class]], @"is a toolbar item");
        expect([[item itemIdentifier] isEqualToString:@"menu"], @"keeps its identifier");
        expect(item.showsIndicator, @"GUESS: indicator defaults to YES (not in the public documentation)");
        NSMenu *emptyMenu = [item.menu retain];
        expect(emptyMenu != nil && [emptyMenu numberOfItems] == 0, @"GUESS: with no menu given, the menu is an empty menu, not nil (the documented type is non-optional)");
        expect(item.menu == emptyMenu, @"GUESS: the default menu is the same menu on every read");
        item.menu = nil;
        expect(item.menu != nil && item.menu != emptyMenu && [item.menu numberOfItems] == 0, @"GUESS: setting nil installs a fresh empty menu");
        [emptyMenu release];

        NSMenu *menu = [[NSMenu alloc] initWithTitle:@"m"];
        item.menu = menu;
        item.showsIndicator = NO;
        expect(item.menu == menu && !item.showsIndicator, @"keeps what it is given");

        NSUInteger before = [menu retainCount];
        NSMenuToolbarItem *dup = [item copy];
        expect(!dup.showsIndicator, @"copy keeps the flag");
        NSUInteger afterCopy = [menu retainCount];
        expect(afterCopy == before + 1, @"the copy retains the menu");
        [dup release];
        NSUInteger afterRelease = [menu retainCount];
        expect(afterRelease == before, @"releasing the copy gives the retain back");
        expect(item.menu == menu, @"original keeps the menu");

        Sub *sub = [[Sub alloc] initWithItemIdentifier:@"sub"];
        expect(class_getSuperclass(object_getClass([Sub class])) == object_getClass([NSMenuToolbarItem class]),
               @"metaclass chain");
        expect(class_getInstanceSize([Sub class]) > class_getInstanceSize([NSMenuToolbarItem class]),
               @"subclass ivar is laid out after the superclass");
        expect(sub.showsIndicator, @"subclass inherits the default");

        [sub release];
        [menu release];
        [item release];
        NSLog(@"PASS: NSMenuToolbarItem");
    }
    return 0;
}
