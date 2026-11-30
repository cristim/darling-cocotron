#import <AppKit/AppKit.h>
#import <AppKit/NSSearchToolbarItem.h>

// Stand-ins that archive the keys NSToolbarItem decodes; the unarchiver maps
// them to NSSearchToolbarItem and to a view class, as a nib toolbar does.
@interface ArchivedItem : NSObject <NSCoding> {
    id _view;
}
- (instancetype)initWithView:(id)view;
@end

@interface ActionCounter : NSObject {
@public
    int count;
}
- (void)fieldAction:(id)sender;
@end

@implementation ActionCounter
- (void)fieldAction:(id)sender { count++; }
@end

@implementation ArchivedItem
- (instancetype)initWithView:(id)view {
    if ((self = [super init])) _view = [view retain];
    return self;
}
- (void)dealloc {
    [_view release];
    [super dealloc];
}
- (void)encodeWithCoder:(NSCoder *)coder {
    [coder encodeObject:@"filter" forKey:@"NSToolbarItemIdentifier"];
    [coder encodeObject:_view forKey:@"NSToolbarItemView"];
    [coder encodeObject:@"Filter" forKey:@"NSToolbarItemLabel"];
    [coder encodeSize:NSMakeSize(140, 22) forKey:@"NSToolbarItemMinSize"];
    [coder encodeSize:NSMakeSize(140, 22) forKey:@"NSToolbarItemMaxSize"];
    [coder encodeBool:YES forKey:@"NSToolbarItemEnabled"];
}
- (id)initWithCoder:(NSCoder *)coder { return nil; }
@end

@interface ArchivedView : NSObject <NSCoding>
@end

@implementation ArchivedView
- (void)encodeWithCoder:(NSCoder *)coder {
}
- (id)initWithCoder:(NSCoder *)coder { return nil; }
@end

@interface DecodedSearchField : NSSearchField
@end

@implementation DecodedSearchField
- (id)initWithCoder:(NSCoder *)coder {
    return [self initWithFrame:NSMakeRect(0, 0, 140, 22)];
}
@end

@interface DecodedPlainView : NSView
@end

@implementation DecodedPlainView
- (id)initWithCoder:(NSCoder *)coder {
    return [self initWithFrame:NSMakeRect(0, 0, 10, 10)];
}
@end

static id decodeItem(NSString *viewClassName) {
    ArchivedView *view = [[[ArchivedView alloc] init] autorelease];
    ArchivedItem *item = [[[ArchivedItem alloc] initWithView:view] autorelease];
    NSMutableData *data = [NSMutableData data];
    NSKeyedArchiver *archiver = [[NSKeyedArchiver alloc] initForWritingWithMutableData:data];
    [archiver encodeObject:item forKey:@"root"];
    [archiver finishEncoding];
    [archiver release];

    NSKeyedUnarchiver *unarchiver = [[NSKeyedUnarchiver alloc] initForReadingWithData:data];
    [unarchiver setClass:[NSSearchToolbarItem class] forClassName:@"ArchivedItem"];
    [unarchiver setClass:NSClassFromString(viewClassName) forClassName:@"ArchivedView"];
    id result = [unarchiver decodeObjectForKey:@"root"];
    [unarchiver release];
    return result;
}

int main(void) {
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    [NSApplication sharedApplication];

    NSSearchToolbarItem *item = decodeItem(@"DecodedSearchField");
    if (![item isKindOfClass:[NSSearchToolbarItem class]]) return 1;
    if (![[item itemIdentifier] isEqualToString:@"filter"] || ![[item label] isEqualToString:@"Filter"])
        return 2;
    // The decoded view is the search field, not a new one.
    if (![[item searchField] isKindOfClass:[DecodedSearchField class]] || [item view] != [item searchField])
        return 3;
    if ([item preferredWidthForSearchField] != 140) return 4;
    if (![item resignsFirstResponderWithCancel]) return 5;

    [item setPreferredWidthForSearchField:200];
    if ([[item searchField] frame].size.width != 200) return 6;
    [item setResignsFirstResponderWithCancel:NO];
    if ([item resignsFirstResponderWithCancel]) return 7;

    NSSearchToolbarItem *fresh = [[NSSearchToolbarItem alloc] initWithItemIdentifier:@"search"];
    if (![[fresh searchField] isKindOfClass:[NSSearchField class]] || [fresh view] != [fresh searchField] ||
        ![fresh resignsFirstResponderWithCancel] || ![fresh allowsButtonRepresentation] ||
        [fresh preferredWidthForSearchField] != 180)
        return 8;
    [fresh setAllowsButtonRepresentation:NO];
    if ([fresh allowsButtonRepresentation]) return 15;
    [fresh setAllowsButtonRepresentation:YES];
    if (![fresh allowsButtonRepresentation]) return 16;

    NSImage *searchGlass = [NSImage imageNamed:@"NSSearchGlass"];
    NSImage *stopTemplate = [NSImage imageNamed:NSImageNameStopProgressFreestandingTemplate];
    if (searchGlass == nil || ![searchGlass isTemplate] || [searchGlass size].width <= 0)
        return 17;
    if (stopTemplate == nil || ![stopTemplate isTemplate] || [stopTemplate size].width <= 0)
        return 18;

    NSSearchField *tiny = [[[NSSearchField alloc] initWithFrame:NSMakeRect(0, 0, 1, 1)] autorelease];
    [fresh setSearchField:tiny];
    if ([tiny frame].size.width != 180 || [tiny frame].size.height < 20 ||
        [fresh minSize].width != 180 || [fresh maxSize].width != 180)
        return 11;
    [[tiny cell] setAccessibilitySharedFocusElements:@[tiny]];
    if ([[tiny cell] accessibilitySharedFocusElements] != nil) return 12;
    NSWindow *win = [[[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 200, 40)
                                                 styleMask:NSWindowStyleMaskBorderless
                                                   backing:NSBackingStoreBuffered
                                                     defer:NO] autorelease];
    [[win contentView] addSubview:tiny];
    [tiny setStringValue:@"query"];
    ActionCounter *counter = [[[ActionCounter alloc] init] autorelease];
    [tiny setTarget:counter];
    [tiny setAction:@selector(fieldAction:)];
    __block int changeNotifs = 0;
    id obs = [[NSNotificationCenter defaultCenter] addObserverForName:NSControlTextDidChangeNotification
                                                               object:tiny
                                                                queue:nil
                                                           usingBlock:^(NSNotification *n) { changeNotifs++; }];
    NSEvent *upInText = [NSEvent mouseEventWithType:NSLeftMouseUp
                                           location:[tiny convertPoint:NSMakePoint(20, 10) toView:nil]
                                      modifierFlags:0
                                          timestamp:0
                                       windowNumber:[win windowNumber]
                                            context:nil
                                        eventNumber:1
                                         clickCount:1
                                           pressure:1.0];
    [[tiny cell] trackMouse:upInText inRect:[tiny bounds] ofView:tiny untilMouseUp:NO];
    if (![[tiny stringValue] isEqualToString:@"query"] || changeNotifs != 0) return 13;
    NSRect cancelRect = [[tiny cell] cancelButtonRectForBounds:[tiny bounds]];
    NSEvent *upInCancel = [NSEvent mouseEventWithType:NSLeftMouseUp
                                             location:[tiny convertPoint:NSMakePoint(NSMidX(cancelRect), NSMidY(cancelRect)) toView:nil]
                                        modifierFlags:0
                                            timestamp:0
                                         windowNumber:[win windowNumber]
                                              context:nil
                                          eventNumber:2
                                           clickCount:1
                                             pressure:1.0];
    [[tiny cell] trackMouse:upInCancel inRect:[tiny bounds] ofView:tiny untilMouseUp:NO];
    if ([[tiny stringValue] length] != 0 || changeNotifs != 1 || counter->count != 1) return 14;

    [win makeFirstResponder:tiny];
    [tiny setStringValue:@"esc"];
    NSEvent *escKey = [NSEvent keyEventWithType:NSKeyDown
                                       location:NSZeroPoint
                                  modifierFlags:0
                                      timestamp:0
                                   windowNumber:[win windowNumber]
                                        context:nil
                                     characters:@"\x1b"
                    charactersIgnoringModifiers:@"\x1b"
                                      isARepeat:NO
                                        keyCode:53];
    [[tiny currentEditor] interpretKeyEvents:@[escKey]];
    if ([[tiny stringValue] length] != 0 || changeNotifs != 2 || counter->count != 2) return 19;
    // A nil target walks the responder chain; nothing handles the action, so clearing must neither crash nor reach the counter.
    [tiny setTarget:nil];
    [tiny setAction:@selector(unhandledSearchAction:)];
    [win makeFirstResponder:tiny];
    [tiny setStringValue:@"nil target"];
    [[tiny currentEditor] interpretKeyEvents:@[escKey]];
    if ([[tiny stringValue] length] != 0 || changeNotifs != 3 || counter->count != 2) return 22;
    [tiny setTarget:counter];
    [tiny setAction:@selector(fieldAction:)];

    // Escape on an empty field sends nothing and gives up first responder.
    [win makeFirstResponder:tiny];
    [[tiny currentEditor] interpretKeyEvents:@[escKey]];
    if ([win firstResponder] == tiny || [win firstResponder] == [tiny currentEditor] ||
        changeNotifs != 3 || counter->count != 2) return 21;
    [[NSNotificationCenter defaultCenter] removeObserver:obs];
    [fresh release];

    // Escape is bound to cancelOperation:; every class that handled the old cancel: binding must still answer it.
    NSString *escapeHandlers[] = {@"NSApplication", @"NSPopUpView", @"NSComboBoxView"};
    for (int i = 0; i < 3; i++) {
        Class c = NSClassFromString(escapeHandlers[i]);
        if (c == Nil || ![c instancesRespondToSelector:@selector(cancelOperation:)]) return 20;
    }

    @try {
        decodeItem(@"DecodedPlainView");
        return 9;
    } @catch (NSException *e) {
        if (![[e name] isEqualToString:NSInvalidArgumentException]) return 10;
    }

    printf("PASS appkit-search-toolbar-item-coding\n");
    [pool release];
    return 0;
}
