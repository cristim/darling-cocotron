#import <AppKit/NSApplication.h>
#import <AppKit/NSButton.h>
#import <AppKit/NSColor.h>
#import <AppKit/NSEvent.h>
#import <AppKit/NSFont.h>
#import <AppKit/NSGraphics.h>
#import <AppKit/NSPasteboard.h>
#import <AppKit/NSText.h>
#import <AppKit/NSTextField.h>
#import <AppKit/NSTextFinder.h>
#import <AppKit/NSTextView.h>
#import <AppKit/NSWindow.h>
#import <Foundation/NSArray.h>
#import <Foundation/NSValue.h>
#import <objc/runtime.h>

static char findBarAssocKey;

@interface NSTextFinder (InternalSearch)
- (void) _performSearchForward: (BOOL) forward fromSelectionStart: (BOOL) fromStart;
@end

@interface _NSInlineFindBarView : NSView <NSTextFieldDelegate> {
@public
    NSTextFinder *_finder;
    NSTextField *_searchField;
    NSTextField *_statusField;
    NSButton *_prevButton;
    NSButton *_nextButton;
    NSButton *_doneButton;
}
- (instancetype) initWithFinder: (NSTextFinder *) finder width: (CGFloat) width;
- (NSTextField *) searchField;
- (void) setStatusText: (NSString *) text;
@end

@implementation _NSInlineFindBarView

static NSButton *makeFindBarButton(NSRect frame, NSString *title, id target, SEL action) {
    NSButton *btn = [[NSButton alloc] initWithFrame: frame];
    [btn setButtonType: NSMomentaryPushInButton];
    [btn setBezelStyle: NSRegularSquareBezelStyle];
    [btn setBordered: YES];
    [btn setTitle: title];
    [btn setFont: [NSFont systemFontOfSize: 12.0]];
    [btn setTarget: target];
    [btn setAction: action];
    return btn;
}

- (void) _layoutSubviewsForWidth: (CGFloat) width {
    CGFloat w = MAX(width, 280.0);
    CGFloat doneW = 54.0;
    CGFloat navW = 26.0;
    CGFloat statusW = 72.0;
    CGFloat pad = 8.0;
    CGFloat rightX = w - pad - doneW;

    [_doneButton setFrame: NSMakeRect(rightX, 5.0, doneW, 22.0)];
    rightX -= (navW + 4.0);
    [_nextButton setFrame: NSMakeRect(rightX, 5.0, navW, 22.0)];
    rightX -= (navW + 2.0);
    [_prevButton setFrame: NSMakeRect(rightX, 5.0, navW, 22.0)];
    rightX -= (statusW + 6.0);
    [_statusField setFrame: NSMakeRect(rightX, 7.0, statusW, 18.0)];
    CGFloat fieldW = MAX(80.0, rightX - pad - 6.0);
    [_searchField setFrame: NSMakeRect(pad, 5.0, fieldW, 22.0)];
}

- (void) setFrameSize: (NSSize) newSize {
    [super setFrameSize: newSize];
    [self _layoutSubviewsForWidth: newSize.width];
}

- (instancetype) initWithFinder: (NSTextFinder *) finder width: (CGFloat) width {
    CGFloat w = MAX(width, 280.0);
    if ((self = [super initWithFrame: NSMakeRect(0, 0, w, 32.0)])) {
        _finder = finder;
        [self setAutoresizingMask: NSViewWidthSizable | NSViewMaxYMargin];

        _doneButton = makeFindBarButton(NSZeroRect, @"Done", self, @selector(_doneClicked:));
        [self addSubview: _doneButton];

        _nextButton = makeFindBarButton(NSZeroRect, @">", self, @selector(_nextClicked:));
        [self addSubview: _nextButton];

        _prevButton = makeFindBarButton(NSZeroRect, @"<", self, @selector(_prevClicked:));
        [self addSubview: _prevButton];

        _statusField = [[NSTextField alloc] initWithFrame: NSZeroRect];
        [_statusField setEditable: NO];
        [_statusField setSelectable: NO];
        [_statusField setBordered: NO];
        [_statusField setDrawsBackground: NO];
        [_statusField setAlignment: NSTextAlignmentRight];
        [_statusField setFont: [NSFont systemFontOfSize: 11.0]];
        [_statusField setTextColor: [NSColor secondaryLabelColor]];
        [self addSubview: _statusField];

        _searchField = [[NSTextField alloc] initWithFrame: NSZeroRect];
        [_searchField setBezeled: YES];
        [_searchField setEditable: YES];
        [_searchField setSelectable: YES];
        if ([[_searchField cell] respondsToSelector: @selector(setPlaceholderString:)])
            [[_searchField cell] setPlaceholderString: @"Find"];
        [_searchField setFont: [NSFont systemFontOfSize: 12.0]];
        [_searchField setDelegate: self];
        [_searchField setTarget: self];
        [_searchField setAction: @selector(_nextClicked:)];
        [self addSubview: _searchField];

        [self _layoutSubviewsForWidth: w];
    }
    return self;
}

- (void) dealloc {
    [_searchField setDelegate: nil];
    [_searchField release];
    [_statusField release];
    [_prevButton release];
    [_nextButton release];
    [_doneButton release];
    [super dealloc];
}

- (NSTextField *) searchField {
    return _searchField;
}

- (void) setStatusText: (NSString *) text {
    [_statusField setStringValue: text ? text : @""];
}

- (void) drawRect: (NSRect) dirtyRect {
    [[NSColor windowBackgroundColor] setFill];
    NSRectFill([self bounds]);
    [[NSColor separatorColor] setFill];
    NSRectFill(NSMakeRect(0, 0, [self bounds].size.width, 1.0));
}

- (void) _prevClicked: (id) sender {
    [_finder performAction: NSTextFinderActionPreviousMatch];
}

- (void) _nextClicked: (id) sender {
    [_finder performAction: NSTextFinderActionNextMatch];
}

- (void) _doneClicked: (id) sender {
    [_finder performAction: NSTextFinderActionHideFindInterface];
}

- (void) controlTextDidChange: (NSNotification *) note {
    if ([_finder isIncrementalSearchingEnabled])
        [_finder _performSearchForward: YES fromSelectionStart: YES];
    else
        [self setStatusText: @""];
}

- (BOOL) control: (NSControl *) control
         textView: (NSTextView *) textView
        doCommandBySelector: (SEL) commandSelector {
    if (commandSelector == @selector(cancelOperation:) ||
        commandSelector == @selector(cancel:)) {
        [_finder performAction: NSTextFinderActionHideFindInterface];
        return YES;
    }
    if (commandSelector == @selector(insertNewline:)) {
        NSEvent *ev = [NSApp currentEvent];
        NSTextFinderAction op = ([ev modifierFlags] & NSEventModifierFlagShift)
                ? NSTextFinderActionPreviousMatch
                : NSTextFinderActionNextMatch;
        [_finder performAction: op];
        return YES;
    }
    return NO;
}

@end

@implementation NSTextFinder

- (void) dealloc {
    _NSInlineFindBarView *bar = objc_getAssociatedObject(self, &findBarAssocKey);
    if (bar != nil)
        bar->_finder = nil;
    [super dealloc];
}

- (id<NSTextFinderClient>) client {
    return _client;
}

- (void) setClient: (id<NSTextFinderClient>) client {
    _client = client;
}

- (id<NSTextFinderBarContainer>) findBarContainer {
    return _findBarContainer;
}

- (void) setFindBarContainer: (id<NSTextFinderBarContainer>) container {
    _findBarContainer = container;
}

- (BOOL) isIncrementalSearchingEnabled {
    return _incrementalSearchingEnabled;
}

- (void) setIncrementalSearchingEnabled: (BOOL) flag {
    _incrementalSearchingEnabled = flag;
}

- (BOOL) incrementalSearchingShouldDimContentView {
    return _incrementalSearchingShouldDimContentView;
}

- (void) setIncrementalSearchingShouldDimContentView: (BOOL) flag {
    _incrementalSearchingShouldDimContentView = flag;
}

- (BOOL) findIndicatorNeedsUpdate {
    return _findIndicatorNeedsUpdate;
}

- (void) setFindIndicatorNeedsUpdate: (BOOL) flag {
    _findIndicatorNeedsUpdate = flag;
}

- (NSArray *) incrementalMatchRanges {
    return [NSArray array];
}

- (_NSInlineFindBarView *) _ensureFindBarView {
    _NSInlineFindBarView *bar = objc_getAssociatedObject(self, &findBarAssocKey);
    if (bar == nil) {
        CGFloat w = [_findBarContainer isKindOfClass: [NSView class]]
                ? [(NSView *) _findBarContainer bounds].size.width
                : 320.0;
        bar = [[[_NSInlineFindBarView alloc] initWithFinder: self width: w] autorelease];
        objc_setAssociatedObject(self, &findBarAssocKey, bar, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return bar;
}

- (NSString *) _clientString {
    if ([_client respondsToSelector: @selector(string)])
        return [(id) _client string];
    return nil;
}

- (NSRange) _clientSelectedRange {
    if ([_client respondsToSelector: @selector(selectedRange)])
        return [(id) _client selectedRange];
    return NSMakeRange(0, 0);
}

- (void) _writeFindPasteboard: (NSString *) query {
    if ([query length] == 0)
        return;
    NSPasteboard *findPboard = [NSPasteboard pasteboardWithName: NSFindPboard];
    [findPboard declareTypes: [NSArray arrayWithObject: NSStringPboardType] owner: nil];
    [findPboard setString: query forType: NSStringPboardType];
}

- (NSString *) _currentQuery {
    _NSInlineFindBarView *bar = objc_getAssociatedObject(self, &findBarAssocKey);
    NSString *query = bar != nil ? [[bar searchField] stringValue] : nil;
    if ([query length] == 0) {
        NSPasteboard *findPboard = [NSPasteboard pasteboardWithName: NSFindPboard];
        query = [findPboard stringForType: NSStringPboardType];
        if ([query length] > 0 && bar != nil)
            [[bar searchField] setStringValue: query];
    }
    return query;
}

- (BOOL) _isRangeValid: (NSRange) r totalLength: (NSUInteger) totalLen {
    return r.location != NSNotFound && r.location <= totalLen && r.length <= totalLen - r.location;
}

- (void) _updateMatchStatusForText: (NSString *) fullText
                             query: (NSString *) query
                      matchedRange: (NSRange) matched {
    _NSInlineFindBarView *bar = objc_getAssociatedObject(self, &findBarAssocKey);
    if (bar == nil)
        return;
    if ([query length] == 0) {
        [bar setStatusText: @""];
        return;
    }
    if (matched.location == NSNotFound) {
        [bar setStatusText: @"Not found"];
        return;
    }
    NSUInteger total = 0;
    NSUInteger current = 0;
    NSUInteger pos = 0;
    NSUInteger len = [fullText length];
    while (pos < len) {
        NSRange r = [fullText rangeOfString: query
                                    options: NSCaseInsensitiveSearch
                                      range: NSMakeRange(pos, len - pos)];
        if (r.location == NSNotFound)
            break;
        total++;
        if (r.location == matched.location ||
            (current == 0 && matched.location >= r.location && matched.location < NSMaxRange(r)))
            current = total;
        pos = MAX(pos + 1, NSMaxRange(r));
    }
    if (current == 0)
        current = total;
    [bar setStatusText: [NSString stringWithFormat: @"%lu of %lu",
                         (unsigned long) current, (unsigned long) total]];
}

- (void) _performSearchForward: (BOOL) forward fromSelectionStart: (BOOL) fromStart {
    NSString *query = [self _currentQuery];
    if ([query length] == 0) {
        NSBeep();
        return;
    }
    [self _writeFindPasteboard: query];

    NSString *fullText = [self _clientString];
    NSUInteger totalLen = [fullText length];
    if (totalLen == 0) {
        [self _updateMatchStatusForText: @"" query: query matchedRange: NSMakeRange(NSNotFound, 0)];
        NSBeep();
        return;
    }

    NSRange currentRange = [self _clientSelectedRange];
    NSStringCompareOptions options = NSCaseInsensitiveSearch;
    NSRange searchRange;
    if (forward) {
        NSUInteger start = 0;
        if ([self _isRangeValid: currentRange totalLength: totalLen])
            start = fromStart ? currentRange.location : NSMaxRange(currentRange);
        searchRange = start < totalLen
                ? NSMakeRange(start, totalLen - start)
                : NSMakeRange(0, totalLen);
    } else {
        options |= NSBackwardsSearch;
        NSUInteger end = 0;
        if (currentRange.location != NSNotFound && currentRange.location > 0)
            end = MIN(currentRange.location, totalLen);
        searchRange = end > 0 ? NSMakeRange(0, end) : NSMakeRange(0, totalLen);
    }

    NSRange found = [fullText rangeOfString: query options: options range: searchRange];
    if (found.location == NSNotFound) {
        found = [fullText rangeOfString: query
                                options: options
                                  range: NSMakeRange(0, totalLen)];
    }
    [self _updateMatchStatusForText: fullText query: query matchedRange: found];
    if (found.location != NSNotFound) {
        if ([_client respondsToSelector: @selector(setSelectedRange:)])
            [(id) _client setSelectedRange: found];
        if ([_client respondsToSelector: @selector(scrollRangeToVisible:)])
            [(id) _client scrollRangeToVisible: found];
    } else {
        NSBeep();
    }
}

- (BOOL) validateAction: (NSTextFinderAction) op {
    if (_client == nil)
        return NO;
    switch (op) {
    case NSTextFinderActionShowFindInterface:
    case NSTextFinderActionHideFindInterface:
        return _findBarContainer != nil;
    case NSTextFinderActionNextMatch:
    case NSTextFinderActionPreviousMatch:
    case NSTextFinderActionSetSearchString:
        return YES;
    default:
        return NO;
    }
}

- (void) performAction: (NSTextFinderAction) op {
    if (![self validateAction: op])
        return;

    if (op == NSTextFinderActionShowFindInterface) {
        _NSInlineFindBarView *bar = [self _ensureFindBarView];
        if ([_findBarContainer findBarView] != bar)
            [_findBarContainer setFindBarView: bar];
        [_findBarContainer setFindBarVisible: YES];

        NSRange sel = [self _clientSelectedRange];
        NSString *fullText = [self _clientString];
        if (sel.length > 0 && [self _isRangeValid: sel totalLength: [fullText length]]) {
            NSString *selected = [fullText substringWithRange: sel];
            [[bar searchField] setStringValue: selected];
            [self _writeFindPasteboard: selected];
        } else {
            NSString *pboardStr = [[NSPasteboard pasteboardWithName: NSFindPboard]
                    stringForType: NSStringPboardType];
            if ([pboardStr length] > 0 && [[[bar searchField] stringValue] length] == 0)
                [[bar searchField] setStringValue: pboardStr];
        }
        [[bar window] makeFirstResponder: [bar searchField]];
        return;
    }

    if (op == NSTextFinderActionHideFindInterface) {
        [_findBarContainer setFindBarVisible: NO];
        if ([_client isKindOfClass: [NSView class]]) {
            NSView *clientView = (NSView *) _client;
            [[clientView window] makeFirstResponder: clientView];
        }
        return;
    }

    if (op == NSTextFinderActionSetSearchString) {
        NSRange sel = [self _clientSelectedRange];
        NSString *fullText = [self _clientString];
        if (sel.length > 0 && [self _isRangeValid: sel totalLength: [fullText length]]) {
            NSString *selected = [fullText substringWithRange: sel];
            [self _writeFindPasteboard: selected];
            _NSInlineFindBarView *bar = objc_getAssociatedObject(self, &findBarAssocKey);
            if (bar != nil)
                [[bar searchField] setStringValue: selected];
        }
        return;
    }

    if (op == NSTextFinderActionNextMatch || op == NSTextFinderActionPreviousMatch)
        [self _performSearchForward: (op == NSTextFinderActionNextMatch) fromSelectionStart: NO];
}

- (void) cancelFindIndicator {
}

- (void) noteClientStringWillChange {
}

+ (void) drawIncrementalMatchHighlightInRect: (NSRect) rect {
}

@end
