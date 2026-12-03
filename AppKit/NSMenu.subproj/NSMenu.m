/* Copyright (c) 2006-2007 Christopher J. W. Lloyd

Permission is hereby granted, free of charge, to any person obtaining a copy of
this software and associated documentation files (the "Software"), to deal in
the Software without restriction, including without limitation the rights to
use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of
the Software, and to permit persons to whom the Software is furnished to do so,
subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS
FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR
COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER
IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN
CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import <AppKit/NSApplication.h>
#import <AppKit/NSEvent.h>
#import <AppKit/NSMenu.h>
#import <AppKit/NSMenuItem.h>
#import <AppKit/NSMenuView.h>
#import <AppKit/NSMenuWindow.h>
#import "NSSubmenuView.h"
#import <AppKit/NSWindow.h>
#import <Foundation/NSKeyedArchiver.h>

const NSNotificationName NSMenuWillSendActionNotification = @"NSMenuWillSendActionNotification";
const NSNotificationName NSMenuDidSendActionNotification = @"NSMenuDidSendActionNotification";
const NSNotificationName NSMenuDidBeginTrackingNotification = @"NSMenuDidBeginTrackingNotification";
const NSNotificationName NSMenuDidEndTrackingNotification = @"NSMenuDidEndTrackingNotification";
// GUESS (rung 6), NEEDS-REAL-MAC: the string values; the documentation gives the names.
const NSNotificationName NSMenuDidAddItemNotification = @"NSMenuDidAddItemNotification";
const NSNotificationName NSMenuDidChangeItemNotification = @"NSMenuDidChangeItemNotification";
NSString *const NSFontMenuName = @"Font";
NSString *const NSHelpMenuName = @"Help";
NSString *const NSMainMenuName = @"Application";
NSString *const NSRecentDocumentsMenuName = @"Recents";
NSString *const NSServicesMenuName = @"Services";
NSString *const NSWindowsMenuName = @"Window";

NSString *const _NSFontMenuName = @"Font";
NSString *const _NSHelpMenuName = @"Help";
NSString *const _NSMainMenuName = @"Application";
NSString *const _NSRecentDocumentsMenuName = @"Recents";
NSString *const _NSServicesMenuName = @"Services";
NSString *const _NSWindowsMenuName = @"Window";

@interface NSEvent (CocotronUnshiftedCharacters)
- (NSString *) _unshiftedCharacters;
@end

@implementation NSMenu

@synthesize showsStateColumn = _showsStateColumn;
@synthesize identifier = _identifier;
@synthesize font = _font;
@synthesize allowsContextMenuPlugIns = _allowsContextMenuPlugIns;
@synthesize automaticallyInsertsWritingToolsItems = _automaticallyInsertsWritingToolsItems;

+ (BOOL) _popUpMenu: (NSMenu *) menu
    positioningItem: (NSMenuItem *) positioningItem
    atScreenTopLeft: (NSPoint) screenPoint
          withEvent: (NSEvent *) event
{
    [menu update];
    if ([[menu itemArray] count] == 0)
        return NO;

    NSMenuWindow *menuWindow = [[NSMenuWindow alloc] initWithMenu: menu];
    NSMenuView *menuView = [menuWindow menuView];
    if (positioningItem != nil && [menuView isKindOfClass: [NSSubmenuView class]]) {
        NSRect itemRect = [(NSSubmenuView *) menuView rectForMenuItem: positioningItem];
        if (!NSIsEmptyRect(itemRect))
            screenPoint.y += NSMinY(itemRect);
    }
    [menuWindow setReleasedWhenClosed: YES];
    [menuWindow setFrameTopLeftPoint: screenPoint];
    [menuWindow orderFront: nil];

    NSMenuItem *chosen = [menuView trackForEvent: event];
    [menuWindow close];

    if (chosen == nil)
        return NO;
    [NSApp sendAction: [chosen action] to: [chosen target] from: chosen];
    return YES;
}

+ (void) popUpContextMenu: (NSMenu *) menu
                withEvent: (NSEvent *) event
                  forView: (NSView *) view
{
    NSPoint point = [event locationInWindow];
    NSWindow *window = [event window];
    [self _popUpMenu: menu
     positioningItem: nil
     atScreenTopLeft: [window convertBaseToScreen: point]
           withEvent: event];
}

- (BOOL) popUpMenuPositioningItem: (NSMenuItem *) item
                       atLocation: (NSPoint) location
                           inView: (NSView *) view
{
    if (item != nil && [_itemArray indexOfObjectIdenticalTo: item] == NSNotFound) {
        [NSException raise: NSInvalidArgumentException
                    format: @"Menu item %@ is not in menu %@", item, self];
    }
    NSPoint screenPoint = location;
    if (view != nil) {
        if ([view window] == nil)
            return NO;
        NSPoint windowPoint = [view convertPoint: location toView: nil];
        screenPoint = [[view window] convertBaseToScreen: windowPoint];
    }
    return [NSMenu _popUpMenu: self
              positioningItem: item
              atScreenTopLeft: screenPoint
                    withEvent: [NSApp currentEvent]];
}

+ (NSZone *) menuZone {
    return NSDefaultMallocZone();
}

// Private AppKit class method that Print Center calls. Apple documents nothing
// about it, so this cannot honour it: it accepts the call and does nothing,
// which keeps the app running. Cocotron has no sideband menu updaters whose
// order against -menuNeedsUpdate: could change.
+ (void) _setAlwaysCallDelegateBeforeSidebandUpdaters: (BOOL) flag {
}

// Private AppKit class method that Print Center calls. Apple documents nothing
// about it, so this cannot honour it: it accepts the call and does nothing.
// Cocotron has no window tabbing (-[NSWindow tabbedWindows] returns nil), so a
// menu has no window-tab items to install.
+ (void) _setAlwaysInstallWindowTabItems: (BOOL) flag {
}

// Private AppKit class method an app was seen to send. Apple documents nothing
// about it: the options type is a GUESS (an unsigned integer) and its value is
// ignored. Cocotron has no devices to import from, so the menu it answers has
// no items; that keeps a menu-building caller running.
+ (NSMenu *) standardImportFromDeviceMenuWithOptions: (NSUInteger) options {
    return [[[NSMenu alloc] initWithTitle: @""] autorelease];
}

- (void) encodeWithCoder: (NSCoder *) coder {
    [coder encodeObject: _title forKey: @"NSTitle"];
    [coder encodeObject: _name forKey: @"NSName"];
    [coder encodeObject: _itemArray forKey: @"NSMenuItems"];
    [coder encodeBool: !_autoenablesItems forKey: @"NSNoAutoenable"];
}

- (void) setMenuChangedMessagesEnabled: (BOOL) flag {
    NSLog(@"-[NSMenu setMenuChangedMessagesEnabled not implemented]");
}

- initWithCoder: (NSCoder *) coder {
    _showsStateColumn = YES; // TODO: figure out the right coding for this
    _allowsContextMenuPlugIns = YES;
    _automaticallyInsertsWritingToolsItems = YES;

    if ([coder allowsKeyedCoding]) {
        NSKeyedUnarchiver *keyed = (NSKeyedUnarchiver *) coder;

        _supermenu = [keyed decodeObjectForKey: @"NSMenu"];
        _title = [[keyed decodeObjectForKey: @"NSTitle"] copy];
        _name = [[keyed decodeObjectForKey: @"NSName"] copy];

        _itemArray = [[NSMutableArray alloc]
                initWithArray: [keyed decodeObjectForKey: @"NSMenuItems"]];
        _autoenablesItems = ![keyed decodeBoolForKey: @"NSNoAutoenable"];
    } else {
        NSInteger version;
        version = [coder versionForClassName: @"NSMenu"];

        if (version == NSNotFound)
            version = [coder versionForClassName: @"NSMenuPanel"];

        if (version <= 203) {
            NSString *title, *name;
            id matrix;
            if (version <= 16) {
                BOOL noAutoEnable;

                [coder decodePoint];
                [coder decodeValuesOfObjCTypes: "@@@s", &title, &matrix, &name,
                                                &noAutoEnable];

                _autoenablesItems = !noAutoEnable;
            } else if (version <= 40) {
                char bytes[6];

                [coder decodePoint];
                [coder decodeArrayOfObjCType: @encode(char) count: 6 at: bytes];
                _autoenablesItems = !bytes[0];

                [coder decodeValuesOfObjCTypes: "@@@", &title, &matrix, &name];
            } else {
                int flag;

                [coder decodePoint];
                [coder decodeValueOfObjCType: @encode(int) at: &flag];
                _autoenablesItems = !(flag & 0x40000000);
                [self setMenuChangedMessagesEnabled: flag & 0x200000];

                [coder decodeValuesOfObjCTypes: "@@@", &title, &matrix, &name];
            }

            if ([matrix isKindOfClass: [NSMatrix class]]) {
                NSInteger numRows, numColumns;
                [matrix getNumberOfRows: &numRows columns: &numColumns];

                if (numRows != 0) {
                    NSMenuItem *item = [matrix cellAtRow: 0 column: 0];
                    [self addItem: item];
                }
            }

            _title = title;
            _name = name;
        } else {
            int flags;

            [coder decodeValuesOfObjCTypes: "i@@@", &flags, &_title, &_itemArray,
                                            &_name];

            _autoenablesItems = !(flags & 0x80000000);
            // _excludeMarkColumn = flags & 0x80000;
            // _cmPluginMode = (flags >> 21) & 3;
            // _invertedCMPluginTypes = (flags >> 23) & 3;
        }
    }
    return self;
}

- initWithTitle: (NSString *) title {
    _title = [title copy];
    _itemArray = [NSMutableArray new];
    _autoenablesItems = YES;
    _showsStateColumn = YES;
    _allowsContextMenuPlugIns = YES;
    _automaticallyInsertsWritingToolsItems = YES;
    return self;
}

- init {
    return [self initWithTitle: @""];
}

- (void) dealloc {
    [_title release];
    [_name release];
    [_itemArray makeObjectsPerformSelector: @selector(_setMenu:)
                                withObject: nil];
    [_itemArray release];
    [_identifier release];
    [_font release];
    [super dealloc];
}

- copyWithZone: (NSZone *) zone {
    NSMenu *copy = NSCopyObject(self, 0, zone);

    copy->_title = [_title copyWithZone: zone];
    copy->_name = [_name copyWithZone: zone];
    copy->_identifier = [_identifier copyWithZone: zone];
    copy->_font = [_font retain];
    copy->_itemArray = [[NSMutableArray alloc] init];
    for (NSMenuItem *item in _itemArray) {
        [copy addItem: [[item copyWithZone: zone] autorelease]];
    }

    return copy;
}

- (NSMenu *) supermenu {
    return _supermenu;
}

- (NSString *) title {
    return _title;
}

- (NSInteger) numberOfItems {
    return [_itemArray count];
}

- (NSArray *) itemArray {
    return [NSArray arrayWithArray: _itemArray];
}

- (void) _setItemArray: itemArray {
    if (_itemArray != itemArray) {
        [_itemArray release];
        _itemArray = [itemArray retain];
    }
}

- (BOOL) autoenablesItems {
    return _autoenablesItems;
}

- (NSMenuItem *) itemAtIndex: (NSInteger) index {
    return [_itemArray objectAtIndex: index];
}

- (NSMenuItem *) itemWithTag: (NSInteger) tag {
    NSInteger i, count = [_itemArray count];

    for (i = 0; i < count; i++) {
        NSMenuItem *item = [_itemArray objectAtIndex: i];

        if ([item tag] == tag)
            return item;
    }

    return nil;
}

- (NSMenuItem *) itemWithTitle: (NSString *) title {
    NSInteger i, count = [_itemArray count];

    for (i = 0; i < count; i++) {
        NSMenuItem *item = [_itemArray objectAtIndex: i];

        if ([[item title] isEqualToString: title])
            return item;
    }

    return nil;
}

- (NSInteger) indexOfItem: (NSMenuItem *) item {
    return [_itemArray indexOfObjectIdenticalTo: item];
}

- (NSInteger) indexOfItemWithTag: (NSInteger) tag {
    NSInteger i, count = [_itemArray count];

    for (i = 0; i < count; ++i)
        if ([[_itemArray objectAtIndex: i] tag] == tag)
            return i;

    return -1;
}

- (NSInteger) indexOfItemWithTitle: (NSString *) title {
    NSInteger i, count = [_itemArray count];

    for (i = 0; i < count; i++)
        if ([[[_itemArray objectAtIndex: i] title] isEqualToString: title])
            return i;

    return -1;
}

- (NSInteger) indexOfItemWithRepresentedObject: object {
    NSInteger i, count = [_itemArray count];

    for (i = 0; i < count; i++)
        if ([[(NSMenuItem *) [_itemArray objectAtIndex: i] representedObject]
                    isEqual: object])
            return i;

    return -1;
}

// needed this for NSApplication windowsMenu stuff, so i did 'em all..
- (NSInteger) indexOfItemWithTarget: (id) target andAction: (SEL) action {
    NSInteger i, count = [_itemArray count];

    for (i = 0; i < count; ++i) {
        NSMenuItem *item = [_itemArray objectAtIndex: i];

        if ([item target] == target) {
            if (action == NULL)
                return i;
            else if ([item action] == action)
                return i;
        }
    }

    return -1;
}

- (NSInteger) indexOfItemWithSubmenu: (NSMenu *) submenu {
    NSInteger i, count = [_itemArray count];

    for (i = 0; i < count; ++i)
        if ([[_itemArray objectAtIndex: i] submenu] == submenu)
            return i;

    return -1;
}

- (void) setSupermenu: (NSMenu *) value {
    _supermenu = value;
}

- (void) setTitle: (NSString *) title {
    title = [title copy];
    [_title release];
    _title = title;
}

- (void) setAutoenablesItems: (BOOL) flag {
    _autoenablesItems = flag;
}

- (void) addItem: (NSMenuItem *) item {
    [item performSelector: @selector(_setMenu:) withObject: self];
    [_itemArray addObject: item];
    [self _postDidAddItemAtIndex: [_itemArray count] - 1];
}

- (NSMenuItem *) addItemWithTitle: (NSString *) title
                           action: (SEL) action
                    keyEquivalent: (NSString *) keyEquivalent
{
    NSMenuItem *item =
            [[[NSMenuItem alloc] initWithTitle: title
                                        action: action
                                 keyEquivalent: keyEquivalent] autorelease];

    [self addItem: item];

    return item;
}

- (void) removeAllItems {
    while ([_itemArray count] > 0)
        [self removeItem: [_itemArray lastObject]];
}

- (void) removeItem: (NSMenuItem *) item {
    [item performSelector: @selector(_setMenu:) withObject: nil];
    [_itemArray removeObjectIdenticalTo: item];
}

- (void) removeItemAtIndex: (NSInteger) index {
    [self removeItem: [_itemArray objectAtIndex: index]];
}

- (void) insertItem: (NSMenuItem *) item atIndex: (NSInteger) index {
    [item performSelector: @selector(_setMenu:) withObject: self];
    [_itemArray insertObject: item atIndex: index];
    [self _postDidAddItemAtIndex: index];
}

- (void) _postDidAddItemAtIndex: (NSInteger) index {
    [[NSNotificationCenter defaultCenter]
        postNotificationName: NSMenuDidAddItemNotification
                      object: self
                    userInfo: @{@"NSMenuItemIndex" : @(index)}];
}

- (NSMenuItem *) insertItemWithTitle: (NSString *) title
                              action: (SEL) action
                       keyEquivalent: (NSString *) keyEquivalent
                             atIndex: (NSInteger) index
{
    NSMenuItem *item =
            [[[NSMenuItem alloc] initWithTitle: title
                                        action: action
                                 keyEquivalent: keyEquivalent] autorelease];

    [self insertItem: item atIndex: index];

    return item;
}

- (void) setSubmenu: (NSMenu *) submenu forItem: (NSMenuItem *) item {
    [item setSubmenu: submenu];
}

BOOL itemIsEnabled(NSMenuItem *item) {
    if (item == nil) return NO;
    static NSMutableSet *sValidatingItems = nil;
    if (sValidatingItems == nil) {
        sValidatingItems = [[NSMutableSet alloc] init];
    }
    if ([sValidatingItems containsObject: item]) {
        return [item isEnabled];
    }
    [sValidatingItems addObject: item];

    BOOL enabled = NO;
    @try {
        if ([item action] != NULL) {
            id target = [item target];

            target = [NSApp targetForAction: [item action]
                                         to: [item target]
                                       from: nil];

            if ((target == nil) || ![target respondsToSelector: [item action]]) {
                enabled = NO;
            } else {
                // Cocoa treats an absent validation scheme as "enabled". This
                // runtime reports a selector as present when the class declares it
                // without implementing it, so the sends below can still raise;
                // fall back to enabled rather than aborting the whole -update.
                enabled = NO;
                @try {
                    if ([target respondsToSelector: @selector(validateMenuItem:)]) {
                        enabled = [target validateMenuItem: item];
                    } else if ([target respondsToSelector: @selector
                                           (validateUserInterfaceItem:)]) {
                        enabled = [target validateUserInterfaceItem: item];
                    } else {
                        enabled = YES;
                    }
                }
                @catch (NSException *exception) {
                    enabled = YES;
                }
            }
        }
    } @finally {
        [sValidatingItems removeObject: item];
    }

    return enabled;
}

- (void) update {
    static int sUpdateRecursionDepth = 0;
    if (sUpdateRecursionDepth > 2)
        return;
    sUpdateRecursionDepth++;
    @try {
        if ([_delegate respondsToSelector: @selector(menuNeedsUpdate:)]) {
            [_delegate menuNeedsUpdate: self];
        }

        NSInteger i, count = [_itemArray count];

        for (i = 0; i < count; i++) {
            NSMenuItem *item = [_itemArray objectAtIndex: i];

            if (_autoenablesItems) {
                BOOL enabled = itemIsEnabled(item) ? YES : NO;
                BOOL currentlyEnabled = [item isEnabled] ? YES : NO;

                if (enabled != currentlyEnabled &&
                    ![item _binderForBinding: @"enabled" create: NO]) {
                    [item setEnabled: enabled];
                }
            }

            [[item submenu] update];
        }
    } @finally {
        sUpdateRecursionDepth--;
    }
}

- (void) itemChanged: (NSMenuItem *) item {
    NSUInteger index = [_itemArray indexOfObjectIdenticalTo: item];
    if (index == NSNotFound)
        return;
    [[NSNotificationCenter defaultCenter]
        postNotificationName: NSMenuDidChangeItemNotification
                      object: self
                    userInfo: @{@"NSMenuItemIndex" : @(index)}];
}

static NSString *unshiftedCharacterForEvent(NSEvent *event) {
    NSString *unshifted = [event _unshiftedCharacters];
    if (unshifted != nil)
        return [unshifted length] > 0 ? unshifted : nil;
    NSString *chars = [event charactersIgnoringModifiers];
    if ([chars length] != 1)
        return nil;
    unichar ch = [chars characterAtIndex: 0];
    static const char shifted[] = "!@#$%^&*()_+{}|:\"<>?~";
    static const char base[] = "1234567890-=[]\\;',./`";
    for (size_t i = 0; shifted[i] != '\0'; i++) {
        if (ch == (unichar) shifted[i]) {
            unichar mapped = (unichar) base[i];
            return [NSString stringWithCharacters: &mapped length: 1];
        }
    }
    return nil;
}

static BOOL modifiersMatchItem(unsigned effectiveModifiers, unsigned itemModifiers) {
    if (effectiveModifiers == itemModifiers)
        return YES;
    if ((itemModifiers & NSCommandKeyMask) && !(itemModifiers & NSControlKeyMask)) {
        // On Linux / PC keyboards, allow Control to satisfy Command requirement when Command (Super) is not pressed
        unsigned ctrlMapped = (effectiveModifiers & ~NSControlKeyMask) | NSCommandKeyMask;
        if (ctrlMapped == itemModifiers)
            return YES;
    }
    return NO;
}

- (BOOL) performKeyEquivalent: (NSEvent *) event {
    NSInteger i, count = [_itemArray count];
    NSString *characters = [event charactersIgnoringModifiers];
    unsigned modifiers = [event modifierFlags];

    if (_autoenablesItems)
        [self update];

    for (i = 0; i < count; i++) {
        NSMenuItem *item = [_itemArray objectAtIndex: i];
        const unsigned keyModifiers = NSCommandKeyMask | NSAlternateKeyMask |
                                      NSShiftKeyMask | NSControlKeyMask;
        unsigned itemModifiers = [item keyEquivalentModifierMask] & keyModifiers;
        NSString *key = [item keyEquivalent];

        // Uppercase key equivalents carry an implicit Shift modifier.
        if ([key length] > 0 && ![key isEqualToString: [key lowercaseString]])
            itemModifiers |= NSShiftKeyMask;

        unsigned effectiveModifiers = modifiers & keyModifiers;
        BOOL matches = NO;

        if ([key length] != 0) {
            if (modifiersMatchItem(effectiveModifiers, itemModifiers)) {
                // Explicit Shift on a lowercase equivalent also accepts its
                // uppercase event spelling. Keep the exact match for backends
                // that report an unshifted charactersIgnoringModifiers value.
                matches = [key isEqualToString: characters] ||
                          [[key lowercaseString] isEqualToString: [characters lowercaseString]];
                if (!matches && (itemModifiers & NSShiftKeyMask)) {
                    NSString *unshifted = unshiftedCharacterForEvent(event);
                    if (unshifted != nil)
                        matches = [key isEqualToString: unshifted] ||
                                  [[key lowercaseString] isEqualToString: [unshifted lowercaseString]];
                }
            } else if (!(itemModifiers & NSShiftKeyMask) &&
                       (effectiveModifiers & NSShiftKeyMask) &&
                       [[key uppercaseString] isEqualToString: [key lowercaseString]] &&
                       modifiersMatchItem(effectiveModifiers & ~NSShiftKeyMask, itemModifiers) &&
                       [key isEqualToString: characters]) {
                // Allow shifted punctuation equivalents (e.g. Cmd+?) declared without NSShiftKeyMask.
                NSString *unshifted = unshiftedCharacterForEvent(event);
                matches = (unshifted != nil && ![key isEqualToString: unshifted]);
            }
        }

        if (matches) {
            /* This *must* accurately reflect menu validation when ignoring
               or processing key equivalents. Relying on update to keep
               isEnabled in the proper state is unfortunately too tenuous.
             */
            if ([item isEnabled] && itemIsEnabled(item))
                return [NSApp sendAction: [item action]
                                      to: [item target]
                                    from: item];
        }

        if ([[item submenu] performKeyEquivalent: event])
            return YES;
    }

    return NO;
}

- (void) setDelegate: (id<NSMenuDelegate>) object {
    _delegate = object;
}

- (id<NSMenuDelegate>) delegate {
    return _delegate;
}

- (NSString *) _name {
    return _name;
}

- (void) _setMenuName: (NSString *) name {
    NSString* copied = [name copy];
    [_name release];
    _name = copied;
}

// Private AppKit method observed at runtime (rung 4) when clicking inside a
// table cell in Notes. GUESS (rung 6): signature `- (void)_setMenuPluginTypes:(id)types`
// and no-op behavior; Cocotron has no menu plugin types, so ignoring it
// prevents an unrecognized-selector exception.
- (void) _setMenuPluginTypes: (id) types {
}

- (NSMenu *) _menuWithName: (NSString *) name {
    if ([_name isEqual: name])
        return self;
    else {
        NSInteger i, count = [_itemArray count];

        for (i = 0; i < count; i++) {
            NSMenu *check = [[[_itemArray objectAtIndex: i] submenu]
                    _menuWithName: name];

            if (check != nil)
                return check;
        }
    }

    return nil;
}

@end
