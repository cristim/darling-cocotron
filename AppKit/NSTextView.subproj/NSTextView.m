/* Copyright (c) 2006-2007 Christopher J. W. Lloyd <cjwl@objc.net>

 Permission is hereby granted, free of charge, to any person obtaining a copy of
 this software and associated documentation files (the "Software"), to deal in
 the Software without restriction, including without limitation the rights to
 use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies
 of the Software, and to permit persons to whom the Software is furnished to do
 so, subject to the following conditions:

 The above copyright notice and this permission notice shall be included in all
 copies or substantial portions of the Software.

 THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
 IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
 FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
 AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
 LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
 OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
 SOFTWARE. */
#import "NSClipViewGPUHost.h"
#import "NSTextViewSharedData.h"
#import <AppKit/NSApplication.h>
#import <AppKit/NSAttributedString.h>
#import <AppKit/NSClipView.h>
#import <AppKit/NSColor.h>
#import <AppKit/NSControl.h>
#import <AppKit/NSController.h>
#import <AppKit/NSCursor.h>
#import <AppKit/NSDisplay.h>
#import <AppKit/NSDragging.h>
#import <AppKit/NSEvent.h>
#import <AppKit/NSFont.h>
#import <AppKit/NSFontManager.h>
#import <AppKit/NSGraphics.h>
#import <AppKit/NSGraphicsContext.h>
#import <AppKit/NSGraphicsStyle.h>
#import <AppKit/NSImage.h>
#import <AppKit/NSLayoutManager.h>
#import <AppKit/NSMenu.h>
#import <AppKit/NSMenuItem.h>
#import <AppKit/NSPasteboard.h>
#import <AppKit/NSRaise.h>
#import <AppKit/NSRichTextReader.h>
#import <AppKit/NSRichTextWriter.h>
#import <AppKit/NSRulerMarker.h>
#import <AppKit/NSRulerView.h>
#import <AppKit/NSScrollView.h>
#import <AppKit/NSTextFinder.h>
#import <objc/runtime.h>
#import <AppKit/NSSpellChecker.h>
#import <AppKit/NSStringDrawing.h>
#import <AppKit/NSTextAttachment.h>
#import <AppKit/NSTextContainer.h>
#import <AppKit/NSTextList.h>
#import <AppKit/NSTextStorage.h>
#import <AppKit/NSTextTab.h>
#import <AppKit/NSTextView.h>
#import <AppKit/NSWindow.h>
#import <Foundation/NSKeyedArchiver.h>
#import <objc/message.h>
#import <objc/runtime.h>

#import "NSRulerMarker+NSTextExtensions.h"
#import "NSUndoTextOperation.h"

@interface NSLayoutManager (NSTextViewLines)
- (NSRange) _glyphRangeOfLineContainingGlyph: (NSUInteger) glyph; // UIFoundation
@end

@interface NSTextAttachment (DarlingPrivate)
- (NSSize) _darlingAttachmentViewSizeWithProvider: (NSTextAttachmentViewProvider *) provider
                                       attributes: (NSDictionary<NSAttributedStringKey, id> *) attributes
                                         location: (id<NSTextLocation>) location
                                    textContainer: (NSTextContainer *) textContainer
                             proposedLineFragment: (CGRect) proposedLineFragment;
@end

NSString *const NSTextViewDidChangeSelectionNotification =
        @"NSTextViewDidChangeSelectionNotification";
NSString *const NSOldSelectedCharacterRange = @"NSOldSelectedCharacterRange";
NSString *const NSAllRomanInputSourcesLocaleIdentifier =
        @"NSAllRomanInputSourcesLocaleIdentifier";

@interface NSLayoutManager (NSLayoutManager_visualKeyboardMovement)
- (NSRange) _softLineRangeForCharacterAtIndex: (NSUInteger) location;
@end

@interface NSTextContainer (NSTextContainer_textViewTracking)
- (void) _darlingResizeToTextView;
// The stored layout manager: a TextKit 2 subclass overrides -layoutManager with an assertion, Cocotron's own code must not reach it.
- (NSLayoutManager *) _darlingLayoutManager;
@end

@interface NSTextView (NSTextView_textCompletion)
- (void) endUserCompletion;
@end

@interface NSTextView ()
- (NSSize) _textContainerSizeForViewSize: (NSSize) size;
- (void) _updateTypingAttributes;
- (void) _replaceCharactersInRange: (NSRange) range
                        withString: (id) string
               useTypingAttributes: (BOOL) useTypingAttributes
            allowsTypingCoalescing: (BOOL) allowsTypingCoalescing;
// Same as above, with allowsTypingCoalescing = YES
- (void) _replaceCharactersInRange: (NSRange) range
                        withString: (id) string
               useTypingAttributes: (BOOL) useTypingAttributes;
// Same as above, with useTypingAttributes = YES
- (void) _replaceCharactersInRange: (NSRange) range withString: (id) string;
- (void) _replaceCharactersInRange: (NSRange) range
                        withString: (id) string
            allowsTypingCoalescing: (BOOL) allowsTypingCoalescing;

- (BOOL) _delegateChangeTextInRange: (NSRange) range
                  replacementString: (NSString *) string;

- (NSArray *) _delegateChangeSelectionFromRanges: (NSArray *) from
                                        toRanges: (NSArray *) to;

- (void) _continuousSpellCheckWithInvalidatedRange: (NSRange) range;
- (void) _continuousSpellCheck;
- (void) _registerAttributesUndoForRange: (NSRange) range;
@end

@interface _NSFindPanelController : NSObject
+ (void) showFindPanelForTextView: (NSTextView *) textView;
+ (void) findNext: (id) sender;
+ (void) findPrevious: (id) sender;
@end

static NSPanel *s_findPanel = nil;
static NSTextField *s_findField = nil;
static NSTextView *s_targetTextView = nil;

@implementation _NSFindPanelController

+ (void) showFindPanelForTextView: (NSTextView *) textView {
    s_targetTextView = textView;
    NSPasteboard *findPboard = [NSPasteboard pasteboardWithName: NSFindPboard];

    if (s_findPanel == nil) {
        NSRect frame = NSMakeRect(200, 200, 360, 110);
        s_findPanel = [[NSPanel alloc] initWithContentRect: frame
                                                 styleMask: NSTitledWindowMask | NSClosableWindowMask | NSUtilityWindowMask
                                                   backing: NSBackingStoreBuffered
                                                     defer: NO];
        [s_findPanel setTitle: @"Find"];

        NSView *content = [s_findPanel contentView];

        NSTextField *label = [[[NSTextField alloc] initWithFrame: NSMakeRect(15, 65, 50, 20)] autorelease];
        [label setStringValue: @"Find:"];
        [label setEditable: NO];
        [label setSelectable: NO];
        [label setBezeled: NO];
        [label setDrawsBackground: NO];
        [content addSubview: label];

        s_findField = [[NSTextField alloc] initWithFrame: NSMakeRect(70, 65, 270, 24)];
        [s_findField setTarget: self];
        [s_findField setAction: @selector(findNext:)];
        [content addSubview: s_findField];

        NSButton *prevBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(140, 15, 90, 30)] autorelease];
        [prevBtn setTitle: @"Previous"];
        [prevBtn setTarget: self];
        [prevBtn setAction: @selector(findPrevious:)];
        [content addSubview: prevBtn];

        NSButton *nextBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(240, 15, 90, 30)] autorelease];
        [nextBtn setTitle: @"Next"];
        [nextBtn setTarget: self];
        [nextBtn setAction: @selector(findNext:)];
        [nextBtn setKeyEquivalent: @"\r"];
        [content addSubview: nextBtn];
    }

    NSString *initialText = @"";
    if ([textView selectedRange].length > 0) {
        initialText = [[textView string] substringWithRange: [textView selectedRange]];
    } else {
        initialText = [findPboard stringForType: NSStringPboardType] ?: @"";
    }
    [s_findField setStringValue: initialText];
    [s_findPanel center];
    [s_findPanel makeKeyAndOrderFront: nil];
    [s_findPanel makeFirstResponder: s_findField];
    [s_findField selectText: nil];
    [s_findPanel displayIfNeeded];
    [s_findPanel flushWindow];
}

+ (void) findNext: (id) sender {
    NSString *text = [s_findField stringValue];
    if ([text length] > 0) {
        NSPasteboard *findPboard = [NSPasteboard pasteboardWithName: NSFindPboard];
        [findPboard declareTypes: [NSArray arrayWithObject: NSStringPboardType] owner: nil];
        [findPboard setString: text forType: NSStringPboardType];
    }
    NSMenuItem *dummy = [[[NSMenuItem alloc] initWithTitle: @"" action: NULL keyEquivalent: @""] autorelease];
    [dummy setTag: 2];
    [s_targetTextView performFindPanelAction: dummy];
}

+ (void) findPrevious: (id) sender {
    NSString *text = [s_findField stringValue];
    if ([text length] > 0) {
        NSPasteboard *findPboard = [NSPasteboard pasteboardWithName: NSFindPboard];
        [findPboard declareTypes: [NSArray arrayWithObject: NSStringPboardType] owner: nil];
        [findPboard setString: text forType: NSStringPboardType];
    }
    NSMenuItem *dummy = [[[NSMenuItem alloc] initWithTitle: @"" action: NULL keyEquivalent: @""] autorelease];
    [dummy setTag: 3];
    [s_targetTextView performFindPanelAction: dummy];
}

@end

// An override of -selectionRangeForProposedRange:granularity: may answer NSNotFound, which must not become the anchor of a selection.
static NSRange NSTextViewKeepProposedIfNotFound(NSRange answer, NSRange proposed) {
    return answer.location == NSNotFound ? proposed : answer;
}

// The ranges of a selection cut to a text of the given length. A range whose location is NSNotFound has no place in the text and is
// left out; when none is left, or none was given, the selection becomes a caret where the fallback selection began, cut to the text.
// Logs the first cut with the call stack, so that whatever stored such a range is found.
static NSArray *NSTextViewFitRangesToLength(NSArray *ranges, NSUInteger textLength, NSArray *fallback, NSTextView *view) {
    NSMutableArray *fitted = [NSMutableArray arrayWithCapacity: [ranges count]];
    BOOL changed = NO;
    for (NSValue *value in ranges) {
        NSRange range = [value rangeValue];
        if (range.location == NSNotFound) {
            changed = YES;
            continue;
        }
        NSRange fit = NSMakeRange(MIN(range.location, textLength), 0);
        fit.length = MIN(range.length, textLength - fit.location);
        if (!NSEqualRanges(range, fit))
            changed = YES;
        [fitted addObject: [NSValue valueWithRange: fit]];
    }
    if (!changed && [ranges count] > 0)
        return ranges;

    static BOOL logged = NO;
    if (!logged) {
        logged = YES;
        NSLog(@"%@: a selection %@ does not fit the text of %lu characters and was cut to it, from %@", [view class], ranges,
              (unsigned long) textLength, [NSThread callStackSymbols]);
    }
    if ([fitted count] > 0)
        return fitted;

    NSUInteger caret = 0;
    if ([fallback count] > 0 && [[fallback objectAtIndex: 0] rangeValue].location != NSNotFound)
        caret = MIN([[fallback objectAtIndex: 0] rangeValue].location, textLength);
    return [NSArray arrayWithObject: [NSValue valueWithRange: NSMakeRange(caret, 0)]];
}

@implementation NSTextView
- (void) configureMenu {
    static NSMenu *menu = nil;

    if (menu == nil) {
        menu = [[NSMenu alloc] initWithTitle: @""];
        Class cls = [NSTextView class];
        NSBundle *bundle = [NSBundle bundleForClass: cls];

        // The classic Mac editing bindings are Control-based (Ctrl-C/X/V/A). They are
        // declared here with an explicit Control modifier mask; without a key equivalent
        // the items only responded to the mouse, so Ctrl-C typed a control character
        // instead of copying.
        NSMenuItem *item;

        item = [menu addItemWithTitle: NSLocalizedStringFromTableInBundle(@"Cut", nil,
                                                                          bundle,
                                                                          @"Cut the selection")
                                 action: @selector(cut:)
                          keyEquivalent: @"x"];
        [item setKeyEquivalentModifierMask: NSControlKeyMask];

        item = [menu addItemWithTitle: NSLocalizedStringFromTableInBundle(@"Copy", nil,
                                                                          bundle,
                                                                          @"Copy the selection")
                                 action: @selector(copy:)
                          keyEquivalent: @"c"];
        [item setKeyEquivalentModifierMask: NSControlKeyMask];

        item = [menu addItemWithTitle: NSLocalizedStringFromTableInBundle(@"Paste", nil,
                                                                          bundle,
                                                                          @"Paste the selection")
                                 action: @selector(paste:)
                          keyEquivalent: @"v"];
        [item setKeyEquivalentModifierMask: NSControlKeyMask];

        [menu addItem: [NSMenuItem separatorItem]];

        item = [menu addItemWithTitle: NSLocalizedStringFromTableInBundle(@"Select All", nil,
                                                                          bundle,
                                                                          @"Select all the content")
                                 action: @selector(selectAll:)
                          keyEquivalent: @"a"];
        [item setKeyEquivalentModifierMask: NSControlKeyMask];
    }
    [self setMenu: menu];
}

- (void) encodeWithCoder: (NSCoder *) coder {
    NSUnimplementedMethod();
}

- (void) _setTextStorage: (NSTextStorage *) storage {
    if (storage == nil) {
        // A storage that went away: an unretained pointer to it must not stay.
        if (!_ownsTextStorage)
            _textStorage = nil;
        return;
    }
    // A view that owns its text network keeps owning it when the storage changes.
    if (_ownsTextStorage) {
        [storage retain];
        [_textStorage release];
    }
    _textStorage = storage;

    NSMutableDictionary *typingAttributes = [self _copyInitialTypingAttributes];
    if (_font && ![typingAttributes objectForKey: NSFontAttributeName]) {
        [typingAttributes setObject: _font forKey: NSFontAttributeName];
    }
    if (_textColor && ![typingAttributes objectForKey: NSForegroundColorAttributeName]) {
        [typingAttributes setObject: _textColor
                             forKey: NSForegroundColorAttributeName];
    }

    [_typingAttributes release];
    _typingAttributes = typingAttributes;

    [_defaultParagraphStyle release];
    if ([typingAttributes objectForKey: NSParagraphStyleAttributeName]) {
        _defaultParagraphStyle = [[typingAttributes
                objectForKey: NSParagraphStyleAttributeName] copy];
    } else {
        _defaultParagraphStyle =
                [[NSParagraphStyle defaultParagraphStyle] copy];
    }
}

- (void) replaceTextStorage: (NSTextStorage *) textStorage {
    NSLayoutManager *layoutManager = [self _darlingLayoutManager];
    if (layoutManager)
        [layoutManager replaceTextStorage: textStorage];
    else
        [self _setTextStorage: textStorage];
}

// The typing attributes a view starts with: those of the first character, none for an empty storage (a storage rejects an
// index past its end). Returns an owned dictionary.
- (NSMutableDictionary *) _copyInitialTypingAttributes {
    if ([_textStorage length] > 0)
        return [[_textStorage attributesAtIndex: 0 effectiveRange: NULL] mutableCopy];
    return [[NSMutableDictionary alloc] init];
}

- initWithCoder: (NSCoder *) coder {
    [super initWithCoder: coder];

    if ([coder allowsKeyedCoding]) {
        NSKeyedUnarchiver *keyed = (NSKeyedUnarchiver *) coder;
        unsigned flags = [keyed decodeIntForKey: @"NSTVFlags"];
        NSTextViewSharedData *sharedData =
                [keyed decodeObjectForKey: @"NSSharedData"];

        _textContainer =
                [[keyed decodeObjectForKey: @"NSTextContainer"] retain];
        [_textContainer setTextView: self];
        _textContainerInset = NSMakeSize(4, 4);

        NSLayoutManager *lm = [_textContainer _darlingLayoutManager];
        if (lm != nil) {
            _textStorage = [[lm textStorage] retain];
            if (_textStorage != nil) {
                [_textStorage addLayoutManager: lm];
            }
        }
        _ownsTextStorage = YES;

        _delegate = [keyed decodeObjectForKey: @"NSDelegate"];

        _isEditable = [sharedData isEditable];
        _isSelectable = [sharedData isSelectable];
        _isRichText = [sharedData isRichText];
        _allowsUndo = [sharedData allowsUndo];

        _backgroundColor = [[sharedData backgroundColor] retain];
        _drawsBackground = [sharedData drawsBackground];
        _font = [[NSFont userFontOfSize: 0] retain];
        _textColor = [[NSColor textColor] copy];

        _textAlignment = [[sharedData defaultParagraphStyle] alignment];
        _insertionPointColor = [[sharedData insertionColor] retain];

        _usesFontPanel = YES;
        _usesFindPanel = YES;

        _isFieldEditor = NO;
        _maxSize = [self bounds].size;
        _minSize = NSMakeSize(0, 0);

        _isHorizontallyResizable = ((flags & 0x01) != 0);
        _isVerticallyResizable = ((flags & 0x02) != 0);

        if (_selectedRanges == nil) {   // -selectedRanges may have made the default already
            _selectedRanges = [[NSMutableArray alloc] init];
            [_selectedRanges
                    addObject: [NSValue valueWithRange: NSMakeRange(0, 0)]];
        }

        _rangeForUserCompletion = NSMakeRange(NSNotFound, 0);
        _selectedTextAttributes = [[NSDictionary
                dictionaryWithObjectsAndKeys:
                        [NSColor selectedTextColor],
                        NSForegroundColorAttributeName,
                        [NSColor selectedTextBackgroundColor],
                        NSBackgroundColorAttributeName, nil] retain];

        [_textStorage
                addAttribute: NSFontAttributeName
                       value: _font
                       range: NSMakeRange(0, [[self textStorage] length])];
        [_textStorage
                addAttribute: NSForegroundColorAttributeName
                       value: _textColor
                       range: NSMakeRange(0, [[self textStorage] length])];

        NSMutableDictionary *typingAttributes = [self _copyInitialTypingAttributes];
        if (![typingAttributes objectForKey: NSFontAttributeName]) {
            [typingAttributes setObject: _font forKey: NSFontAttributeName];
        }
        if (![typingAttributes objectForKey: NSForegroundColorAttributeName]) {
            [typingAttributes setObject: _textColor
                                 forKey: NSForegroundColorAttributeName];
        }
        _typingAttributes = typingAttributes;

        if ([typingAttributes objectForKey: NSParagraphStyleAttributeName]) {
            _defaultParagraphStyle = [[typingAttributes
                    objectForKey: NSParagraphStyleAttributeName] copy];
        } else {
            _defaultParagraphStyle =
                    [[NSParagraphStyle defaultParagraphStyle] copy];
        }
    } else {
        [NSException raise: NSInvalidArgumentException
                    format: @"-[%@ %s] is not implemented for coder %@",
                            [self class], sel_getName(_cmd), coder];
    }
    [self registerForDraggedTypes: [NSArray
                                           arrayWithObjects: NSRTFPboardType,
                                                             NSStringPboardType,
                                                             nil]];

    return self;
}

- (BOOL) acceptsGlyphInfo {
    return _acceptsGlyphInfo;
}

- (void) setAcceptsGlyphInfo: (BOOL) flag {
    _acceptsGlyphInfo = flag;
}

- (void) setNeedsDisplayInRect: (NSRect) rect avoidAdditionalLayout: (BOOL) avoidLayout {
    [self setNeedsDisplayInRect: rect];
}

- initWithFrame: (NSRect) frame textContainer: (NSTextContainer *) container {
    [super initWithFrame: frame];

    _textContainer = [container retain];
    [_textContainer setTextView: self];
    _textContainerInset = NSMakeSize(0, 0);

    NSTextStorage *storage = [[_textContainer _darlingLayoutManager] textStorage];
    if (storage != nil) {
        [self _setTextStorage: storage];
    }

    _isEditable = YES;
    _isSelectable = YES;
    _isRichText = YES;
    _usesFontPanel = YES;
    _usesFindPanel = YES;
    _backgroundColor = [[NSColor whiteColor] copy];
    _drawsBackground = YES;
    _font = [[NSFont userFontOfSize: 0] retain];
    _textColor = [[NSColor textColor] copy];
    _textAlignment = NSLeftTextAlignment;
    _insertionPointColor = [[NSColor blackColor] copy];
    _isFieldEditor = NO;
    _maxSize = [self bounds].size;
    _isHorizontallyResizable = NO;
    _isVerticallyResizable = YES;
    if (_selectedRanges == nil) {   // -selectedRanges may have made the default already
        _selectedRanges = [[NSMutableArray alloc] init];
        [_selectedRanges addObject: [NSValue valueWithRange: NSMakeRange(0, 0)]];
    }

    _rangeForUserCompletion = NSMakeRange(NSNotFound, 0);
    _selectedTextAttributes = [[NSDictionary
            dictionaryWithObjectsAndKeys: [NSColor selectedTextColor],
                                          NSForegroundColorAttributeName,
                                          [NSColor selectedTextBackgroundColor],
                                          NSBackgroundColorAttributeName, nil]
            retain];

    [self _setTextStorage: [[container _darlingLayoutManager] textStorage]];
    [self _darlingKeepTextLayoutManager];

    [self setBoundsOrigin: NSMakePoint(-_textContainerInset.width,
                                       -_textContainerInset.height)];
    [self configureMenu];

    [self registerForDraggedTypes: [NSArray
                                           arrayWithObjects: NSRTFPboardType,
                                                             NSStringPboardType,
                                                             nil]];

    return self;
}

- initWithFrame: (NSRect) frame {
    NSTextStorage *storage = [[NSTextStorage new] autorelease];
    NSLayoutManager *layout = [[NSLayoutManager new] autorelease];
    NSTextContainer *container = [[[NSTextContainer alloc]
            initWithContainerSize: frame.size] autorelease];

    [storage addLayoutManager: layout];
    [layout addTextContainer: container];

    self = [self initWithFrame: frame textContainer: container];
    if (self == nil)
        return nil;

    [_textStorage retain];
    _ownsTextStorage = YES;

    return self;
}

- (void) awakeFromNib {
    [self configureMenu];
}

- (void) dealloc {
    NSTextFinder *finder = objc_getAssociatedObject(self, &textFinderKey);
    if (finder != nil) {
        [finder setClient: nil];
        [finder setFindBarContainer: nil];
    }
    if (_delegate) {
        // Be sure to remove our delegate as an observer before we die
        [self setDelegate: nil];
    }
    if (_ownsTextStorage) {
        [_textStorage release];
    }
    [_textContainer setTextView: nil];
    [_textContainer release];
    [_typingAttributes release];
    [_defaultParagraphStyle release];
    [_backgroundColor release];
    [_font release];
    [_textColor release];
    [_insertionPointColor release];
    [_insertionPointTimer invalidate];
    [_insertionPointTimer release];
    [_selectedRanges release];
    [_initialRanges release];
    [_selectedTextAttributes release];
    [_linkTextAttributes release];
    [_markedTextAttributes release];
    [_fieldEditorUndoManager release];
    [_undoTyping release];
    [super dealloc];
}

- (BOOL) isFlipped {
    return YES;
}

- (BOOL) isOpaque {
    return [self drawsBackground];
}

- (BOOL) acceptsFirstResponder {
    return YES;
}

- (BOOL) canBecomeKeyView {
    if (![self isEditable])
        return NO;

    return [super canBecomeKeyView];
}

- (BOOL) needsPanelToBecomeKey {
    return YES;
}

- (void) resetCursorRects {
    [self addCursorRect: [self visibleRect] cursor: [NSCursor IBeamCursor]];
}

- (NSTextContainer *) textContainer {
    return _textContainer;
}

- (NSSize) textContainerInset {
    return _textContainerInset;
}

- (NSPoint) textContainerOrigin {
    return NSMakePoint(_textContainerInset.width, _textContainerInset.height);
}

// The origin is computed from the text container inset on every use, so nothing is cached to drop: the view only has to
// draw again for the change that prompted the call to show.
- (void) invalidateTextContainerOrigin {
    [self setNeedsDisplay: YES];
}

// Whether a text view holds a strong reference to its text storage. Here the default initializers do: -initWithFrame: and
// -initWithCoder: own and retain the storage and release it in -dealloc. A view given a container with
// -initWithFrame:textContainer: does not own it unless it was made by one of those.
+ (BOOL) stronglyReferencesTextStorage {
    return YES;
}

// Private: the shared cache's text code sends it when the find bar or text finder client may have changed. There is no
// text finder client here, so there is no state to update and nothing is returned: deliberately a no-op, like the other
// private AppKit selectors Darling answers for guest apps. Signature and purpose are a GUESS from the name (rung 6).
- (void) _updateTextFinder {
}

// Private: the shared cache's text code sends it before the string changes, so a find client could prepare. There is
// no text finder client here, so there is no state the method could act on and nothing is returned: deliberately a
// no-op, as _updateTextFinder. Signature and purpose are a GUESS from the name (rung 6).
- (void) _informTextFinderStringWillChange {
}

- (NSSelectionAffinity) selectionAffinity {
    return _selectionAffinity;
}

- (NSSelectionGranularity) selectionGranularity {
    return _selectionGranularity;
}

- (NSLayoutManager *) layoutManager {
    return [_textContainer layoutManager];
}

// Cocotron's own code reads the layout manager here, not through -layoutManager, which a TextKit 2 subclass may override
// (the application asserts that TextKit 1 access is restricted on its text view and container).
- (NSLayoutManager *) _darlingLayoutManager {
    return [_textContainer _darlingLayoutManager];
}

- (NSTextStorage *) textStorage {
    NSTextStorage *storage = [[self _darlingLayoutManager] textStorage];
    if (storage != nil) {
        if (_textStorage != storage) {
            [self _setTextStorage: storage];
        }
        return storage;
    }
    return _textStorage;
}

- (BOOL) usesRuler {
    return _usesRuler;
}

- (BOOL) isRulerVisible {
    return _rulerVisible;
}

- (BOOL) allowsUndo {
    return _allowsUndo;
}

- (NSColor *) insertionPointColor {
    return _insertionPointColor;
}

- (NSDictionary *) typingAttributes {
    return [[_typingAttributes retain] autorelease];
}

- (NSParagraphStyle *) defaultParagraphStyle {
    return _defaultParagraphStyle;
}

- (NSDictionary *) selectedTextAttributes {
    return _selectedTextAttributes;
}

- (NSDictionary *) linkTextAttributes {
    return _linkTextAttributes;
}

- (NSDictionary *) markedTextAttributes {
    return _markedTextAttributes;
}

// There is always at least one selected range, the insertion point at 0 when nothing is selected, and never nil: the
// shared cache's text code asks a text view for it before the designated initializer has run.
- (NSArray *) selectedRanges {
    if (_selectedRanges == nil) {
        _selectedRanges = [[NSMutableArray alloc] init];
        [_selectedRanges addObject: [NSValue valueWithRange: NSMakeRange(0, 0)]];
    }
    return _selectedRanges;
}

- (void) setTextContainer: (NSTextContainer *) container {
    if (container != _textContainer) {
        container = [container retain];
        [_textContainer release];
        _textContainer = container;

        if (_ownsTextStorage) {
            [_textStorage release];
            _ownsTextStorage = NO;
        }
        _textStorage = [[_textContainer _darlingLayoutManager] textStorage];
        [self _darlingKeepTextLayoutManager];
    }
}

- (void) setTextContainerInset: (NSSize) size {
    _textContainerInset = size;
    [_textContainer _darlingResizeToTextView];
    [self sizeToFit];
    [self setNeedsDisplay: YES];
}

- (void) setUsesRuler: (BOOL) flag {
    _usesRuler = flag;
    [[self enclosingScrollView] setHasHorizontalRuler: _usesRuler];

    [self updateRuler];
}

- (void) setRulerVisible: (BOOL) flag {
    _rulerVisible = flag;
    [[self enclosingScrollView] setRulersVisible: _rulerVisible];

    [self updateRuler];
}

- (void) setUsesFontPanel: (BOOL) flag {
    _usesFontPanel = flag;
}

- (BOOL) usesFontPanel {
    return _usesFontPanel;
}

- (void) setUsesFindPanel: (BOOL) flag {
    _usesFindPanel = flag;
}

- (BOOL) usesFindPanel {
    return _usesFindPanel;
}

- (void) setAllowsUndo: (BOOL) flag {
    _allowsUndo = flag;
}

- (void) setInsertionPointColor: (NSColor *) color {
    color = [color copy];
    [_insertionPointColor release];
    _insertionPointColor = color;
}

- (void) setTypingAttributes: (NSDictionary *) attributes {
    attributes = [attributes retain];
    [_typingAttributes release];
    _typingAttributes = attributes;

    [self updateRuler];
}

- (void) setDefaultParagraphStyle: (NSParagraphStyle *) paragraphStyle {
    paragraphStyle = [paragraphStyle copy];
    [_defaultParagraphStyle release];
    _defaultParagraphStyle = paragraphStyle;
}

- (void) setSelectedTextAttributes: (NSDictionary *) attributes {
    [_selectedTextAttributes autorelease];
    _selectedTextAttributes = [attributes retain];
}

- (void) setLinkTextAttributes: (NSDictionary *) attributes {
    [_linkTextAttributes autorelease];
    _linkTextAttributes = [attributes copy];
}

- (void) setMarkedTextAttributes: (NSDictionary *) attributes {
    [_markedTextAttributes autorelease];
    _markedTextAttributes = [attributes copy];
}

- (NSRange) selectionRangeForProposedRange: (NSRange) range
                               granularity: (NSSelectionGranularity) granularity
{
    switch (granularity) {
    case NSSelectByCharacter:
        return range;

    case NSSelectByWord:
        return [_textStorage doubleClickAtIndex: range.location];

    case NSSelectByParagraph:
        return [[_textStorage string] lineRangeForRange: range];
    }

    // A granularity this class does not know keeps what was proposed: {NSNotFound, 0} made the caller store an invalid selection.
    return range;
}

- (void) setSelectedRange: (NSRange) range
                 affinity: (NSSelectionAffinity) affinity
           stillSelecting: (BOOL) stillSelecting
{
    NSArray *ranges =
            [NSArray arrayWithObject: [NSValue valueWithRange: range]];

    [self setSelectedRanges: ranges
                   affinity: affinity
             stillSelecting: stillSelecting];
}

- (void) setSelectedRanges: (NSArray *) ranges
                  affinity: (NSSelectionAffinity) affinity
            stillSelecting: (BOOL) stillSelecting
{
    // A nil array leaves the selection alone: TextEdit copies the selection of
    // a text view that doesn't exist yet into its first one. Only a non-nil
    // empty array raises.
    if (ranges == nil)
        return;
    if ([ranges count] == 0)
        [NSException raise: NSInvalidArgumentException
                    format: @"-[%@ %s] ranges should not be empty",
                            [self class], _cmd];

    // A range beyond the text is cut to the text so that the pasteboard write below cannot throw an NSRangeException: an application
    // restoring a selection after its text changed (Notes, in a table cell) did that. Whether the system's text view cuts or raises
    // is not established here. A range at NSNotFound is dropped, and when none is left the current selection stands.
    NSUInteger textLength = [[self string] length];
    ranges = NSTextViewFitRangesToLength(ranges, textLength, [[_selectedRanges copy] autorelease], self);

    // Save the initial selected ranges so we can use it when we're done with
    // the selection change
    if (_initialRanges == nil) {
        _initialRanges = [[self selectedRanges] copy];
    }

    if (stillSelecting == NO &&
        [[ranges objectAtIndex: 0] rangeValue].length == 0)
        _selectionOrigin = [[ranges objectAtIndex: 0] rangeValue].location;

    NSArray *oldRanges = [[_selectedRanges copy] autorelease];

    // Tell the world the selection will change when the selection change is
    // done
    if (!stillSelecting) {
        ranges = [self _delegateChangeSelectionFromRanges: _initialRanges
                                                 toRanges: ranges];
        [_initialRanges release];
        _initialRanges = nil;
        // The delegate may answer ranges of its own.
        ranges = NSTextViewFitRangesToLength(ranges, textLength, oldRanges, self);
    }
    [_selectedRanges setArray: ranges];

    _selectionAffinity = affinity;
    _selectionGranularity = NSSelectByCharacter;
    _insertionPointOn = [self shouldDrawInsertionPoint];

    if (![oldRanges isEqual: [self selectedRanges]]) {
        [self setNeedsDisplay: YES];
        [self _updateTypingAttributes];
    }

    // Tell the world the selection changed when the selection change is done
    if (!stillSelecting) {
        if ([self selectedRange].length > 0) {
            [self writeSelectionToPasteboard: [NSPasteboard pasteboardWithName: @"PRIMARY"]
                                       types: [self writablePasteboardTypes]];
        }
        [[NSNotificationCenter defaultCenter]
                postNotificationName: NSTextViewDidChangeSelectionNotification
                              object: self
                            userInfo:
                                    [NSDictionary
                                            dictionaryWithObject:
                                                    [oldRanges objectAtIndex: 0]
                                                          forKey: NSOldSelectedCharacterRange]];
    }

    if (!_isContinuousSpellCheckingEnabled)
        [[self _darlingLayoutManager]
                removeTemporaryAttribute: NSSpellingStateAttributeName
                       forCharacterRange: NSMakeRange(0,
                                                      [[self string] length])];
}

- (void) setSelectedRanges: (NSArray *) ranges {
    [self setSelectedRanges: ranges
                   affinity: _selectionAffinity
             stillSelecting: NO];
}

- (NSRange) rangeForUserCompletion {
    NSRange range = [self selectedRange];
    NSUInteger index = [_textStorage nextWordFromIndex: range.location
                                               forward: NO];

    if (range.length != 0)
        return NSMakeRange(NSNotFound, 0);

    range.length = range.location - index;
    range.location = index;

    return range;
}

- (NSArray *) completionsForPartialWordRange: (NSRange) range
                         indexOfSelectedItem: (NSInteger *) index
{
    NSArray *result;
    // replace this with a real completion list source...
    NSArray *source = [NSArray
            arrayWithObjects: @"selector", @"Class", @"Classic", @"object",
                              @"objects d'art", @"objection", @"objectivism",
                              @"objective-c", @"NSString", nil];
    NSMutableArray *completions = [NSMutableArray new];
    NSString *string = [[_textStorage string] substringWithRange: range];
    NSInteger i, count = [source count];

    *index = NSNotFound;

    // we will want to cache this if we are going to use a large list which
    // changes infrequently.
    source = [source sortedArrayUsingSelector: @selector(compare:)];
    for (i = 0; i < count; ++i)
        if ([[source objectAtIndex: i] hasPrefix: string] == YES)
            [completions addObject: [source objectAtIndex: i]];

    if ([completions count] > 0)
        *index = 0;

    result = completions;

    if ([_delegate
                respondsToSelector: @selector
                (textView:
                        completions:forPartialWordRange:indexOfSelectedItem:)])
        result = [_delegate textView: self
                         completions: result
                 forPartialWordRange: range
                 indexOfSelectedItem: index];

    return result;
}

- (void) insertCompletion: (NSString *) string
        forPartialWordRange: (NSRange) range
                   movement: (NSInteger) movement
                    isFinal: (BOOL) isFinal
{
    [self _replaceCharactersInRange: range withString: string];

    // is this proper behavior? i dunno
    _rangeForUserCompletion = NSMakeRange(range.location, [string length]);
    [self setSelectedRange: _rangeForUserCompletion];

    if (isFinal) {
        // i think that doing something "else", e.g, (just typing, clicking
        // elsewhere) implies acceptance of the user completion currently
        // selected.
        if (movement == NSReturnTextMovement ||
            movement == NSOtherTextMovement) {
            [self setSelectedRange: NSMakeRange(range.location +
                                                        [string length],
                                                0)];
            [self endUserCompletion];
        } else if (movement == NSCancelTextMovement)
            [self endUserCompletion];
    }
}

- (NSArray *) writablePasteboardTypes {
    return [NSArray arrayWithObjects: NSRTFPboardType, NSStringPboardType, nil];
}

- (BOOL) writeSelectionToPasteboard: (NSPasteboard *) pasteboard
                               type: (NSString *) type
{
    if ([type isEqualToString: NSStringPboardType]) {
        [pasteboard setString: [[self string]
                                       substringWithRange: [self selectedRange]]
                      forType: type];
        return YES;
    } else if ([type isEqualToString: NSRTFPboardType]) {
        NSData *rtfdata = [[self textStorage] RTFFromRange: [self selectedRange]
                                        documentAttributes: nil];
        [pasteboard setData: rtfdata forType: type];
        return YES;
    }
    return NO;
}

- (BOOL) writeSelectionToPasteboard: (NSPasteboard *) pasteboard
                              types: (NSArray *) types
{
    int i, count = [types count];

    [pasteboard declareTypes: types owner: nil];
    for (i = 0; i < count; i++)
        if (![self writeSelectionToPasteboard: pasteboard
                                         type: [types objectAtIndex: i]])
            return NO;

    return YES;
}

- (NSRange) rangeForUserTextChange {
    if (_isEditable == NO)
        return NSMakeRange(NSNotFound, 0);

    return [self selectedRange];
}

- (NSRange) rangeForUserCharacterAttributeChange {
    if (_isEditable == NO)
        return NSMakeRange(NSNotFound, 0);

    if (_isRichText)
        return [self selectedRange];
    else
        return NSMakeRange(0, [[_textStorage string] length]);
}

- (NSRange) rangeForUserParagraphAttributeChange {
    if (_isEditable == NO)
        return NSMakeRange(NSNotFound, 0);

    if (_isRichText)
        return [[_textStorage string] lineRangeForRange: [self selectedRange]];
    else
        return NSMakeRange(0, [[_textStorage string] length]);
}

- (BOOL) shouldChangeTextInRange: (NSRange) changeInRange
               replacementString: (NSString *) replacementString
{
    if (![self isEditable])
        return NO;

    return [self _delegateChangeTextInRange: changeInRange
                          replacementString: replacementString];
}

- (void) didChangeText {
    [[NSNotificationCenter defaultCenter]
            postNotificationName: NSTextDidChangeNotification
                          object: self];
}

- (BOOL) shouldDrawInsertionPoint {
    if (![self isEditable])
        return NO;

    if ([[self window] isKeyWindow]) {
        if ([[self window] firstResponder] == self)
            return YES;
    }

    return NO;
}

- (void) drawInsertionPointInRect: (NSRect) rect
                            color: (NSColor *) color
                         turnedOn: (BOOL) turnedOn
{
    if (![[NSGraphicsContext currentContext] isDrawingToScreen])
        return;

    if (NSIsEmptyRect(rect))
        return;

    CGContextRef context = [[NSGraphicsContext currentContext] graphicsPort];

    CGContextSaveGState(context);
    rect.origin.x = roundf(rect.origin.x);
    rect.origin.y = roundf(rect.origin.y);
    CGContextClipToRect(context, rect);

    NSLayoutManager *layoutManager = [self _darlingLayoutManager];
    NSPoint origin = [self textContainerOrigin];

    NSRange glyphRange;
    NSRect glyphRect = rect;

    [_backgroundColor setFill];
    NSRectFill(rect);

    glyphRect.origin.x -= _textContainerInset.width;
    glyphRect.origin.y -= _textContainerInset.height;

    if (NSIntersectsRect(glyphRect,
                         [[self _darlingLayoutManager] extraLineFragmentRect])) {
        glyphRange.location = [layoutManager numberOfGlyphs] - 1;
        glyphRange.length = 1;
    } else {
        glyphRange =
                [layoutManager glyphRangeForBoundingRect: glyphRect
                                         inTextContainer: [self textContainer]];
    }
    [layoutManager drawBackgroundForGlyphRange: glyphRange atPoint: origin];
    [layoutManager drawGlyphsForGlyphRange: glyphRange atPoint: origin];
    if (turnedOn)
        [[self graphicsStyle] drawTextViewInsertionPointInRect: rect
                                                         color: color];

    CGContextRestoreGState(context);
}

- (NSRect) _viewRectForCharacterRange: (NSRange) range {
    NSPoint origin = [self textContainerOrigin];
    NSRect result;

    if (range.length == 0) {
        if (range.location >= [_textStorage length]) {
            [[self _darlingLayoutManager] ensureLayoutForTextContainer: _textContainer];
            result = [[self _darlingLayoutManager] extraLineFragmentUsedRect];
            if (NSIsEmptyRect(result) && [_textStorage length]) {
                NSUInteger rectCount = 0;
                // Get the last used fragment rect
                range = NSMakeRange([_textStorage length] - 1, 1);
                range = [[self _darlingLayoutManager]
                        glyphRangeForCharacterRange: range
                               actualCharacterRange: NULL];
                result = [[self _darlingLayoutManager]
                        lineFragmentUsedRectForGlyphAtIndex: range.location
                                             effectiveRange: NULL];

                // Check the direction for that location
                uint8_t level;
                [[self _darlingLayoutManager] getGlyphsInRange: range
                                                glyphs: NULL
                                      characterIndexes: NULL
                                     glyphInscriptions: NULL
                                           elasticBits: NULL
                                            bidiLevels: &level];
                if (level & 1) {
                    // Right to Left fragment
                    result.origin.x = NSMinX(result);
                } else {
                    // Left to right fragment
                    result.origin.x = NSMaxX(result);
                }
            }
            result.size.width = 1;
        } else {
            NSUInteger rectCount = 0;
            NSRect *rectArray = [[self _darlingLayoutManager]
                      rectArrayForCharacterRange: range
                    withinSelectedCharacterRange: range
                                 inTextContainer: [self textContainer]
                                       rectCount: &rectCount];
            result = rectArray[0];
        }
        result.size.width = 1;
    } else {
        if (range.location >= [_textStorage length]) {
            result = [[self _darlingLayoutManager] extraLineFragmentRect];
        } else {
            NSRange glyphRange =
                    [[self _darlingLayoutManager] glyphRangeForCharacterRange: range
                                                 actualCharacterRange: NULL];

            result = [[self _darlingLayoutManager]
                    boundingRectForGlyphRange: glyphRange
                              inTextContainer: [self textContainer]];
        }
    }

    result.origin.x += origin.x;
    result.origin.y += origin.y;

    return result;
}

- (void) _displayInsertionPointWithState: (BOOL) ison {
    _insertionPointOn = ison;

    // Under a GPU scroll host the caret is drawn with the text: -drawRect: draws it again in the rect that blinks.
    if (NSClipViewGPUHostCount() != 0 && [self _gpuSwallowInvalidation: NSInsetRect(_insertionPointRect, -2, -2) whole: NO])
        return;

    [self lockFocus];
    [self drawInsertionPointInRect: _insertionPointRect
                             color: _insertionPointColor
                          turnedOn: _insertionPointOn];
    [self unlockFocus];
    [[self window] flushWindow];
}

- (void) _insertionPointTimerFired: (NSTimer *) timer {
    if ([self shouldDrawInsertionPoint])
        [self _displayInsertionPointWithState: !_insertionPointOn];
}

- (void) updateInsertionPointStateAndRestartTimer: (BOOL) restartFlag {
    NSRange range = [self selectedRange];

    if (range.length > 0)
        _insertionPointRect = NSZeroRect;
    else
        _insertionPointRect =
                [self _viewRectForCharacterRange: [self selectedRange]];

    if (restartFlag) {
        CGFloat interval = [[NSDisplay currentDisplay] textCaretBlinkInterval];

        _insertionPointOn = [self shouldDrawInsertionPoint];
        [_insertionPointTimer invalidate];
        [_insertionPointTimer release];
        _insertionPointTimer = nil;

        _insertionPointTimer =
                [[NSTimer scheduledTimerWithTimeInterval: interval
                                                  target: self
                                                selector: @selector
                                                (_insertionPointTimerFired:)
                                                userInfo: nil
                                                 repeats: YES] retain];
        [[NSRunLoop currentRunLoop] addTimer: _insertionPointTimer
                                     forMode: NSModalPanelRunLoopMode];
    }
}

- (void) updateRuler {
    NSRulerView *ruler = [[self enclosingScrollView] horizontalRulerView];

    if (ruler != nil) {
        [ruler setOriginOffset: self.textContainerOrigin.x +
                                self.textContainer.lineFragmentPadding];

        NSDictionary *typingAttributes = [self typingAttributes];
        NSParagraphStyle *style =
                [typingAttributes objectForKey: NSParagraphStyleAttributeName];
        if (style == nil) {
            // This should be the NSTextView defaultParagraphStyle but it's not
            // supported yet in Cocoton
            style = [NSParagraphStyle defaultParagraphStyle];
        }

        NSArray *markers =
                [[self _darlingLayoutManager] rulerMarkersForTextView: self
                                               paragraphStyle: style
                                                        ruler: ruler];
        [ruler setMarkers: markers];
    }
}

- (void) cut: sender {
    if ([self selectedRange].length > 0) {
        if (![self _delegateChangeTextInRange: [self selectedRange]
                            replacementString: @""])
            return;

        [self writeSelectionToPasteboard: [NSPasteboard generalPasteboard]
                                   types: [self writablePasteboardTypes]];

        [self _replaceCharactersInRange: [self selectedRange] withString: @""];
        [self didChangeText];
    }
}

- (void) copy: sender {
    if ([self selectedRange].length > 0) {
        [self writeSelectionToPasteboard: [NSPasteboard generalPasteboard]
                                   types: [self writablePasteboardTypes]];
        [self writeSelectionToPasteboard: [NSPasteboard pasteboardWithName: @"PRIMARY"]
                                   types: [self writablePasteboardTypes]];
    }
}

- (void) paste: sender {
    id string = nil;

    NSPasteboard *pboard = [NSPasteboard generalPasteboard];
    if (_isRichText) {
        NSData *data = [pboard dataForType: NSRTFPboardType];
        if (data && data.length > 0) {
            string =
                    [[[NSAttributedString alloc] initWithRTF: data
                                          documentAttributes: nil] autorelease];
        }
    }
    if (string == nil) {
        string = [pboard stringForType: NSStringPboardType];
    }
    if ([string length] > 0) {
        if (![self _delegateChangeTextInRange: [self selectedRange]
                            replacementString: string])
            return;

        [self _replaceCharactersInRange: [self selectedRange]
                             withString: string
                    useTypingAttributes: NO];
        [self didChangeText];
    }
}

- (void) selectAll: sender {
    [self setSelectedRange: NSMakeRange(0, [[self string] length])];
}

// NSResponder's select actions: the word, the layout line and the paragraph (with its line terminator) around the selection.
- (void) selectWord: sender {
    NSRange range = [self selectedRange];
    if (range.location == NSNotFound || range.location > [_textStorage length])
        return;
    range = [self selectionRangeForProposedRange: range granularity: NSSelectByWord];
    if (range.location != NSNotFound)
        [self setSelectedRange: range];
}

- (void) selectLine: sender {
    NSRange range = [self selectedRange];
    NSUInteger length = [_textStorage length];
    if (range.location == NSNotFound || range.location > length)
        return;
    if (length == 0)
        return;
    NSUInteger glyph = [[self layoutManager]
            glyphIndexForCharacterAtIndex: range.location < length ? range.location : length - 1];
    NSRange glyphRange = [[self layoutManager] _glyphRangeOfLineContainingGlyph: glyph];
    NSRange lineRange = [[self layoutManager] characterRangeForGlyphRange: glyphRange actualGlyphRange: NULL];
    [self setSelectedRange: lineRange];
}

- (void) selectParagraph: sender {
    NSRange range = [self selectedRange];
    if (range.location == NSNotFound || range.location > [_textStorage length])
        return;
    [self setSelectedRange: [[_textStorage string] paragraphRangeForRange: range]];
}

- (void) _textDidEndWithMovement: (NSInteger) movement {
    if ([_delegate respondsToSelector: @selector(textShouldEndEditing:)]) {
        if ([_delegate textShouldEndEditing: self] == NO) {
            return;
        }
    }
    [_insertionPointTimer invalidate];
    [_insertionPointTimer release];
    _insertionPointTimer = nil;

    NSDictionary *userInfo = [NSDictionary
            dictionaryWithObject: [NSNumber numberWithInt: movement]
                          forKey: @"NSTextMovement"];

    NSNotification *note = [NSNotification
            notificationWithName: NSTextDidEndEditingNotification
                          object: self
                        userInfo: userInfo];

    _didSendTextDidEndNotification = YES;

    [[NSNotificationCenter defaultCenter] postNotification: note];

    _didSendTextDidEndNotification = NO;
}

- (void) insertTab: sender {
    if (_isFieldEditor) {
        [self _textDidEndWithMovement: NSTabTextMovement];
        return;
    }

    if (_rangeForUserCompletion.location != NSNotFound) {
        _userCompletionSelectedItem++;
        if (_userCompletionSelectedItem >= [_userCompletions count])
            _userCompletionSelectedItem = 0;

        [self insertCompletion:
                        [_userCompletions
                                objectAtIndex: _userCompletionSelectedItem]
                forPartialWordRange: _rangeForUserCompletion
                           movement: NSTabTextMovement
                            isFinal: NO];
        return;
    }

    [self insertTabIgnoringFieldEditor: sender];
}

- (void) insertTabIgnoringFieldEditor: sender {
    [self insertText: @"\t"];
}

- (void) insertBacktab: sender {
    if (_isFieldEditor) {
        [self _textDidEndWithMovement: NSBacktabTextMovement];
    }
}

- (void) insertNewline: sender {
    if (_isFieldEditor) {
        [self _textDidEndWithMovement: NSReturnTextMovement];
        return;
    }

    if (_rangeForUserCompletion.location != NSNotFound) {
        [self insertCompletion:
                        [_userCompletions
                                objectAtIndex: _userCompletionSelectedItem]
                forPartialWordRange: _rangeForUserCompletion
                           movement: NSReturnTextMovement
                            isFinal: YES];
        return;
    }

    [self insertNewlineIgnoringFieldEditor: sender];
}

- (void) insertNewlineIgnoringFieldEditor: sender {
    [self insertText: @"\n"];
}

- (void) cancel: sender {
    if (_rangeForUserCompletion.location != NSNotFound) {
        [self insertCompletion: _userCompletionHint
                forPartialWordRange: _rangeForUserCompletion
                           movement: NSCancelTextMovement
                            isFinal: YES];
        return;
    }
}

- (void) cancelOperation: sender {
    if (_rangeForUserCompletion.location != NSNotFound) {
        [self cancel: sender];
        return;
    }
    [_nextResponder tryToPerform: _cmd with: sender];
}

- (void) _setAndScrollToRange: (NSRange) range upstream: (BOOL) upstream {
    [self setSelectedRange: range];
    if (upstream)
        [self scrollRangeToVisible: NSMakeRange(range.location, 0)];
    else
        [self scrollRangeToVisible: NSMakeRange(NSMaxRange(range), 0)];
}

- (void) _setAndScrollToRange: (NSRange) range {
    [self _setAndScrollToRange: range upstream: YES];
}

- (void) moveForward: sender {
    NSRange range = [self selectedRange];

    if (range.length > 0) {
        range.location = NSMaxRange(range);
        range.length = 0;
    } else {
        NSUInteger length = [[self string] length];

        range.location++;
        if (range.location > length)
            range.location = length;
    }

    [self _setAndScrollToRange: range];
}

- (void) moveForwardAndModifySelection: sender {
    NSString *string = [_textStorage string];
    NSUInteger length = [string length];
    NSRange range = [self selectedRange];
    BOOL downstream = (range.location >= _selectionOrigin);

    if (downstream) {
        if (NSMaxRange(range) < length) {
            range.length++;
        }
    } else {
        range.location++;
        range.length--;
    }

    [self _setAndScrollToRange: range upstream: (downstream == NO)];
}

- (void) moveWordForward: sender {
    NSRange range = [self selectedRange];

    if (range.location < [[_textStorage string] length]) {
        range.location = [_textStorage nextWordFromIndex: range.location
                                                 forward: YES];
        range.length = 0;

        [self _setAndScrollToRange: range];
    }
}

- (void) moveWordForwardAndModifySelection: sender {
    NSRange range = [self selectedRange];
    BOOL downstream = (range.location >= _selectionOrigin);

    if (downstream) {
        NSUInteger location = [_textStorage nextWordFromIndex: NSMaxRange(range)
                                                      forward: YES];
        NSUInteger delta = location - NSMaxRange(range);

        range.length += delta;
    } else {
        NSUInteger location = [_textStorage nextWordFromIndex: range.location
                                                      forward: YES];
        NSUInteger delta = location - range.location;

        range.location += delta;
        range.length -= delta;
        if (range.location >= _selectionOrigin) {
            range.location = _selectionOrigin;
            range.length = 0;
        }
    }

    [self _setAndScrollToRange: range upstream: (downstream == NO)];
}

- (void) moveDown: sender {
    NSString *string = [_textStorage string];
    NSUInteger length = [string length];
    NSRange range = [self selectedRange];

    if (_rangeForUserCompletion.location != NSNotFound) {
        if (_userCompletionSelectedItem < [_userCompletions count] - 1)
            _userCompletionSelectedItem++;

        [self insertCompletion:
                        [_userCompletions
                                objectAtIndex: _userCompletionSelectedItem]
                forPartialWordRange: _rangeForUserCompletion
                           movement: NSDownTextMovement
                            isFinal: NO];
        return;
    }

    range.location = NSMaxRange(range);
    range.length = 0;
    if (range.location < length) {
        NSRange line = [[self _darlingLayoutManager]
                _softLineRangeForCharacterAtIndex: range.location];
        NSUInteger max = NSMaxRange(line);

        if (max >= length)
            range.location = length;
        else {
            NSRange nextLine = [[self _darlingLayoutManager]
                    _softLineRangeForCharacterAtIndex: max + 1];
            NSUInteger offset = range.location - line.location;

            range.location = nextLine.location + offset;
            if (range.location >= NSMaxRange(nextLine))
                range.location = NSMaxRange(nextLine);
        }

        [self _setAndScrollToRange: range];
    }
}

- (void) moveDownAndModifySelection: sender {
    NSUInteger length = [[_textStorage string] length];
    NSRange range = [self selectedRange];
    NSUInteger delta;
    BOOL downstream = (range.location >= _selectionOrigin);

    delta = (downstream ? NSMaxRange(range) : range.location);

    if (delta < length) {
        NSRange line =
                [[self _darlingLayoutManager] _softLineRangeForCharacterAtIndex: delta];
        NSUInteger max = NSMaxRange(line);

        if (max >= length)
            delta = length;
        else {
            NSRange nextLine = [[self _darlingLayoutManager]
                    _softLineRangeForCharacterAtIndex: max + 1];
            NSUInteger offset = delta - line.location;

            delta = nextLine.location + offset;
            if (delta >= NSMaxRange(nextLine))
                delta = NSMaxRange(nextLine);
        }
    }
    delta -= (downstream ? NSMaxRange(range) : range.location);

    if (downstream) {
        range.length += delta;
    } else {
        if (delta > range.length) {
            range.location = _selectionOrigin;
            range.length = 0;
        } else {
            range.location += delta;
            range.length -= delta;
        }
    }

    [self _setAndScrollToRange: range upstream: (downstream == NO)];
}

- (void) moveUp: sender {
    NSUInteger length = [[_textStorage string] length];
    NSRange range = [self selectedRange];

    if (_rangeForUserCompletion.location != NSNotFound) {
        if (_userCompletionSelectedItem > 0)
            _userCompletionSelectedItem--;

        [self insertCompletion:
                        [_userCompletions
                                objectAtIndex: _userCompletionSelectedItem]
                forPartialWordRange: _rangeForUserCompletion
                           movement: NSUpTextMovement
                            isFinal: NO];
        return;
    }

    range.length = 0;

    if (range.location <= length) {
        NSRange line = [[self _darlingLayoutManager]
                _softLineRangeForCharacterAtIndex: range.location];

        if (line.location > 0) {
            NSRange prevLine = [[self _darlingLayoutManager]
                    _softLineRangeForCharacterAtIndex: line.location - 1];
            NSUInteger offset = range.location - line.location;

            range.location = prevLine.location + offset;
            if (range.location >= NSMaxRange(prevLine)) {
                if (NSMaxRange(prevLine) == 0)
                    range.location = 0;
                else
                    range.location = NSMaxRange(prevLine) - 1;
            }
        }

        [self _setAndScrollToRange: range];
    }
}

- (void) moveUpAndModifySelection: sender {
    NSUInteger length = [[_textStorage string] length];
    NSRange range = [self selectedRange];
    NSInteger delta;
    BOOL upstream = (NSMaxRange(range) <= _selectionOrigin);

    delta = (upstream ? range.location : NSMaxRange(range));

    if (delta <= length) {
        NSRange line =
                [[self _darlingLayoutManager] _softLineRangeForCharacterAtIndex: delta];

        if (line.location > 0) {
            NSRange prevLine = [[self _darlingLayoutManager]
                    _softLineRangeForCharacterAtIndex: line.location - 1];
            NSUInteger offset = delta - line.location;

            delta = prevLine.location + offset;
            if (delta >= NSMaxRange(prevLine))
                delta = NSMaxRange(prevLine) - 1;
        } else
            delta += line.length;
    }

    delta -= (upstream ? range.location : NSMaxRange(range));
    delta = ABS(delta);

    if (upstream && range.location > 0) {
        range.location -= delta;
        range.length += delta;
    } else if (upstream == NO) {
        if (delta < range.length) {
            range.length -= delta;
        } else {
            range.location = _selectionOrigin;
            range.length = 0;
        }
    }

    [self _setAndScrollToRange: range upstream: upstream];
}

// Returns YES if the location is in a right-to-left paragraph
- (BOOL) _locationIsLeftToRight: (NSUInteger) location {
    BOOL leftToRight = YES;
    NSString *string = [self string];
    NSUInteger length = [string length];
    if (length > 0) {
        // We'll check the bidi direction of the start of the paragraph and use
        // that as our "left" direction That's not great when mixing scripts
        // with different writing directions but that's better than always going
        // left-to-right...

        if (location >= length) {
            location = length - 1;
        }
        NSRange paragraphRange =
                [string paragraphRangeForRange: NSMakeRange(location, 1)];
        // Check the direction for that location
        uint8_t level;
        [[self _darlingLayoutManager]
                 getGlyphsInRange: NSMakeRange(paragraphRange.location, 1)
                           glyphs: NULL
                 characterIndexes: NULL
                glyphInscriptions: NULL
                      elasticBits: NULL
                       bidiLevels: &level];
        leftToRight = (level & 1) == 0;
    }
    return leftToRight;
}

- (void) moveLeft: sender {
    // That really should be more complex than that, because we should actually
    // take the glyphs drawing order into account, which is not just
    // left-to-right or right-to-left
    NSRange range = [self selectedRange];
    if ([self _locationIsLeftToRight: range.location]) {
        [self moveBackward: sender];
    } else {
        [self moveForward: sender];
    }
}

- (void) moveRight: sender {
    // That really should be more complex than that, because we should actually
    // take the glyphs drawing order into account, which is not just
    // left-to-right or right-to-left
    NSRange range = [self selectedRange];
    if ([self _locationIsLeftToRight: range.location]) {
        [self moveForward: sender];
    } else {
        [self moveBackward: sender];
    }
}

- (void) moveBackward: sender {
    NSRange range = [self selectedRange];

    if (range.length > 0)
        range.length = 0;
    else {
        NSUInteger length = [[self string] length];

        range.location--;
        if (range.location > length)
            range.location = 0;
    }

    [self _setAndScrollToRange: range];
}

- (void) moveBackwardAndModifySelection: sender {
    NSRange range = [self selectedRange];
    BOOL upstream = (NSMaxRange(range) <= _selectionOrigin);

    if (upstream) {
        if (range.location > 0) {
            range.location--;
            range.length++;
        }
    } else
        range.length--;

    [self _setAndScrollToRange: range upstream: upstream];
}

- (void) moveWordBackward: sender {
    NSRange range = [self selectedRange];

    if (range.location > 0) {
        if (range.location == [[_textStorage string] length]) // hrm
            range.location--;

        range.location = [_textStorage nextWordFromIndex: range.location
                                                 forward: NO];
        range.length = 0;

        [self _setAndScrollToRange: range];
    }
}

- (void) moveWordBackwardAndModifySelection: sender {
    NSRange range = [self selectedRange];
    BOOL upstream = (NSMaxRange(range) <= _selectionOrigin);

    if (upstream) {
        NSUInteger location = [_textStorage nextWordFromIndex: range.location
                                                      forward: NO];
        NSUInteger delta = range.location - location;

        range.location -= delta;
        range.length += delta;
    } else {
        NSUInteger location = [_textStorage nextWordFromIndex: NSMaxRange(range)
                                                      forward: NO];
        NSUInteger delta = NSMaxRange(range) - location;

        if (delta < range.length)
            range.length -= delta;
        else
            range.length = 0;
    }

    [self _setAndScrollToRange: range upstream: upstream];
}

- (void) moveToBeginningOfDocument: sender {
    [self _setAndScrollToRange: NSMakeRange(0, 0)];
}

- (void) moveToEndOfDocument: sender {
    [self _setAndScrollToRange: NSMakeRange([_textStorage length], 0)];
}

- (void) moveToBeginningOfDocumentAndModifySelection: sender {
    NSUInteger origin = MIN(_selectionOrigin, [_textStorage length]);
    _selectionOrigin = origin;
    [self setSelectedRange: NSMakeRange(0, origin)
                  affinity: NSSelectionAffinityUpstream
            stillSelecting: NO];
    [self scrollRangeToVisible: NSMakeRange(0, 0)];
}

- (void) moveToEndOfDocumentAndModifySelection: sender {
    NSUInteger length = [[_textStorage string] length];
    // The storage can shrink under a selection without resetting the anchor.
    NSUInteger origin = MIN(_selectionOrigin, length);
    [self setSelectedRange: NSMakeRange(origin, length - origin)
                  affinity: NSSelectionAffinityDownstream
            stillSelecting: NO];
    [self scrollRangeToVisible: NSMakeRange(length, 0)];
}

- (void) scrollToBeginningOfDocument: sender {
    NSRect rect = [self frame];

    [self scrollPoint: rect.origin];
}

- (void) scrollToEndOfDocument: sender {
    NSRect rect = [self frame];

    rect.origin.y += rect.size.height;

    [self scrollPoint: rect.origin];
}

- (void) deleteForward: sender {
    NSRange range = [self selectedRange];

    if (range.length > 0) {
        if (![self _delegateChangeTextInRange: range replacementString: @""])
            return;

        [self _replaceCharactersInRange: range withString: @""];
        [self didChangeText];
    } else {
        range.length = 1;

        if (![self _delegateChangeTextInRange: range replacementString: @""])
            return;

        if (NSMaxRange(range) <= [[self string] length]) { // TEST
            [self _replaceCharactersInRange: range
                                 withString: @""
                     allowsTypingCoalescing: YES];
            [self didChangeText];
        }
    }
    [self _setAndScrollToRange: NSMakeRange(range.location, 0)];
}

- (void) deleteBackward: sender {
    NSRange range = [self selectedRange];
    if (range.location == NSNotFound || range.location > [_textStorage length])
        range = NSMakeRange([_textStorage length], 0);

    if (range.length > 0) {

        if (![self _delegateChangeTextInRange: range replacementString: @""])
            return;

        [self _replaceCharactersInRange: range withString: @""];
        [self didChangeText];
    } else {
        if (range.location > 0) {
            range.location--;
            if (![self _delegateChangeTextInRange: NSMakeRange(range.location,
                                                               1)
                                replacementString: @""])
                return;

            [self _replaceCharactersInRange: NSMakeRange(range.location, 1)
                                 withString: @""
                     allowsTypingCoalescing: YES];
            [self didChangeText];
        }
    }
}

// deleteToXXX methods use the kill buffer...
- (void) _appendStringToKillBuffer: (NSString *) string {
    if (_killBufferIsAdditive == YES) {
        if (_killBuffer != nil)
            [_killBuffer appendString: string];
        else
            _killBuffer = [string mutableCopy];
    } else {
        [_killBuffer release];
        _killBuffer = [string copy];
    }
}

// etc
- (BOOL) killBufferIsAdditive {
    return _killBufferIsAdditive;
}

- (void) setKillBufferAdditive: (BOOL) flag {
    _killBufferIsAdditive = flag;
    [_killBuffer release];
    _killBuffer = nil;
}

- (void) deleteToBeginningOfLine: sender {
    NSRange range = [self selectedRange];
    NSRange lineRange = [[self _darlingLayoutManager]
            _softLineRangeForCharacterAtIndex: NSMaxRange(range)];
    NSUInteger delta = range.location - lineRange.location;

    if (range.length == 0) {
        range.location -= delta;
        range.length += delta;
    }

    if (![self _delegateChangeTextInRange: range replacementString: @""])
        return;

    [self _appendStringToKillBuffer: [[_textStorage string]
                                             substringWithRange: range]];
    [self _replaceCharactersInRange: range withString: @""];
    [self didChangeText];
}

- (void) deleteToEndOfLine: sender {
    NSRange range = [self selectedRange];
    NSRange lineRange = [[self _darlingLayoutManager]
            _softLineRangeForCharacterAtIndex: NSMaxRange(range)];
    NSUInteger delta = NSMaxRange(lineRange) - NSMaxRange(range);

    if (range.length ==
        0) // "implemented to delete the selection, if there is one, *OR*
        range.length += delta; // all text to the end of a line...

    if (![self _delegateChangeTextInRange: range replacementString: @""])
        return;

    [self _appendStringToKillBuffer: [[_textStorage string]
                                             substringWithRange: range]];
    [self _replaceCharactersInRange: range withString: @""];
    [self didChangeText];
}

- (void) deleteToBeginningOfParagraph: sender {
    NSRange range = [self selectedRange];
    NSRange lineRange = [[_textStorage string] lineRangeForRange: range];
    NSUInteger delta = range.location - lineRange.location;

    // i'm not killing the newline here, not sure how this should work.
    if (range.length == 0) {
        range.location -= delta;
        range.length += delta;
    }

    if (![self _delegateChangeTextInRange: range replacementString: @""])
        return;

    [self _appendStringToKillBuffer: [[_textStorage string]
                                             substringWithRange: range]];
    [self _replaceCharactersInRange: range withString: @""];
    [self didChangeText];
}

- (void) deleteToEndOfParagraph: sender {
    NSRange range = [self selectedRange];
    NSRange lineRange = [[_textStorage string] lineRangeForRange: range];
    NSUInteger max = NSMaxRange(lineRange);

    if (max != lineRange.location && max != [[_textStorage string] length])
        max--;

    // i'm not killing the newline here, not sure how this should work.
    if (range.length == 0)
        range.length += (NSMaxRange(lineRange) - NSMaxRange(range)) - 1;

    if (![self _delegateChangeTextInRange: range replacementString: @""])
        return;

    [self _appendStringToKillBuffer: [[_textStorage string]
                                             substringWithRange: range]];
    [self _replaceCharactersInRange: range withString: @""];
    [self didChangeText];
}

// deleteToMark: is 5th and final kill-buffer-aware method (marks aren't
// implemented..)
// .. n.b. it doesn't make a lot of sense to me that deleteWordXXX doesn't use
// the kill buffer, but whatever...

- (void) yank: sender {
    if (_killBuffer != nil) {
        [self insertText: _killBuffer];

        if (_killBufferIsAdditive == YES) {
            [_killBuffer release];
            _killBuffer = nil;
        }
    }
}

- (void) deleteWordBackward: sender {
    NSRange range = [self selectedRange];
    NSUInteger nextWord = [_textStorage nextWordFromIndex: range.location
                                                  forward: NO];

    if (range.length == 0) {
        NSUInteger delta = range.location - nextWord;

        range.location -= delta;
        range.length += delta;
    }

    if (![self _delegateChangeTextInRange: range replacementString: @""])
        return;

    [self _replaceCharactersInRange: range withString: @""];
    [self didChangeText];
}

- (void) deleteWordForward: sender {
    NSRange range = [self selectedRange];
    NSUInteger nextWord = [_textStorage nextWordFromIndex: range.location
                                                  forward: YES];

    if (range.length == 0 && nextWord <= [[_textStorage string] length]) {
        NSUInteger delta = nextWord - range.location;

        range.length += delta;
    }

    if (![self _delegateChangeTextInRange: range replacementString: @""])
        return;

    [self _replaceCharactersInRange: range withString: @""];
    [self didChangeText];
}

- (void) clear: sender {
    [self deleteBackward: sender];
}

- (void) moveToBeginningOfLine: sender {
    NSLayoutManager *layoutManager = [self _darlingLayoutManager];
    NSRange range = [layoutManager
            _softLineRangeForCharacterAtIndex: [self selectedRange].location];

    [self _setAndScrollToRange: NSMakeRange(range.location, 0)];
}

- (void) moveToBeginningOfLineAndModifySelection: sender {
    NSRange selectedRange = [self selectedRange];
    NSRange lineRange;
    NSUInteger index;
    BOOL upstream = NO;

    if (NSMaxRange(selectedRange) <= _selectionOrigin) {
        upstream = YES;
        index = selectedRange.location;
    } else
        index = NSMaxRange(selectedRange);

    lineRange = [[self _darlingLayoutManager] _softLineRangeForCharacterAtIndex: index];

    if (upstream) {
        NSUInteger delta = selectedRange.location - lineRange.location;

        selectedRange.location -= delta;
        selectedRange.length += delta;
    } else {
        int delta = NSMaxRange(selectedRange) - NSMaxRange(lineRange);

        if (delta > 0 && delta < selectedRange.length)
            selectedRange.length -= delta;
        else
            selectedRange.length = 0;
    }

    [self _setAndScrollToRange: selectedRange upstream: upstream];
}

- (void) moveToEndOfLine: sender {
    NSLayoutManager *layoutManager = [self _darlingLayoutManager];
    NSRange range = [layoutManager
            _softLineRangeForCharacterAtIndex: [self selectedRange].location];

    [self _setAndScrollToRange: NSMakeRange(NSMaxRange(range), 0)];
}

- (void) moveToEndOfLineAndModifySelection: sender {
    NSRange selectedRange = [self selectedRange];
    NSRange lineRange;
    NSUInteger index;
    BOOL downstream = NO;

    if (selectedRange.location >= _selectionOrigin) {
        downstream = YES;
        index = NSMaxRange(selectedRange);
    } else
        index = selectedRange.location;

    lineRange = [[self _darlingLayoutManager] _softLineRangeForCharacterAtIndex: index];

    if (downstream) {
        NSUInteger delta = NSMaxRange(lineRange) - NSMaxRange(selectedRange);

        selectedRange.length += delta;
    } else {
        int delta = NSMaxRange(lineRange) - selectedRange.location;

        if (delta > 0 && delta < selectedRange.length) {
            selectedRange.location += delta;
            selectedRange.length -= delta;
        } else {
            selectedRange.location = _selectionOrigin;
            selectedRange.length = 0;
        }
    }

    [self _setAndScrollToRange: selectedRange upstream: (downstream == NO)];
}

- (void) moveToBeginningOfParagraph: sender {
    // was moveToBeginningOfLine
    NSString *string = [_textStorage string];
    NSRange range = [self selectedRange];
    NSRange lineRange = [string lineRangeForRange: range];

    [self _setAndScrollToRange: NSMakeRange(lineRange.location, 0)];
}

- (void) moveParagraphBackwardAndModifySelection: sender {
    NSRange range = [self selectedRange];
    BOOL upstream = (NSMaxRange(range) <= _selectionOrigin);

    if (upstream) {
        NSRange lineRange;
        NSUInteger delta = 0;

        lineRange = [[_textStorage string]
                lineRangeForRange: NSMakeRange(range.location, 0)];

        // ugh. newlines screw up the lineRangeForRange calculation.
        if (lineRange.location == range.location && range.location > 0)
            lineRange = [[_textStorage string]
                    lineRangeForRange: NSMakeRange(range.location - 1, 0)];

        delta = range.location - lineRange.location;

        range.location -= delta;
        range.length += delta;
    } else {
        NSRange lineRange = [[_textStorage string]
                lineRangeForRange: NSMakeRange(NSMaxRange(range) - 1, 0)];
        NSUInteger delta = NSMaxRange(range) - lineRange.location;

        if (delta < range.length)
            range.length -= delta;
        else
            range.length = 0;
    }

    [self _setAndScrollToRange: range upstream: upstream];
}

- (void) moveToEndOfParagraph: sender {
    // was moveToEndOfLine
    NSString *string = [_textStorage string];
    NSRange range = [self selectedRange];
    NSRange lineRange = [string lineRangeForRange: range];
    NSUInteger max = NSMaxRange(lineRange);

    if (max != lineRange.location && max != [string length])
        max--;

    [self _setAndScrollToRange: NSMakeRange(max, 0)];
}

- (void) moveParagraphForwardAndModifySelection: sender {
    NSRange range = [self selectedRange];
    BOOL downstream = range.location >= _selectionOrigin;

    if (downstream) {
        NSRange lineRange = [[_textStorage string]
                lineRangeForRange: NSMakeRange(NSMaxRange(range), 0)];
        NSUInteger delta = NSMaxRange(lineRange) - NSMaxRange(range);

        range.length += delta;
    } else {
        NSRange lineRange = [[_textStorage string]
                lineRangeForRange: NSMakeRange(range.location, 0)];
        NSUInteger delta = NSMaxRange(lineRange) - range.location;

        if (delta < range.length) {
            range.location += delta;
            range.length -= delta;
        } else {
            range.location = _selectionOrigin;
            range.length = 0;
        }
    }

    [self _setAndScrollToRange: range upstream: (downstream == NO)];
}

- (void) centerSelectionInVisibleArea: sender {
    [self scrollRangeToVisible: [self selectedRange]];
}

/* Hmm: While the spec says: "scroll the receiver up (or forward) one page in
 * its scroll view, also moving the insertion point to the top of the newly
 * displayed page.", Apple's implementation (at least in PB and TextEdit) does
 * exactly the opposite. I'm following the behavior that makes the Most Sense To
 * Me. (dwy) */
- (void) scrollPageUp: sender {
    NSRect rect = [self visibleRect];

    rect.origin.y -= rect.size.height;
    [self scrollPoint: rect.origin];
}

- (NSUInteger) glyphIndexForPoint: (NSPoint) point
        fractionOfDistanceThroughGlyph: (CGFloat *) fraction
{
    point.x -= _textContainerInset.width;
    point.y -= _textContainerInset.height;

    return [[self _darlingLayoutManager] glyphIndexForPoint: point
                                    inTextContainer: _textContainer
                     fractionOfDistanceThroughGlyph: fraction];
}

- (void) pageUp: sender {
    NSRect rect;
    NSRange range;
    CGFloat fraction;

    [self scrollPageUp: sender];

    rect = [self visibleRect];
    range.location =
            [self glyphIndexForPoint: NSMakePoint(NSMinX(rect), NSMinY(rect))
                    fractionOfDistanceThroughGlyph: &fraction];
    range.length = 0;

    [self _setAndScrollToRange: range];
}

- (void) pageUpAndModifySelection: sender {
    NSRect rect;
    NSRange range = [self selectedRange];
    NSUInteger location;
    CGFloat fraction;
    BOOL upstream;

    [self scrollPageUp: sender];

    rect = [self visibleRect];
    location = [self glyphIndexForPoint: NSMakePoint(NSMinX(rect), NSMinY(rect))
            fractionOfDistanceThroughGlyph: &fraction];

    upstream = (NSMaxRange(range) <= _selectionOrigin);
    if (upstream) {
        NSUInteger delta = range.location - location;

        range.location -= delta;
        range.length += delta;
    } else {
        int delta = NSMaxRange(range) - location;

        if (delta > 0 && delta < range.length) {
            range.length -= delta;
        } else {
            range.length = 0;
        }
    }

    [self _setAndScrollToRange: range upstream: upstream];
}

- (void) scrollPageDown: sender {
    NSRect rect = [self visibleRect];

    rect.origin.y += rect.size.height;
    [self scrollPoint: rect.origin];
}

- (void) pageDown: sender {
    NSString *string = [_textStorage string];
    NSRect rect;
    NSRange range;
    CGFloat fraction;

    [self scrollPageDown: sender];

    rect = [self visibleRect];
    range.location =
            [self glyphIndexForPoint: NSMakePoint(NSMinX(rect), NSMaxY(rect))
                    fractionOfDistanceThroughGlyph: &fraction];
    if (range.location == 0)
        range.location = [string length];
    range.length = 0;

    [self _setAndScrollToRange: range];
}

- (void) pageDownAndModifySelection: sender {
    NSRect rect;
    NSRange range = [self selectedRange];
    NSUInteger location;
    CGFloat fraction;
    BOOL downstream;

    [self scrollPageDown: sender];

    rect = [self visibleRect];
    location = [self glyphIndexForPoint: NSMakePoint(NSMinX(rect), NSMaxY(rect))
            fractionOfDistanceThroughGlyph: &fraction];

    downstream = (range.location >= _selectionOrigin);
    if (downstream) {
        NSUInteger delta = location - NSMaxRange(range);

        range.length += delta;
    } else {
        int delta = location - range.location;

        if (delta > 0 && delta < range.length) {
            range.location += delta;
            range.length -= delta;
        } else {
            range.location = _selectionOrigin;
            range.length = 0;
        }
    }

    [self _setAndScrollToRange: range upstream: (downstream == NO)];
}

- (void) transpose: sender {
    NSString *string = [_textStorage string];
    NSRange range = [self selectedRange];

    if (range.length > 0)
        return;

    if (range.location > 0 && NSMaxRange(range) < [string length]) {
        NSString *a, *b;

        a = [string substringWithRange: NSMakeRange(range.location, 1)];
        b = [string substringWithRange: NSMakeRange(range.location - 1, 1)];

        NSString *transposed = [b stringByAppendingString: a];

        if (![self _delegateChangeTextInRange: NSMakeRange(range.location - 1,
                                                           2)
                            replacementString: transposed])
            return;

        [self _replaceCharactersInRange: NSMakeRange(range.location - 1, 2)
                             withString: transposed
                    useTypingAttributes: NO];
        [self _setAndScrollToRange: NSMakeRange(range.location + 1, 0)];
    }
}

// ??? unclear as to how this works, seems to only make sense to me when on
// whitespace should ask _delegateChangeTextInRange:replacementString: and use
// _replaceCharactersInRange:withString:
- (void) transposeWords: sender {
    NSString *string = [_textStorage string];
    NSRange range = [self selectedRange];
    NSUInteger nextWord, previousWord;
    NSString *a, *b, *space;

    if (range.length > 0 || range.location == [string length])
        return;

    if ([[NSCharacterSet whitespaceCharacterSet]
                characterIsMember: [string characterAtIndex: range.location]] ==
        NO)
        return;

    space = [string substringWithRange: NSMakeRange(range.location, 1)];
    [self replaceCharactersInRange: NSMakeRange(range.location, 1)
                        withString: @""];

    nextWord = [_textStorage nextWordFromIndex: range.location forward: YES];
    previousWord = [_textStorage nextWordFromIndex: range.location forward: NO];

    a = [string substringWithRange: NSMakeRange(previousWord,
                                                range.location - previousWord)];
    b = [string substringWithRange: NSMakeRange(range.location,
                                                nextWord - range.location)];
    [self replaceCharactersInRange: NSMakeRange(previousWord,
                                                nextWord - previousWord)
                        withString: @""];

    [self replaceCharactersInRange: NSMakeRange(previousWord, 0) withString: b];
    [self replaceCharactersInRange: NSMakeRange(previousWord + [b length], 0)
                        withString: space];
    [self replaceCharactersInRange: NSMakeRange(previousWord + [b length] + 1,
                                                0)
                        withString: a];

    [self _setAndScrollToRange: NSMakeRange(nextWord + 1, 0)];
}

- (void) complete: sender {
    if (_rangeForUserCompletion.location !=
        NSNotFound) { // we're already in completion mode
        NSLog(@"userCompletion STATE MISMATCH!!!");
        return;
    }

    _rangeForUserCompletion = [self rangeForUserCompletion];
    _userCompletionHint = [[[_textStorage string]
            substringWithRange: _rangeForUserCompletion] retain];
    _userCompletions =
            [[self completionsForPartialWordRange: _rangeForUserCompletion
                              indexOfSelectedItem: &_userCompletionSelectedItem]
                    retain];

    if ([_userCompletions count] == 0) {
        [self endUserCompletion];
        NSBeep();
        return;
    }

    // Hmm, what should be the initial text movement for the completion editor?
    // Docs are unclear
    [self insertCompletion: [_userCompletions
                                    objectAtIndex: _userCompletionSelectedItem]
            forPartialWordRange: _rangeForUserCompletion
                       movement: NSOtherTextMovement
                        isFinal: NO];
}

- (void) endUserCompletion {
    _rangeForUserCompletion = NSMakeRange(NSNotFound, 0);
    [_userCompletionHint release];
    _userCompletionHint = nil;
    [_userCompletions release];
    _userCompletions = nil;
}

- (void) toggleRuler: sender {
    BOOL flag = ![self usesRuler];

    [self setUsesRuler: flag];
    [self setRulerVisible: flag];

    [self updateRuler];

    if ([sender isKindOfClass: [NSMenuItem class]]) {
        if (flag) {
            [sender setTitle: NSLocalizedStringFromTableInBundle(
                                      @"Hide Ruler", nil,
                                      [NSBundle bundleForClass: [NSTextView
                                                                        class]],
                                      @"Hide the page ruler")];
        } else {
            [sender setTitle: NSLocalizedStringFromTableInBundle(
                                      @"Show Ruler", nil,
                                      [NSBundle bundleForClass: [NSTextView
                                                                        class]],
                                      @"Show the page ruler")];
        }
    }
}

- (void) copyRuler: sender {
    NSUnimplementedMethod();
}

- (void) pasteRuler: sender {
    NSUnimplementedMethod();
}

// NSText

- delegate {
    return _delegate;
}

- (NSString *) string {
    return [_textStorage string];
}

- (NSData *) RTFFromRange: (NSRange) range {
    return [NSRichTextWriter dataWithAttributedString: _textStorage
                                                range: range];
}

- (NSData *) RTFDFromRange: (NSRange) range {
    return [NSRichTextWriter dataWithAttributedString: _textStorage
                                                range: range];
}

- (BOOL) isEditable {
    return _isEditable;
}

- (BOOL) isSelectable {
    return _isSelectable;
}

- (BOOL) isRichText {
    return _isRichText;
}

- (BOOL) isFieldEditor {
    return _isFieldEditor;
}

- (NSFont *) font {
    return _font;
}

- (NSTextAlignment) alignment {
    return _textAlignment;
}

- (NSColor *) textColor {
    return _textColor;
}

- (BOOL) drawsBackground {
    return _drawsBackground;
}

- (NSColor *) backgroundColor {
    return _backgroundColor;
}

- (BOOL) isHorizontallyResizable {
    return _isHorizontallyResizable;
}

- (BOOL) isVerticallyResizable {
    return _isVerticallyResizable;
}

- (NSSize) maxSize {
    return _maxSize;
}

- (NSSize) minSize {
    return _minSize;
}

- (NSRange) selectedRange {
    if ([_selectedRanges count] == 0)
        return NSMakeRange(0, 0);

    return [[_selectedRanges objectAtIndex: 0] rangeValue];
}

- (void) setDelegate: delegate {
    if (delegate == _delegate)
        return;

    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    struct {
        SEL selector;
        NSString *name;
    } notes[] = {
            {@selector(textDidBeginEditing:),
             NSTextDidBeginEditingNotification},
            {@selector(textDidEndEditing:), NSTextDidEndEditingNotification},
            {@selector(textDidChange:), NSTextDidChangeNotification},
            {@selector(textViewDidChangeSelection:),
             NSTextViewDidChangeSelectionNotification},
            {NULL, nil}};
    int i;

    if (_delegate != nil)
        for (i = 0; notes[i].selector != NULL; i++)
            [center removeObserver: _delegate name: notes[i].name object: self];

    _delegate = delegate;

    for (i = 0; notes[i].selector != NULL; i++)
        if ([_delegate respondsToSelector: notes[i].selector])
            [center addObserver: _delegate
                       selector: notes[i].selector
                           name: notes[i].name
                         object: self];
}

- (void) setString: (NSString *) string {
    if (![self _delegateChangeTextInRange: NSMakeRange(0, [_textStorage length])
                        replacementString: string])
        return;

    [self _replaceCharactersInRange: NSMakeRange(0, [_textStorage length])
                         withString: string];
    // this does not didChangeText
}

- (void) updateFontPanel {
    if ([self usesFontPanel] == NO) {
        return;
    }

    NSRange selectedRange = [self selectedRange];
    if (selectedRange.length == 0) {
        // Use the font from the typing attributes
        NSFont *font = [_typingAttributes objectForKey: NSFontAttributeName];
        if (font) {
            [[NSFontManager sharedFontManager] setSelectedFont: font
                                                    isMultiple: NO];
        }
    } else if (selectedRange.location < [_textStorage length]) {
        // Use the font at the selection point and check if the selection is
        // using any other font
        NSRange effectiveRange;
        NSFont *font = [_textStorage attribute: NSFontAttributeName
                                       atIndex: selectedRange.location
                         longestEffectiveRange: &effectiveRange
                                       inRange: selectedRange];
        BOOL isMultiple =
                NSMaxRange(effectiveRange) < NSMaxRange(selectedRange);
        if (font) {
            [[NSFontManager sharedFontManager] setSelectedFont: font
                                                    isMultiple: isMultiple];
        }
    }
}

// Update the typing attributes according to the current selection
- (void) _updateTypingAttributes {
    if (_isRichText == NO) {
        NSMutableParagraphStyle *style =
                [[[NSParagraphStyle defaultParagraphStyle] mutableCopy]
                        autorelease];
        [style setAlignment: _textAlignment];
        NSFont *font = _font ?: [NSFont userFontOfSize: 0];
        NSMutableDictionary *attributes =
                [NSMutableDictionary dictionaryWithObject: style
                                                   forKey: NSParagraphStyleAttributeName];
        if (font != nil)
            [attributes setObject: font forKey: NSFontAttributeName];
        if ([attributes isEqualToDictionary: [self typingAttributes]] == NO) {
            [self setTypingAttributes: attributes];
        }
        return;
    }
    // Update the typing attributes according to the start point of the
    // selection if the current string isn't empty
    int length = [[self textStorage] length];
    if (length > 0) {
        int rangeLength = 0;
        NSArray *ranges = [self selectedRanges];
        if ([ranges count] && length) {
            int min = length + 1;
            for (int i = 0; i < [ranges count]; ++i) {
                NSRange range = [[ranges objectAtIndex: i] rangeValue];
                if (range.location < min) {
                    min = range.location;
                    rangeLength = range.length;
                }
            }
            if (min > 0 && rangeLength == 0) {
                // Use attributes of the char just before the insertion point
                // when we just have an insert point
                min = min - 1;
            }
            if (min >= 0 && min < length) {
                NSDictionary *attributes =
                        [[self textStorage] attributesAtIndex: min
                                               effectiveRange: NULL];
                if (attributes &&
                    [attributes isEqualToDictionary: [self typingAttributes]] ==
                            NO) {
                    [self setTypingAttributes: attributes];
                }
            }
        }
        [self updateFontPanel];
    }
}

// Should this be related to typingAttributes somehow?
- (NSDictionary *) _stringAttributes {
    NSMutableDictionary *result = [NSMutableDictionary dictionary];
    NSFont *font = _font ?: [NSFont userFontOfSize: 0];
    if (font != nil)
        [result setObject: font forKey: NSFontAttributeName];
    if (_textColor != nil)
        [result setObject: _textColor forKey: NSForegroundColorAttributeName];
    return result;
}

// Records the attributes of the range for undo, as one step; call it before changing them. An empty range changes nothing,
// so there is nothing to record (recording asks the storage for attributes at the start of the range, which an empty storage
// does not have).
- (void) _registerAttributesUndoForRange: (NSRange) range {
    if (_allowsUndo && self.undoManager && range.length > 0) {
        [self breakUndoCoalescing];

        NSUndoSetAttributes *undoSetAttributes = [[[NSUndoSetAttributes alloc]
                initWithAffectedRange: range
                        layoutManager: [self _darlingLayoutManager]
                          undoManager: self.undoManager] autorelease];
        [[self.undoManager prepareWithInvocationTarget: undoSetAttributes]
                undoRedo: self.textStorage];
    }
}

// Add attributes with undo support
- (void) _addAttributes: (NSDictionary *) attributes range: (NSRange) range {
    [self _registerAttributesUndoForRange: range];
    [[self textStorage] addAttributes: attributes range: range];
}

- (void) _addAttribute: (NSString *) key
                 value: (id) value
                 range: (NSRange) range
{
    NSDictionary *attributes = [NSDictionary dictionaryWithObject: value
                                                           forKey: key];
    [self _addAttributes: attributes range: range];
}

// Remove attributes with undo support
- (void) _removeAttribute: (NSString *) key range: (NSRange) range {
    [self _registerAttributesUndoForRange: range];
    [[self textStorage] removeAttribute: key range: range];
}

- (void) replaceCharactersInRange: (NSRange) range
                       withString: (NSString *) string
{
    if (![self _delegateChangeTextInRange: range replacementString: string])
        return;

    [self _replaceCharactersInRange: range
                         withString: string
                useTypingAttributes: NO];
}

// Replace characters with undo support (and with coalescing typing events if
// allowsTypingCoalescing is YES and _processingKeyEvent is YES
- (void) _replaceCharactersInRange: (NSRange) range
                        withString: (id) string
               useTypingAttributes: (BOOL) useTypingAttributes
            allowsTypingCoalescing: (BOOL) allowsTypingCoalescing
{
    if (range.location == NSNotFound || range.location > [_textStorage length])
        range = NSMakeRange([_textStorage length], 0);
    if (range.location + range.length > [_textStorage length])
        range.length = [_textStorage length] - range.location;

    NSUndoManager *undoManager = [self undoManager];

    if (_firstResponderButNotEditingYet) {
        [[NSNotificationCenter defaultCenter]
                postNotificationName: NSTextDidBeginEditingNotification
                              object: self];
        _firstResponderButNotEditingYet = NO;
    }

    if (_allowsUndo) {
        if (_processingKeyEvent && allowsTypingCoalescing) {
            if (_undoTyping) {
                // Try first to coaelesce with current undo typing object
                if ([_undoTyping
                            coalesceAffectedRange: range
                                 replacementRange: NSMakeRange(range.location,
                                                               [string length])
                                    selectedRange: [self selectedRange]
                                             text: _textStorage] == NO) {
                    [self breakUndoCoalescing];
                }
            }
            if (_undoTyping == nil) {
                _undoTyping = [[NSUndoTyping alloc]
                        initWithAffectedRange: range
                                layoutManager: [self _darlingLayoutManager]
                                  undoManager: self.undoManager
                             replacementRange: NSMakeRange(range.location,
                                                           [string length])];
                [[self.undoManager prepareWithInvocationTarget: _undoTyping]
                        undoRedo: self.textStorage];
            }
        } else {
            [self breakUndoCoalescing];

            NSUndoReplaceCharacters *replace = [[[NSUndoReplaceCharacters alloc]
                    initWithAffectedRange: range
                            layoutManager: [self _darlingLayoutManager]
                              undoManager: self.undoManager
                         replacementRange: NSMakeRange(range.location,
                                                       [string length])]
                    autorelease];
            [[self.undoManager prepareWithInvocationTarget: replace]
                    undoRedo: self.textStorage];
        }
    }
    if (_isRichText) {
        NSAttributedString *attrString = nil;
        // Use the typing attributes for the inserted string
        if ([string isKindOfClass: [NSAttributedString class]]) {
            attrString = string;
            if (useTypingAttributes) {
                // We're going to merge the attributes
                NSMutableAttributedString *mutableAttrString =
                        [[string mutableCopy] autorelease];
                [mutableAttrString
                        addAttributes: [self typingAttributes]
                                range: NSMakeRange(0, [string length])];
                attrString = mutableAttrString;
            }
        } else {
            attrString = [[[NSAttributedString alloc]
                    initWithString: string
                        attributes: [self typingAttributes]] autorelease];
        }
        [_textStorage replaceCharactersInRange: range
                          withAttributedString: attrString];
    } else {
        // Even though we're not rich text we have to set the typing attributes
        // if we want the layout manager to honor the font settings of this text
        // view. If the layout manager doesn't find a font in the attributed
        // string it'll substitute 12 pt Arial causing layout trouble for mini
        // text fields and other woe.
        if ([string isKindOfClass: [NSAttributedString class]]) {
            NSAttributedString *str = (NSAttributedString *) string;
            string = [str string];
        }
        NSAttributedString *attrString = [[[NSAttributedString alloc]
                initWithString: string
                    attributes: [self typingAttributes]] autorelease];
        [_textStorage replaceCharactersInRange: range
                          withAttributedString: attrString];
    }

    // TODO: this needs to be optimized to check the changed range expanded
    // (probably to paragraphs)
    [self _continuousSpellCheckWithInvalidatedRange: NSMakeRange(
                                                             range.location,
                                                             [string length])];

    [self setSelectedRange: NSMakeRange(range.location + [string length], 0)];
}

- (void) _replaceCharactersInRange: (NSRange) range withString: (id) string {
    [self _replaceCharactersInRange: range
                         withString: string
                useTypingAttributes: YES
             allowsTypingCoalescing: NO];
}

- (void) _replaceCharactersInRange: (NSRange) range
                        withString: (id) string
               useTypingAttributes: (BOOL) useTypingAttributes
{
    [self _replaceCharactersInRange: range
                         withString: string
                useTypingAttributes: useTypingAttributes
             allowsTypingCoalescing: NO];
}

- (void) _replaceCharactersInRange: (NSRange) range
                        withString: (id) string
            allowsTypingCoalescing: (BOOL) allowsTypingCoalescing
{
    [self _replaceCharactersInRange: range
                         withString: string
                useTypingAttributes: YES
             allowsTypingCoalescing: allowsTypingCoalescing];
}

- (BOOL) readRTFDFromFile: (NSString *) path {
    NSAttributedString *contents =
            [NSRichTextReader attributedStringWithContentsOfFile: path];

    // Missing or unreadable file: report failure and keep the current text.
    if (contents == nil)
        return NO;

    [_textStorage setAttributedString: contents];
    return YES;
}

- (void) replaceCharactersInRange: (NSRange) range withRTF: (NSData *) rtf {
    NSAttributedString *astring =
            [NSRichTextReader attributedStringWithData: rtf];

    if (![self _delegateChangeTextInRange: range
                        replacementString: [astring string]])
        return;

    [self _replaceCharactersInRange: range
                         withString: astring
                useTypingAttributes: NO];
    [self setSelectedRange: NSMakeRange(range.location + [astring length], 0)];
}

- (void) replaceCharactersInRange: (NSRange) range withRTFD: (NSData *) rtfd {
    NSAttributedString *astring =
            [NSRichTextReader attributedStringWithData: rtfd];

    if (![self _delegateChangeTextInRange: range
                        replacementString: [astring string]])
        return;

    [self _replaceCharactersInRange: range
                         withString: astring
                useTypingAttributes: NO];
    [self setSelectedRange: NSMakeRange(range.location + [astring length], 0)];
}

- (void) setEditable: (BOOL) flag {
    _isEditable = flag;
}

- (void) setSelectable: (BOOL) flag {
    _isSelectable = flag;
}

- (void) setRichText: (BOOL) flag {
    _isRichText = flag;
}

- (void) setFieldEditor: (BOOL) flag {
    _isFieldEditor = flag;
}

- (void) setFont: (NSFont *) font {
    [font retain];
    [_font release];
    _font = font;
    NSRange allRange = NSMakeRange(0, [[self textStorage] length]);
    if (_font != nil)
        [self _addAttribute: NSFontAttributeName value: _font range: allRange];
    else
        [self _removeAttribute: NSFontAttributeName range: allRange];
    [self _updateTypingAttributes];
}

- (void) setFont: (NSFont *) font range: (NSRange) range {
    if (NSMaxRange(range) >= [[self textStorage] length]) {
        [font retain];
        [_font release];
        _font = font;
    }
    if (font != nil)
        [self _addAttribute: NSFontAttributeName value: font range: range];
    else
        [self _removeAttribute: NSFontAttributeName range: range];
    [self _updateTypingAttributes];
}

- (NSRange) _rangeForSelectedParagraph {
    if (!_isRichText)
        return NSMakeRange(0, [[self textStorage] length]);
    else {
        NSRange range = [self selectedRange];

        return [[[self textStorage] string] paragraphRangeForRange: range];
    }
}

// Sets the alignment of the paragraph styles in the range, each on a copy of its own style: lists, indents and spacing of a
// paragraph stay as they are. An empty range (the empty last paragraph) has no style to change, so only the typing attributes
// get the alignment.
- (void) _setAlignment: (NSTextAlignment) alignment range: (NSRange) range {
    NSTextStorage *storage = [self textStorage];

    if (range.length > 0) {
        // Collected first: the runs are read from the storage, which the edits below change.
        NSMutableArray *changes = [NSMutableArray array];
        [storage enumerateAttribute: NSParagraphStyleAttributeName
                            inRange: range
                            options: 0
                         usingBlock: ^(id value, NSRange runRange, BOOL *stop) {
                             NSMutableParagraphStyle *style = [[(value ? value : [NSParagraphStyle defaultParagraphStyle])
                                     mutableCopy] autorelease];
                             [style setAlignment: alignment];
                             [changes addObject: @[ [NSValue valueWithRange: runRange], style ]];
                         }];

        [self _registerAttributesUndoForRange: range];
        [storage beginEditing];
        @try {
            for (NSArray *change in changes) {
                [storage addAttribute: NSParagraphStyleAttributeName
                                value: change[1]
                                range: [change[0] rangeValue]];
            }
        } @finally {
            [storage endEditing];
        }
    }

    // This method is always been called with the selected range - so update the
    // typing attributes with that
    NSMutableDictionary *attributes = [[[self typingAttributes] mutableCopy] autorelease];
    if (attributes == nil) {
        attributes = [NSMutableDictionary dictionary];
    }
    NSParagraphStyle *typingStyle = [attributes objectForKey: NSParagraphStyleAttributeName];
    NSMutableParagraphStyle *style =
            [[(typingStyle ? typingStyle : [NSParagraphStyle defaultParagraphStyle]) mutableCopy] autorelease];
    [style setAlignment: alignment];
    [attributes setObject: style forKey: NSParagraphStyleAttributeName];
    [self setTypingAttributes: attributes];
}

- (void) setAlignment: (NSTextAlignment) alignment {
    [self _setAlignment: alignment
                  range: NSMakeRange(0, [[self textStorage] length])];
    _textAlignment = alignment;
}

- (void) setTextColor: (NSColor *) color {
    color = [color copy];
    [_textColor release];
    _textColor = color;
    [self setTextColor: _textColor
                 range: NSMakeRange(0, [[self textStorage] length])];

    [self _updateTypingAttributes];
}

- (void) setTextColor: (NSColor *) color range: (NSRange) range {
    if (color == nil)
        [self _removeAttribute: NSForegroundColorAttributeName range: range];
    else
        [self _addAttribute: NSForegroundColorAttributeName
                      value: color
                      range: range];

    [self _updateTypingAttributes];
}

- (void) setDrawsBackground: (BOOL) flag {
    _drawsBackground = flag;
}

- (void) setBackgroundColor: (NSColor *) color {
    color = [color copy];
    [_backgroundColor release];
    _backgroundColor = color;
}

- (void) setHorizontallyResizable: (BOOL) flag {
    _isHorizontallyResizable = flag;
    [_textContainer setWidthTracksTextView: flag];
}

- (void) setVerticallyResizable: (BOOL) flag {
    _isVerticallyResizable = flag;
    [_textContainer setHeightTracksTextView: flag];
}

- (void) setMaxSize: (NSSize) size {
    _maxSize = size;
}

- (void) setMinSize: (NSSize) size {
    _minSize = size;
}

- (void) setSelectedRange: (NSRange) range {
    [self setSelectedRange: range
                  affinity: _selectionAffinity
            stillSelecting: NO];
}

- (NSSize) _textContainerSizeForViewSize: (NSSize) size {
    return NSMakeSize(size.width - _textContainerInset.width * 2,
                      size.height - _textContainerInset.height * 2);
}

// This should be done in NSTextContainer with notifications
- (void) _configureTextContainerSize {
    NSSize containerSize = [[self textContainer] containerSize];
    NSSize insetSize = [self _textContainerSizeForViewSize: [self bounds].size];

    if ([self isHorizontallyResizable] == NO)
        containerSize.width = insetSize.width;

    if ([self isVerticallyResizable] == NO)
        containerSize.height = insetSize.height;

    [[self textContainer] setContainerSize: containerSize];
}

- (void) sizeToFit {
    NSRect usedRect, extraRect;
    NSSize size;

    [self _configureTextContainerSize];

    usedRect = [[self _darlingLayoutManager]
            usedRectForTextContainer: [self textContainer]];
    extraRect = [[self _darlingLayoutManager] extraLineFragmentUsedRect];
    if (!NSEqualRects(extraRect, NSZeroRect)) {
        extraRect.size.width = NSMaxX(usedRect) - NSMinX(extraRect);
        usedRect = NSUnionRect(usedRect, extraRect);
    }
    // Used rects start after the left padding; add the right one too.
    size.width = NSMaxX(usedRect) + [[self textContainer] lineFragmentPadding] +
                 _textContainerInset.width * 2;
    size.height = usedRect.size.height + _textContainerInset.height * 2;

    if (![self isHorizontallyResizable])
        size.width = [self frame].size.width;
    else
        size.width = MAX([self frame].size.width, size.width);

    if (![self isVerticallyResizable])
        size.height = [self frame].size.height;
    else {

        NSClipView *clipView = (NSClipView *) [self superview];

        if ([clipView isKindOfClass: [NSClipView class]]) {
            // if we're in a clip view we should at be at least as big as the
            // clip view
            if (size.height < [clipView bounds].size.height)
                size.height = [clipView bounds].size.height;
            if (size.width < [clipView bounds].size.width)
                size.width = [clipView bounds].size.width;
        } else {
            // we should at least be our frame size if we're not in a clip view
            size.height = MAX([self frame].size.height, size.height);
        }
    }
    if ([self isHorizontallyResizable] || [self isVerticallyResizable])
        [self setFrameSize: size];
}

// Sets the frame size to desiredSize, constrained by the view's minimum and maximum size on each axis that can resize;
// an axis that cannot resize keeps its current length.
- (void) setConstrainedFrameSize: (NSSize) desiredSize {
    NSSize size = [self frame].size;

    if ([self isHorizontallyResizable]) {
        size.width = MIN(MAX(desiredSize.width, _minSize.width), _maxSize.width);
    }
    if ([self isVerticallyResizable]) {
        size.height = MIN(MAX(desiredSize.height, _minSize.height), _maxSize.height);
    }
    [self setFrameSize: size];
}

- (void) scrollRangeToVisible: (NSRange) range {
    NSRect rect = [self _viewRectForCharacterRange: range];

    rect = NSInsetRect(rect, -2, -2);
    [self scrollRectToVisible: rect];
}

- (void) changeFont: sender {
    if (![self isRichText]) {
        NSFont *font = [sender convertFont: [self font]];
        [self setFont: font];
    } else {
        NSRange range = [self rangeForUserCharacterAttributeChange];

        if (range.location == NSNotFound) {
            // Nothing to do
            return;
        }

        // A caret has no text to change: only the typing attributes below.
        if (range.length > 0) {
            if (![self shouldChangeTextInRange: range replacementString: nil]) {
                return;
            }

            // Convert before editing: the runs are read from the storage, which the edits below change.
            NSMutableArray *changes = [NSMutableArray array];
            [_textStorage enumerateAttribute: NSFontAttributeName
                                     inRange: range
                                     options: 0
                                  usingBlock: ^(id value, NSRange runRange, BOOL *stop) {
                                      NSFont *font = [sender convertFont: value];
                                      if (font) {
                                          [changes addObject: @[ [NSValue valueWithRange: runRange], font ]];
                                      }
                                  }];

            if ([changes count] > 0) {
                // One undo step for the whole change, and editing always ends: an open editing count makes the
                // storage skip every later edit.
                [self _registerAttributesUndoForRange: range];
                [_textStorage beginEditing];
                @try {
                    for (NSArray *change in changes) {
                        [_textStorage addAttribute: NSFontAttributeName
                                             value: change[1]
                                             range: [change[0] rangeValue]];
                    }
                } @finally {
                    [_textStorage endEditing];
                }

                [self didChangeText];
                [self updateFontPanel];
            }
        }
    }
    NSFont *font = [[self typingAttributes] objectForKey: NSFontAttributeName];
    if (font) {
        font = [sender convertFont: font];
        if (font) {
            NSMutableDictionary *attributes =
                    [[[self typingAttributes] mutableCopy] autorelease];
            [attributes setObject: font forKey: NSFontAttributeName];
            [self setTypingAttributes: attributes];
        }
    }
}

// Aligns the paragraphs of the selection and leaves the selection as it was (a caret stays a caret). Changing the
// attributes of the storage seems to wipe out the selection in this codebase, so it is set again.
- (void) _alignSelectedParagraphs: (NSTextAlignment) alignment {
    if ([self rangeForUserParagraphAttributeChange].location == NSNotFound) {
        return;
    }
    NSRange selection = [self selectedRange];
    NSRange paragraphs = [self _rangeForSelectedParagraph];

    if (paragraphs.length > 0 &&
        ![self shouldChangeTextInRange: paragraphs replacementString: nil]) {
        return;
    }
    [self _setAlignment: alignment range: paragraphs];
    if (paragraphs.length > 0) {
        [self didChangeText];
    }
    [self setSelectedRange: selection];
}

- (void) alignCenter: sender {
    [self _alignSelectedParagraphs: NSCenterTextAlignment];
}

- (void) alignLeft: sender {
    [self _alignSelectedParagraphs: NSLeftTextAlignment];
}

- (void) alignRight: sender {
    [self _alignSelectedParagraphs: NSRightTextAlignment];
}

- (void) alignJustified: sender {
    [self _alignSelectedParagraphs: NSJustifiedTextAlignment];
}

// Like TextEdit: when every character of the selection is underlined the command removes the underline, otherwise it
// underlines the selection. A caret has no characters, so it toggles the typing attributes only.
- (void) underline: sender {
    NSRange range = [self rangeForUserCharacterAttributeChange];

    if (range.location == NSNotFound) {
        return;
    }

    __block BOOL allUnderlined = YES;
    if (range.length == 0) {
        allUnderlined = [[[self typingAttributes] objectForKey: NSUnderlineStyleAttributeName] integerValue] != 0;
    } else {
        [_textStorage enumerateAttribute: NSUnderlineStyleAttributeName
                                 inRange: range
                                 options: 0
                              usingBlock: ^(id value, NSRange runRange, BOOL *stop) {
                                  if ([value integerValue] == 0) {
                                      allUnderlined = NO;
                                      *stop = YES;
                                  }
                              }];

        if (![self shouldChangeTextInRange: range replacementString: nil]) {
            return;
        }
        NSRange selection = [self selectedRange];
        if (allUnderlined) {
            [self _removeAttribute: NSUnderlineStyleAttributeName range: range];
        } else {
            [self _addAttribute: NSUnderlineStyleAttributeName
                          value: [NSNumber numberWithInt: NSUnderlineStyleSingle]
                          range: range];
        }
        [self didChangeText];
        // Changing the attributes loses the selection in this codebase (see _alignSelectedParagraphs:).
        [self setSelectedRange: selection];
    }

    NSMutableDictionary *attributes = [[[self typingAttributes] mutableCopy] autorelease];
    if (attributes == nil) {
        attributes = [NSMutableDictionary dictionary];
    }
    if (allUnderlined) {
        [attributes removeObjectForKey: NSUnderlineStyleAttributeName];
    } else {
        [attributes setObject: [NSNumber numberWithInt: NSUnderlineStyleSingle]
                       forKey: NSUnderlineStyleAttributeName];
    }
    [self setTypingAttributes: attributes];
}

- (BOOL) becomeFirstResponder {
    [self updateInsertionPointStateAndRestartTimer: YES];
    if (![self needsDisplay] && [self shouldDrawInsertionPoint])
        [self _displayInsertionPointWithState: YES];
    else
        _insertionPointOn = NO;
    _firstResponderButNotEditingYet = YES;
    _didSendTextDidEndNotification = NO;

    NSScrollView *enclosingScrollView = [self enclosingScrollView];
    if ([self usesRuler] == NO) {
        BOOL usesRuler = [enclosingScrollView rulersVisible];
        [self setUsesRuler: usesRuler];
    }
    if ([self usesRuler]) {
        [[enclosingScrollView horizontalRulerView] setClientView: self];
        [self updateRuler];
    }

    return YES;
}

- (BOOL) resignFirstResponder {
    if ([super resignFirstResponder] == NO) {
        return NO;
    }
    if (_isEditable)
        if ([_delegate respondsToSelector: @selector(textShouldEndEditing:)])
            if ([_delegate textShouldEndEditing: self] == NO)
                return NO;

    if ([self usesRuler]) {
        [[[self enclosingScrollView] horizontalRulerView] setClientView: nil];
    }

    if (_insertionPointTimer) {
        [self _displayInsertionPointWithState: NO];
        [_insertionPointTimer invalidate];
        [_insertionPointTimer release];
        _insertionPointTimer = nil;
    }

    if (!_didSendTextDidEndNotification) {
        // Let's remember that we've notified before it goes out - otherwise we
        // could come back here again as a result of the notification and end up
        // in a death spiral.
        _didSendTextDidEndNotification = YES;
        NSNotification *note = [NSNotification
                notificationWithName: NSTextDidEndEditingNotification
                              object: self
                            userInfo: nil];

        [[NSNotificationCenter defaultCenter] postNotification: note];
        _didSendTextDidEndNotification = NO;
    }

    return YES;
}

- (void) becomeKeyWindow {
    if ([self shouldDrawInsertionPoint]) {
        [self updateInsertionPointStateAndRestartTimer: YES];
        [self _displayInsertionPointWithState: YES];
    }
}

- (void) resignKeyWindow {
    if (_insertionPointTimer) {
        [self _displayInsertionPointWithState: NO];
        [_insertionPointTimer invalidate];
        [_insertionPointTimer release];
        _insertionPointTimer = nil;
    }
}

- (void) resizeWithOldSuperviewSize: (NSSize) oldSize {
    [super resizeWithOldSuperviewSize: oldSize];
    [self sizeToFit];
}

- (void) setFrame: (NSRect) frame {
    [super setFrame: frame];
    [self _configureTextContainerSize];
}

- (void) setFrameSize: (NSSize) size {
    [super setFrameSize: size];
    [self _configureTextContainerSize];
}

- (void) insertText: (id) object {
#if 0
    // nb I don't think I like this behavior. If this is un-ifdef'ed, any key will accept the current user
    // completion string and move the insertion point beyond the chosen completion. it looked OK in a regular
    // NSTextView, in a field editor it looks awful. see also the doCommandBySelector stuff for performClick:
    // (currently bound to space), somehow I think a space makes sense as "accept completion", but some
    // alphanumeric doesn't.
    if (_rangeForUserCompletion.location != NSNotFound) {
        [self insertCompletion:[_userCompletions objectAtIndex:_userCompletionSelectedItem]
           forPartialWordRange:_rangeForUserCompletion
                      movement:NSOtherTextMovement
                       isFinal:YES];
    }
#endif
    if (_rangeForUserCompletion.location != NSNotFound) {
        [self endUserCompletion];
    }
    // object can be either a string or an attributed string
    // Both will be inserted using the current typing attributes
    NSString *replacementString = object;
    if ([object isKindOfClass: [NSAttributedString class]]) {
        replacementString = [object string];
    }

    NSRange range = [self selectedRange];
    if (range.location == NSNotFound || range.location > [_textStorage length])
        range = NSMakeRange([_textStorage length], 0);

    if ([self shouldChangeTextInRange: range
                    replacementString: replacementString] == NO) {
        return;
    }
    [self _replaceCharactersInRange: range
                         withString: object
             allowsTypingCoalescing: YES];
    [self didChangeText];
    [self scrollRangeToVisible: [self selectedRange]];
}

- (void) insertText: (id) object replacementRange: (NSRange) replacementRange {
    if (![self isEditable])
        return;
    if (replacementRange.location == NSNotFound) {
        [self insertText: object];
        return;
    }

    NSUInteger length = [_textStorage length];
    if (replacementRange.location > length ||
        replacementRange.length > length - replacementRange.location)
        [NSException raise: NSRangeException
                    format: @"Text replacement range is outside the text storage"];

    NSString *replacementString = [object isKindOfClass: [NSAttributedString class]]
            ? [object string] : object;
    if (![self shouldChangeTextInRange: replacementRange
                    replacementString: replacementString])
        return;

    if (_rangeForUserCompletion.location != NSNotFound)
        [self endUserCompletion];
    // Do not set the selection to the replacement range: selection delegates
    // may rewrite it. The existing replacement helper updates the caret later.
    [self _replaceCharactersInRange: replacementRange
                         withString: object
             allowsTypingCoalescing: YES];
    [self didChangeText];
    [self scrollRangeToVisible: [self selectedRange]];
}

- (BOOL) hasMarkedText {
    return NO;
}

- (NSRange) markedRange {
    return NSMakeRange(NSNotFound, 0);
}

- (void) unmarkText {
}

- (void) setMarkedText: (id) string selectedRange: (NSRange) selRange replacementRange: (NSRange) replRange {
}

- (NSArray *) validAttributesForMarkedText {
    return [NSArray array];
}

- (NSAttributedString *) attributedSubstringForProposedRange: (NSRange) range actualRange: (NSRangePointer) actualRange {
    NSRange textRange = NSMakeRange(0, [_textStorage length]);
    NSRange intersection = NSIntersectionRange(range, textRange);
    if (actualRange != NULL)
        *actualRange = intersection;
    if (intersection.length > 0)
        return [_textStorage attributedSubstringFromRange: intersection];
    return nil;
}

- (NSRect) firstRectForCharacterRange: (NSRange) range actualRange: (NSRangePointer) actualRange {
    if (actualRange != NULL)
        *actualRange = range;
    NSLayoutManager *layoutManager = [self _darlingLayoutManager];
    if (layoutManager && [_textStorage length] > 0) {
        NSRange glyphRange = [layoutManager glyphRangeForCharacterRange: range actualCharacterRange: actualRange];
        if (glyphRange.location != NSNotFound) {
            NSRect glyphRect = [layoutManager boundingRectForGlyphRange: glyphRange inTextContainer: _textContainer];
            NSPoint origin = [self textContainerOrigin];
            glyphRect.origin.x += origin.x;
            glyphRect.origin.y += origin.y;
            NSRect viewRect = [self convertRect: glyphRect toView: nil];
            if ([self window])
                return [[self window] convertRectToScreen: viewRect];
            return viewRect;
        }
    }
    NSRect r = [self convertRect: [self bounds] toView: nil];
    if ([self window])
        return [[self window] convertRectToScreen: r];
    return r;
}

// Private AppKit method observed from NotesEditor (+[ICTextViewScrollState scrollStateForTextView:]);
// GUESS (rung 6): returns view-coordinate NSValue-wrapped NSRects for the character range.
- (NSArray *) rectsForCharacterRange: (NSRange) range {
    NSLayoutManager *layoutManager = [self _darlingLayoutManager];
    if (layoutManager == nil || _textContainer == nil || _textStorage == nil)
        return [NSArray array];
    NSUInteger length = [_textStorage length];
    if (range.location >= length || range.length == 0)
        return [NSArray array];
    if (range.length > length - range.location)
        range.length = length - range.location;
    NSUInteger rectCount = 0;
    NSRect *rects = [layoutManager rectArrayForCharacterRange: range
                                 withinSelectedCharacterRange: NSMakeRange(NSNotFound, 0)
                                              inTextContainer: _textContainer
                                                    rectCount: &rectCount];
    if (rects == NULL || rectCount == 0)
        return [NSArray array];
    NSPoint origin = [self textContainerOrigin];
    NSMutableArray *result = [NSMutableArray arrayWithCapacity: rectCount];
    for (NSUInteger i = 0; i < rectCount; i++) {
        NSRect r = rects[i];
        r.origin.x += origin.x;
        r.origin.y += origin.y;
        [result addObject: [NSValue valueWithRect: r]];
    }
    return result;
}

- (BOOL) performKeyEquivalent: (NSEvent *) event {
    if ([event type] == NSKeyDown) {
        NSUInteger modifiers = [event modifierFlags] & (NSCommandKeyMask | NSControlKeyMask | NSAlternateKeyMask);
        NSString *chars = [[event charactersIgnoringModifiers] lowercaseString];

        BOOL isCmdOrCtrl = (modifiers & (NSCommandKeyMask | NSControlKeyMask)) != 0;
        if (isCmdOrCtrl && !(modifiers & NSAlternateKeyMask)) {
            if ([chars isEqualToString: @"c"] || [event keyCode] == 8) {
                if ([self selectedRange].length > 0) {
                    [self copy: nil];
                    return YES;
                }
                return NO;
            } else if ([chars isEqualToString: @"a"] || [event keyCode] == 0) {
                [self selectAll: nil];
                return YES;
            } else if ([self isEditable]) {
                if ([chars isEqualToString: @"v"] || [event keyCode] == 9) {
                    [self paste: nil];
                    return YES;
                } else if ([chars isEqualToString: @"x"] || [event keyCode] == 7) {
                    [self cut: nil];
                    return YES;
                }
            }
        }
    }
    return [super performKeyEquivalent: event];
}

- (void) keyDown: (NSEvent *) event {
    if ([event type] == NSKeyDown && [self isEditable]) {
        _processingKeyEvent = YES;
        [self interpretKeyEvents: [NSArray arrayWithObject: event]];
        _processingKeyEvent = NO;
    }
}

- (void) keyUp: (NSEvent *) event {
    // Just to eat the event - else it is passed to the nextResponder, and we
    // don't want that
}

- (void) doCommandBySelector: (SEL) selector {
    if ([_delegate respondsToSelector: @selector(textView:
                                               doCommandBySelector:)])
        if ([_delegate textView: self doCommandBySelector: selector] == YES)
            return;

    if (_rangeForUserCompletion.location != NSNotFound) {
        if (selector != @selector(moveDown:) &&
            selector != @selector(moveUp:) &&
            selector != @selector(insertTab:) &&
            selector != @selector(insertNewline:) &&
            selector != @selector(cancel:) &&
            selector != @selector(cancelOperation:))
            [self insertCompletion:
                            [_userCompletions
                                    objectAtIndex: _userCompletionSelectedItem]
                    forPartialWordRange: _rangeForUserCompletion
                               movement: NSOtherTextMovement
                                isFinal: YES];
    }

    [super doCommandBySelector: selector];
}

// ---- Views for list markers -------------------------------------------------------------------------------------------------
// The marker of a list item can be an attachment that draws itself with a view (Notes' checkboxes: the list's marker attachment
// has a view provider registered for its file type). The text drawing cannot draw a view, so the text view hosts it: one provider
// view per marker attachment that is in the visible part of the text, placed in the gutter left of its paragraph's first line.
// Views are keyed by the attachment object (and, for an attachment that several paragraphs share, by which use of it in the
// visible text this is), so editing above a list moves the views and does not remake them.
// Drawing only checks (reading, a few attribute lookups per visible paragraph) and schedules the real update, which adds and
// removes subviews, for the next run loop turn: doing that during the display pass changed the subview array under it (a crash in
// a driven Notes run).

static const char NSTextViewListMarkerViewsKey;     // NSMutableDictionary: "attachment pointer/use" -> @[attachment, view, provider, NSValue(size)]
static const char NSTextViewListMarkerNoViewKey;    // NSMutableSet: NSValue(attachment) of markers whose provider made no view
static const char NSTextViewListMarkerUpdatePendingKey;

// The marker attachments with a view provider in the paragraphs of the visible part: @[@[attachment, @(paragraph start), key], ...].
- (NSArray *) _darlingVisibleListMarkers {
    NSLayoutManager *layoutManager = [self _darlingLayoutManager];
    NSString *string = [_textStorage string];
    NSUInteger length = [string length];
    NSRect visible = [self visibleRect];
    if (NSIsEmptyRect(visible))
        visible = [self bounds];
    visible.origin.x -= _textContainerInset.width;
    visible.origin.y -= _textContainerInset.height;
    NSRange glyphs = [layoutManager glyphRangeForBoundingRect: visible inTextContainer: [self textContainer]];
    if (glyphs.location == NSNotFound || glyphs.length == 0)
        glyphs = [layoutManager glyphRangeForTextContainer: [self textContainer]];
    if (glyphs.location == NSNotFound || length == 0)
        return nil;
    NSRange characters = [layoutManager characterRangeForGlyphRange: glyphs actualGlyphRange: NULL];
    __block NSMutableArray *markers = nil;
    NSMutableDictionary *uses = [NSMutableDictionary dictionary];
    NSUInteger location = [string paragraphRangeForRange: NSMakeRange(MIN(characters.location, length - 1), 0)].location;
    while (location < NSMaxRange(characters) && location < length) {
        NSRange paragraph = [string paragraphRangeForRange: NSMakeRange(location, 0)];
        NSParagraphStyle *style = [_textStorage attribute: NSParagraphStyleAttributeName atIndex: location effectiveRange: NULL];
        NSTextList *list = [[style textLists] lastObject];
        if (list != nil && [list respondsToSelector: @selector(markerTextAttachment)]) {
            NSTextAttachment *attachment = [(id) list markerTextAttachment];
            if ([attachment usesTextAttachmentView]) {
                if (markers == nil)
                    markers = [NSMutableArray array];
                NSValue *identity = [NSValue valueWithPointer: attachment];
                NSUInteger use = [[uses objectForKey: identity] unsignedIntegerValue];
                [uses setObject: [NSNumber numberWithUnsignedInteger: use + 1] forKey: identity];
                [markers addObject: [NSArray arrayWithObjects: attachment, [NSNumber numberWithUnsignedInteger: paragraph.location],
                                                               [NSString stringWithFormat: @"%p/%lu", attachment, (unsigned long) use],
                                                               [NSNumber numberWithBool: NO], nil]];
            }
        }
        if (NSMaxRange(paragraph) <= location)
            break;
        location = NSMaxRange(paragraph);
    }
    [_textStorage enumerateAttribute: NSAttachmentAttributeName
                              inRange: characters
                              options: 0
                           usingBlock: ^(id value, NSRange range, BOOL *stop) {
        if (value != nil && [value respondsToSelector: @selector(usesTextAttachmentView)] && [value usesTextAttachmentView]) {
            NSString *str = [_textStorage string];
            for (NSUInteger i = range.location; i < NSMaxRange(range); i++) {
                if ([str characterAtIndex: i] != NSAttachmentCharacter)
                    continue;
                if (markers == nil)
                    markers = [NSMutableArray array];
                NSValue *identity = [NSValue valueWithPointer: value];
                NSUInteger use = [[uses objectForKey: identity] unsignedIntegerValue];
                [uses setObject: [NSNumber numberWithUnsignedInteger: use + 1] forKey: identity];
                [markers addObject: [NSArray arrayWithObjects: value, [NSNumber numberWithUnsignedInteger: i],
                                                               [NSString stringWithFormat: @"%p/%lu", value, (unsigned long) use],
                                                               [NSNumber numberWithBool: YES], nil]];
            }
        }
    }];
    return markers;
}

// Where the marker view of the paragraph goes: right-aligned in the gutter, 4 points before the text, centred on the first line.
- (NSRect) _darlingListMarkerFrameForParagraphAt: (NSUInteger) location size: (NSSize) size isInline: (BOOL) isInline {
    NSLayoutManager *layoutManager = [self _darlingLayoutManager];
    NSPoint origin = [self textContainerOrigin];
    NSUInteger glyph = [layoutManager glyphIndexForCharacterAtIndex: location];
    if (isInline) {
        NSRect glyphRect = [layoutManager boundingRectForGlyphRange: NSMakeRange(glyph, 1)
                                                    inTextContainer: [self textContainer]];
        return NSMakeRect(origin.x + glyphRect.origin.x, origin.y + glyphRect.origin.y, size.width, size.height);
    }
    NSRect lineRect = [layoutManager lineFragmentRectForGlyphAtIndex: glyph effectiveRange: NULL];
    NSRect used = [layoutManager lineFragmentUsedRectForGlyphAtIndex: glyph effectiveRange: NULL];
    return NSMakeRect(origin.x + used.origin.x - 4 - size.width,
                      origin.y + lineRect.origin.y + (lineRect.size.height - size.height) / 2, size.width, size.height);
}

- (NSTextAttachmentViewProvider *) _darlingHostedProviderForAttachment: (NSTextAttachment *) attachment {
    NSMutableDictionary *hosted = objc_getAssociatedObject(self, &NSTextViewListMarkerViewsKey);
    for (NSArray *entry in [hosted allValues]) {
        if ([entry objectAtIndex: 0] == attachment)
            return [entry objectAtIndex: 2];
    }
    return nil;
}

- (BOOL) _darlingListMarkerHasNoViewForAttachment: (id) attachment {
    return [(NSSet *) objc_getAssociatedObject(self, &NSTextViewListMarkerNoViewKey) containsObject: [NSValue valueWithPointer: attachment]];
}

// Called after every draw: schedules the update only when the hosted views are not what the visible markers need.
- (void) _darlingCheckListMarkerViews {
    NSMutableDictionary *hosted = objc_getAssociatedObject(self, &NSTextViewListMarkerViewsKey);
    NSArray *wanted = [self _darlingVisibleListMarkers];
    if ([wanted count] == 0 && [hosted count] == 0)
        return;
    NSUInteger needed = 0;
    BOOL differs = NO;
    for (NSArray *marker in wanted) {
        id attachment = [marker objectAtIndex: 0];
        NSString *key = [marker objectAtIndex: 2];
        if ([self _darlingListMarkerHasNoViewForAttachment: attachment])
            continue;
        needed++;
        NSArray *entry = [hosted objectForKey: key];
        if (entry == nil) {
            differs = YES;
            break;
        }
        NSRect frame = [self _darlingListMarkerFrameForParagraphAt: [[marker objectAtIndex: 1] unsignedIntegerValue]
                                                              size: [[entry objectAtIndex: 3] sizeValue]
                                                          isInline: [[marker objectAtIndex: 3] boolValue]];
        if (!NSEqualRects(frame, [[entry objectAtIndex: 1] frame])) {
            differs = YES;
            break;
        }
    }
    if (!differs && [hosted count] != needed)
        differs = YES;
    if (!differs || objc_getAssociatedObject(self, &NSTextViewListMarkerUpdatePendingKey) != nil)
        return;
    objc_setAssociatedObject(self, &NSTextViewListMarkerUpdatePendingKey, [NSNumber numberWithBool: YES], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    // Not the default mode only: dragging a scroller or tracking a menu runs the loop in another mode, the update would wait
    // for the end of the drag (the pending flag stays set) and the markers would not follow the text.
    [self performSelector: @selector(_darlingUpdateListMarkerViews)
               withObject: nil
               afterDelay: 0
                  inModes: @[NSDefaultRunLoopMode, NSModalPanelRunLoopMode, NSEventTrackingRunLoopMode]];
}

- (void) _darlingUpdateListMarkerViews {
    objc_setAssociatedObject(self, &NSTextViewListMarkerUpdatePendingKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    NSMutableDictionary *hosted = objc_getAssociatedObject(self, &NSTextViewListMarkerViewsKey);
    NSMutableSet *noView = objc_getAssociatedObject(self, &NSTextViewListMarkerNoViewKey);
    NSMutableSet *live = [NSMutableSet set];
    NSMutableSet *liveAttachments = [NSMutableSet set];
    NSMutableSet *liveViews = [NSMutableSet set];
    NSMutableDictionary *liveProvidersByView = [NSMutableDictionary dictionary];
    BOOL newNoView = NO;

    for (NSArray *marker in [self _darlingVisibleListMarkers]) {
        NSTextAttachment *attachment = [marker objectAtIndex: 0];
        NSUInteger location = [[marker objectAtIndex: 1] unsignedIntegerValue];
        NSString *key = [marker objectAtIndex: 2];
        NSValue *attachmentKey = [NSValue valueWithPointer: attachment];
        [live addObject: key];
        [liveAttachments addObject: attachmentKey];
        if ([noView containsObject: attachmentKey])
            continue;
        NSArray *entry = [hosted objectForKey: key];
        if (entry == nil) {
            Class offsetClass = NSClassFromString(@"_NSTextOffsetLocation");
            id<NSTextLocation> textLocation = [offsetClass respondsToSelector: @selector(locationWithOffset:)]
                    ? ((id (*)(Class, SEL, NSUInteger)) objc_msgSend)(offsetClass, @selector(locationWithOffset:), location)
                    : nil;
            NSTextAttachmentViewProvider *provider = [attachment viewProviderForParentView: self
                                                                                  location: textLocation
                                                                             textContainer: [self textContainer]];
            NSView *view = [provider view];
            if (view == nil) {
                // No view for this marker (its file type has no provider): the layout draws a bullet instead, once it knows.
                if (noView == nil) {
                    noView = [NSMutableSet set];
                    objc_setAssociatedObject(self, &NSTextViewListMarkerNoViewKey, noView, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                }
                [noView addObject: attachmentKey];
                newNoView = YES;
                continue;
            }
            // The size: attachment/provider bounds, else the view's frame/intrinsic/fitting/subviews size.
            NSUInteger glyph = [[self _darlingLayoutManager] glyphIndexForCharacterAtIndex: location];
            NSSize size = [attachment _darlingAttachmentViewSizeWithProvider: provider
                                                                  attributes: [_textStorage attributesAtIndex: location effectiveRange: NULL]
                                                                    location: textLocation
                                                               textContainer: [self textContainer]
                                                        proposedLineFragment: [[self _darlingLayoutManager] lineFragmentRectForGlyphAtIndex: glyph effectiveRange: NULL]];
            // The provider and the attachment stay with the view: the provider owns the view's behaviour.
            entry = [NSArray arrayWithObjects: attachment, view, provider, [NSValue valueWithSize: size], nil];
            if (hosted == nil) {
                hosted = [NSMutableDictionary dictionary];
                objc_setAssociatedObject(self, &NSTextViewListMarkerViewsKey, hosted, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
            [hosted setObject: entry forKey: key];
        }
        NSView *view = [entry objectAtIndex: 1];
        NSValue *viewKey = [NSValue valueWithPointer: view];
        [liveViews addObject: viewKey];
        [liveProvidersByView setObject: [entry objectAtIndex: 2] forKey: viewKey];
        NSRect frame = [self _darlingListMarkerFrameForParagraphAt: location
                                                              size: [[entry objectAtIndex: 3] sizeValue]
                                                          isInline: [[marker objectAtIndex: 3] boolValue]];
        if (!NSEqualRects([view frame], frame))
            [view setFrame: frame];
        if ([view superview] != self)
            [self addSubview: view];
    }

    for (NSString *key in [hosted allKeys]) {
        if ([live containsObject: key])
            continue;
        NSArray *staleEntry = [hosted objectForKey: key];
        NSView *staleView = [staleEntry objectAtIndex: 1];
        NSValue *viewKey = [NSValue valueWithPointer: staleView];
        if (![liveViews containsObject: viewKey]) {
            [staleView removeFromSuperview];
        } else {
            id staleProvider = [staleEntry objectAtIndex: 2];
            id liveProvider = [liveProvidersByView objectForKey: viewKey];
            if (liveProvider != nil && liveProvider != staleProvider &&
                [staleView respondsToSelector: @selector(target)] &&
                [staleView respondsToSelector: @selector(setTarget:)] &&
                [(id) staleView target] == staleProvider) {
                [(id) staleView setTarget: liveProvider];
            }
        }
        [hosted removeObjectForKey: key];
    }
    [noView intersectSet: liveAttachments];
    if (newNoView)
        [self setNeedsDisplay: YES];
}

- (void) drawRect: (NSRect) rect {
    NSLayoutManager *layoutManager = [self _darlingLayoutManager];
    NSPoint origin = [self textContainerOrigin];
    NSRect glyphRect = rect;
    glyphRect.origin.x -= _textContainerInset.width;
    glyphRect.origin.y -= _textContainerInset.height;
    NSRange gRange = [layoutManager glyphRangeForBoundingRect: glyphRect
                                     inTextContainer: [self textContainer]];
    if (gRange.location == NSNotFound)
        gRange = [layoutManager glyphRangeForTextContainer: [self textContainer]];

    if ([self drawsBackground]) {
        [_backgroundColor setFill];
        NSRectFill(rect);
    }
    [layoutManager drawBackgroundForGlyphRange: gRange atPoint: origin];
    [layoutManager drawGlyphsForGlyphRange: gRange atPoint: origin];
    [self _darlingCheckListMarkerViews];
    if ([self shouldDrawInsertionPoint]) {
        [self updateInsertionPointStateAndRestartTimer: NO];
        [self drawInsertionPointInRect: _insertionPointRect
                                 color: _insertionPointColor
                              turnedOn: _insertionPointOn];
    }
}

- (void) mouseDown: (NSEvent *) event {
    NSEvent *lastDrag = event;
    NSPoint point = [self convertPoint: [event locationInWindow] fromView: nil];
    CGFloat fraction = 0;
    NSRange firstRange = NSMakeRange(0, 0), lastRange = NSMakeRange(0, 0), selection = NSMakeRange(0, 0);
    NSSelectionAffinity affinity = NSSelectionAffinityUpstream;
    // A fourth click and more select a paragraph, like the third; a press that reports no click count selects characters.
    NSSelectionGranularity granularity = MIN(MAX([event clickCount], (NSInteger) 1), (NSInteger) NSSelectByParagraph + 1) - 1;
    // Set when the press carries Shift, so the tracking loop keeps extending from the existing
    // selection's anchor instead of unioning with the press point.
    BOOL shiftExtend = NO;
    NSUInteger anchor = 0;

    if (![self isSelectable])
        return;

    firstRange.location = [self glyphIndexForPoint: point
                    fractionOfDistanceThroughGlyph: &fraction];
    firstRange.length = 0;
    if (firstRange.location == NSNotFound)
        return;

    if (fraction >= 0.5)
        firstRange.location++;

    if (firstRange.location < [_textStorage length])
        firstRange = NSTextViewKeepProposedIfNotFound(
                [self selectionRangeForProposedRange: firstRange granularity: granularity], firstRange);

    // Shift-click extends the existing selection instead of collapsing it to a caret under
    // the pointer. The anchor is the far edge of the current selection, so growing it past
    // either end keeps the whole selection (select 2..6, shift-click 9 -> 2..9; select 4..8,
    // shift-click 1 -> 1..8); with an empty selection the anchor is the caret, so it extends
    // from where it already is.
    //
    // The same arithmetic serves shift-drag, so this does not return: it records the anchor and
    // falls into the tracking loop below, which keeps extending from that anchor while the
    // button is held. Returning here made a shift-drag select only up to the press point.
    if ([event modifierFlags] & NSEventModifierFlagShift) {
        NSRange existing = [self selectedRange];
        NSUInteger click = firstRange.location;
        NSUInteger shiftAnchor;

        if (existing.length == 0) {
            shiftAnchor = existing.location;
        } else {
            NSUInteger start = existing.location;
            NSUInteger end = NSMaxRange(existing);
            if (click > end)
                shiftAnchor = start;   // growing right: keep the left edge
            else if (click < start)
                shiftAnchor = end;     // growing left: keep the right edge
            else
                shiftAnchor = start;   // inside the selection: anchor at the left edge
        }

        selection = NSUnionRange(NSMakeRange(shiftAnchor, 0), firstRange);
        affinity = click >= shiftAnchor ? NSSelectionAffinityUpstream
                                        : NSSelectionAffinityDownstream;
        [self setSelectedRange: selection affinity: affinity stillSelecting: YES];
        [self updateInsertionPointStateAndRestartTimer: YES];
        [self setNeedsDisplay: YES];

        // Fall through into the tracking loop so a shift-drag keeps extending from this anchor
        // while the button is held. Returning here made a shift-drag stop at the press point.
        shiftExtend = YES;
        anchor = shiftAnchor;
    } else {
        // Plain drag: the press point is the anchor, same as before.
        anchor = firstRange.location;
        lastRange = firstRange;
        selection = firstRange;
        [self setSelectedRange: selection affinity: affinity stillSelecting: YES];
    }

    _selectionOrigin = anchor;
    lastRange = firstRange;

    [NSEvent startPeriodicEventsAfterDelay: 0.1 withPeriod: 0.2];
    do {
        event = [[self window] nextEventMatchingMask: NSLeftMouseUpMask |
                                                      NSLeftMouseDraggedMask |
                                                      NSPeriodicMask];

        if ([event type] == NSLeftMouseDragged)
            lastDrag = event;

        point = [self convertPoint: [lastDrag locationInWindow] fromView: nil];
        //  if(!NSMouseInRect(point,[self visibleRect],[self isFlipped]))
        [[self superview] autoscroll: lastDrag];

        lastRange.location = [self glyphIndexForPoint: point
                       fractionOfDistanceThroughGlyph: &fraction];
        lastRange.length = 0;

        if (lastRange.location == NSNotFound)
            continue;

        if (fraction >= 0.5)
            lastRange.location++;

        if (lastRange.location < [_textStorage length])
            lastRange = NSTextViewKeepProposedIfNotFound(
                    [self selectionRangeForProposedRange: lastRange granularity: granularity], lastRange);

        if (shiftExtend) {
            // Keep growing the range between the anchor and the current pointer position, so a
            // shift-drag behaves like a drag that never loses what was already selected.
            selection = NSUnionRange(NSMakeRange(anchor, 0), lastRange);
            affinity = lastRange.location >= anchor ? NSSelectionAffinityUpstream
                                                    : NSSelectionAffinityDownstream;
        } else {
            selection = NSUnionRange(firstRange, lastRange);
            if (firstRange.location <= lastRange.location)
                affinity = NSSelectionAffinityUpstream;
            else
                affinity = NSSelectionAffinityDownstream;
        }

        [self setSelectedRange: selection
                      affinity: affinity
                stillSelecting: YES];

    } while ([event type] != NSLeftMouseUp);

    [NSEvent stopPeriodicEvents];

    [self setSelectedRange: selection affinity: affinity stillSelecting: NO];
}

- (NSUndoManager *) undoManager {
    if ([_delegate respondsToSelector: @selector(undoManagerForTextView:)])
        return [_delegate undoManagerForTextView: self];

    if (_fieldEditorUndoManager)
        return _fieldEditorUndoManager;

    return [super undoManager];
}

- (BOOL) validateMenuItem: (NSMenuItem *) item {
    if ([item action] == @selector(cut:))
        return _isEditable && [self selectedRange].length > 0;
    else if ([item action] == @selector(copy:))
        return _isSelectable && [self selectedRange].length > 0;
    else if ([item action] == @selector(paste:))
        return _isEditable;
    else if ([item action] == @selector(selectAll:))
        return _isSelectable && [_textStorage length] > 0;
    else if ([item action] == @selector(undo:))
        return _allowsUndo ? [[self undoManager] canUndo] : NO;
    else if ([item action] == @selector(redo:))
        return _allowsUndo ? [[self undoManager] canRedo] : NO;
    else if ([item action] == @selector(orderFrontFindPanel:))
        return YES;
    else if ([item action] == @selector(performFindPanelAction:)) {
        NSInteger tag = [item tag];
        if (tag == 7)
            return [self selectedRange].length > 0;
        return YES;
    }
    else if ([item action] == @selector(toggleContinuousSpellChecking:)) {
        [item setState: [self isContinuousSpellCheckingEnabled]];
    }
    return YES;
}

- (void) orderFrontFindPanel: (id) sender {
    [self performFindPanelAction: sender];
}

static char textFinderKey;

- (NSTextFinder *) _textFinder {
    NSTextFinder *finder = objc_getAssociatedObject(self, &textFinderKey);
    if (finder == nil) {
        finder = [[[NSTextFinder alloc] init] autorelease];
        [finder setClient: (id<NSTextFinderClient>) self];
        objc_setAssociatedObject(self, &textFinderKey, finder, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    id<NSTextFinderBarContainer> oldContainer = [finder findBarContainer];
    NSScrollView *sv = [self enclosingScrollView];
    if (oldContainer != sv) {
        if (oldContainer != nil) {
            [oldContainer setFindBarVisible: NO];
            [oldContainer setFindBarView: nil];
        }
        [finder setFindBarContainer: sv];
    }
    return finder;
}

- (void) performFindPanelAction: (id) sender {
    NSInteger action = [sender respondsToSelector: @selector(tag)] ? [sender tag] : 1;
    if (_usesFindBar && [self enclosingScrollView] != nil) {
        NSTextFinder *finder = [self _textFinder];
        if ([finder validateAction: (NSTextFinderAction) action]) {
            [finder performAction: (NSTextFinderAction) action];
            return;
        }
    }
    NSPasteboard *findPboard = [NSPasteboard pasteboardWithName: NSFindPboard];

    if (action == 7) { // NSFindPanelActionSetFindString (Use Selection for Find)
        if ([self selectedRange].length > 0) {
            NSString *str = [[self string] substringWithRange: [self selectedRange]];
            [findPboard declareTypes: [NSArray arrayWithObject: NSStringPboardType] owner: nil];
            [findPboard setString: str forType: NSStringPboardType];
        }
        return;
    }

    if (action == 1) { // NSFindPanelActionShowFindPanel (Find...)
        [_NSFindPanelController showFindPanelForTextView: self];
        return;
    }

    if (action == 2 || action == 3) { // NSFindPanelActionNext / NSFindPanelActionPrevious
        NSString *findString = [findPboard stringForType: NSStringPboardType];
        if ([findString length] == 0) {
            NSBeep();
            return;
        }

        NSString *fullText = [self string];
        NSUInteger totalLen = [fullText length];
        if (totalLen == 0) return;

        NSRange currentRange = [self selectedRange];
        NSRange searchRange;
        NSStringCompareOptions options = NSCaseInsensitiveSearch;

        if (action == 2) { // Next
            NSUInteger start = NSMaxRange(currentRange);
            if (start < totalLen) {
                searchRange = NSMakeRange(start, totalLen - start);
            } else {
                searchRange = NSMakeRange(0, totalLen);
            }
        } else { // Previous
            options |= NSBackwardsSearch;
            NSUInteger end = currentRange.location;
            if (end > 0) {
                searchRange = NSMakeRange(0, end);
            } else {
                searchRange = NSMakeRange(0, totalLen);
            }
        }

        NSRange found = [fullText rangeOfString: findString options: options range: searchRange];
        if (found.location == NSNotFound) {
            searchRange = NSMakeRange(0, totalLen);
            found = [fullText rangeOfString: findString options: options range: searchRange];
        }

        if (found.location != NSNotFound) {
            [self setSelectedRange: found];
            [self scrollRangeToVisible: found];
        } else {
            NSBeep();
        }
    }
}

- (NSDragOperation) draggingUpdated: (id<NSDraggingInfo>) sender {
    NSPoint point = [self convertPoint: [sender draggingLocation]
                              fromView: nil];
    CGFloat fraction = 0;
    NSUInteger location = [self glyphIndexForPoint: point
                    fractionOfDistanceThroughGlyph: &fraction];

    if (location == NSNotFound)
        return NO;

    if (fraction >= 0.5)
        location++;

    [_selectedRanges removeAllObjects];
    [_selectedRanges
            addObject: [NSValue valueWithRange: NSMakeRange(location, 0)]];
    [self setNeedsDisplay: YES];

    if ([sender draggingSourceOperationMask] & NSDragOperationGeneric)
        return NSDragOperationGeneric;

    if ([sender draggingSourceOperationMask] & NSDragOperationCopy)
        return NSDragOperationCopy;

    return NSDragOperationNone;
}

- (NSUInteger) draggingEntered: (id<NSDraggingInfo>) sender {
    return [self draggingUpdated: sender];
}

- (BOOL) prepareForDragOperation: (id<NSDraggingInfo>) sender {
    return YES;
}

- (BOOL) performDragOperation: (id<NSDraggingInfo>) sender {
    NSPoint point = [self convertPoint: [sender draggingLocation]
                              fromView: nil];
    NSString *string =
            [[sender draggingPasteboard] stringForType: NSStringPboardType];
    CGFloat fraction = 0;
    NSUInteger location = [self glyphIndexForPoint: point
                    fractionOfDistanceThroughGlyph: &fraction];

    if (location == NSNotFound)
        return NO;

    if (fraction >= 0.5)
        location++;

    [self _replaceCharactersInRange: NSMakeRange(location, 0)
                         withString: string];
    [self didChangeText];

    return YES;
}

- (NSRect) firstRectForCharacterRange: (NSRange) range {
    return [self _viewRectForCharacterRange: range];
}

- (NSDragOperation) dragOperationForDraggingInfo: (id<NSDraggingInfo>) info
                                            type: (NSString *) type
{
    NSUnimplementedMethod();
    return 0;
}

- (void) cleanUpAfterDragOperation {
    NSUnimplementedMethod();
}

// The index at which text would be inserted by a click at the point (receiver coordinates): the character whose glyph is under it,
// after that character when the point is in its second half, the length of the text for a point past the last glyph.
- (NSUInteger) characterIndexForInsertionAtPoint: (NSPoint) point {
    NSUInteger length = [[self string] length];
    NSLayoutManager *manager = [self _darlingLayoutManager];
    if (length == 0 || manager == nil)
        return length;

    CGFloat fraction = 0;
    NSUInteger glyph = [self glyphIndexForPoint: point fractionOfDistanceThroughGlyph: &fraction];
    if (glyph >= [manager numberOfGlyphs])
        return length;
    NSRange characters = [manager characterRangeForGlyphRange: NSMakeRange(glyph, 1) actualGlyphRange: NULL];
    NSUInteger character = fraction >= 0.5 ? NSMaxRange(characters) : characters.location;
    return character < length ? character : length;
}

- (NSUInteger) characterIndexForPoint: (NSPoint) point {
    NSWindow *window = [self window];
    NSUInteger length = [[self string] length];
    if (window == nil || length == 0)
        return NSNotFound;

    point = [self convertPoint: [window convertScreenToBase: point]
                     fromView: nil];
    NSPoint origin = [self textContainerOrigin];
    point.x -= origin.x;
    point.y -= origin.y;

    NSLayoutManager *manager = [self _darlingLayoutManager];
    NSTextContainer *container = [self textContainer];
    CGFloat fraction = 0;
    NSUInteger glyph = [manager glyphIndexForPoint: point
                                  inTextContainer: container
                   fractionOfDistanceThroughGlyph: &fraction];
    if (glyph >= [manager numberOfGlyphs])
        return NSNotFound;

    // Glyph lookup also returns nearby insertion positions for padding. Text
    // input hit testing requires an actual character under the screen point.
    NSRect bounds = [manager boundingRectForGlyphRange: NSMakeRange(glyph, 1)
                                      inTextContainer: container];
    if (!NSPointInRect(point, bounds))
        return NSNotFound;
    NSUInteger character = [manager characterIndexForGlyphAtIndex: glyph];
    return character < length ? character : NSNotFound;
}

- (void) _setFieldEditorUndoManager: (NSUndoManager *) undoManager {
    [_fieldEditorUndoManager autorelease];
    _fieldEditorUndoManager = [undoManager retain];
}

- (void) breakUndoCoalescing {
    [_undoTyping release];
    _undoTyping = nil;
}

- (BOOL) _delegateChangeTextInRange: (NSRange) range
                  replacementString: (NSString *) string
{
    if ([_delegate respondsToSelector: @selector
                   (textView:shouldChangeTextInRange:replacementString:)]) {
        if ([_delegate textView: self
                    shouldChangeTextInRange: range
                          replacementString: string] == NO)
            return NO;
    }

    return YES;
}

- (NSArray *) _delegateChangeSelectionFromRanges: (NSArray *) from
                                        toRanges: (NSArray *) to
{
    NSArray *result = to;
    if ([_delegate
                respondsToSelector: @selector
                (textView:
                        willChangeSelectionFromCharacterRanges:toCharacterRanges
                                                              :)])
        result = [_delegate textView: self
                willChangeSelectionFromCharacterRanges: from
                                     toCharacterRanges: to];
    else if ([_delegate respondsToSelector: @selector
                        (textView:
                                willChangeSelectionFromCharacterRange:
                                toCharacterRange:)]) {
        NSRange fromRange = [[from objectAtIndex: 0] rangeValue];
        NSRange toRange = [[to objectAtIndex: 0] rangeValue];
        NSRange resultRange = [_delegate textView: self
                willChangeSelectionFromCharacterRange: fromRange
                                     toCharacterRange: toRange];

        result = [NSArray
                arrayWithObject: [NSValue valueWithRange: resultRange]];
    }

    return result;
}

- (void) setAttributedString: (NSAttributedString *) attrString {
    if (!NSIsControllerMarker(attrString)) {
        [_textStorage setAttributedString: attrString];
    } else {
        [_textStorage
                setAttributedString:
                        [[[NSAttributedString alloc]
                                initWithString:
                                        NSLocalizedStringFromTableInBundle(
                                                @"", nil,
                                                [NSBundle
                                                        bundleForClass:
                                                                [NSTextView
                                                                        class]],
                                                @"")
                                    attributes: nil] autorelease]];
    }
}

- (NSAttributedString *) attributedString {
    return [[_textStorage copy] autorelease];
}

- (void) changeSpelling: sender {
    NSString *correction = [[sender selectedCell] stringValue];
    NSRange selectedRange = [self selectedRange];

    if (![self _delegateChangeTextInRange: selectedRange
                        replacementString: correction])
        return;

    [self _replaceCharactersInRange: selectedRange
                         withString: correction
                useTypingAttributes: NO];
    [self didChangeText];
}

- (void) _changeSpellingFromMenuItem: sender {
    NSString *correction = [sender title];
    NSRange selectedRange = [self selectedRange];

    if (![self _delegateChangeTextInRange: selectedRange
                        replacementString: correction])
        return;

    [self _replaceCharactersInRange: selectedRange
                         withString: correction
                useTypingAttributes: NO];
    [self didChangeText];
}

- (void) ignoreSpelling: sender {
    [[NSSpellChecker sharedSpellChecker]
                        ignoreWord: [[sender selectedCell] stringValue]
            inSpellDocumentWithTag: [self spellCheckerDocumentTag]];
}

- (void) showGuessPanel: sender {
    [self moveToBeginningOfDocument: sender];
    [[[NSSpellChecker sharedSpellChecker] spellingPanel]
            makeKeyAndOrderFront: self];
}

- (void) _continuousSpellCheckWithInvalidatedRange: (NSRange) invalidatedRange {
    NSString *string = [self string];
    NSUInteger start, end;
    // TODO, truncate invalidated range to string size if needed
    // round range to nearest paragraphs

    [string getParagraphStart: &start
                          end: &end
                  contentsEnd: NULL
                     forRange: invalidatedRange];
    invalidatedRange = NSMakeRange(start, end - start);
    if (invalidatedRange.length > 0) {
        [[self _darlingLayoutManager]
                removeTemporaryAttribute: NSSpellingStateAttributeName
                       forCharacterRange: invalidatedRange];
    }
    if (_isContinuousSpellCheckingEnabled) {
        NSSpellChecker *checker = [NSSpellChecker sharedSpellChecker];

        NSArray *checking = [checker checkString: string
                                           range: invalidatedRange
                                           types: NSTextCheckingTypeSpelling
                                         options: nil
                          inSpellDocumentWithTag: [self spellCheckerDocumentTag]
                                     orthography: NULL
                                       wordCount: NULL];

        NSUInteger selectionLocation = [self selectedRange].location;

        for (NSTextCheckingResult *result in checking) {
            NSRange range = [result range];

            // inclusive of max range if the selection is sitting at the end of
            // the word
            BOOL doNotMark = (selectionLocation >= range.location &&
                              selectionLocation <= NSMaxRange(range));

            if (!doNotMark)
                [self setSpellingState: NSSpellingStateSpellingFlag
                                 range: range];
        }
    }
}

- (void) _continuousSpellCheck {
    NSRange invalidatedRange = NSMakeRange(0, [[self string] length]);
    [self _continuousSpellCheckWithInvalidatedRange: invalidatedRange];
}

- (void) checkSpelling: sender {
    NSString *string = [self string];
    NSRange selection = [self selectedRange];

    // If we're at the end start over again
    if (NSMaxRange(selection) == [string length]) {
        [self moveToBeginningOfDocument: sender];
        selection = [self selectedRange];
    } else if (selection.length < [string length]) {
        selection.location += selection.length;
        if (NSMaxRange(selection) > [string length]) {
            selection.length = [string length] - selection.location;
        }
    }

    NSRange range = NSMakeRange(selection.location,
                                [string length] - selection.location);

    NSSpellChecker *checker = [NSSpellChecker sharedSpellChecker];
    NSArray *checking = [checker checkString: string
                                       range: range
                                       types: NSTextCheckingTypeSpelling
                                     options: nil
                      inSpellDocumentWithTag: [self spellCheckerDocumentTag]
                                 orthography: NULL
                                   wordCount: NULL];

    if ([checking count] == 0) {
        [checker updateSpellingPanelWithMisspelledWord: @""];
    } else {
        NSTextCheckingResult *result = [checking objectAtIndex: 0];
        NSRange range = [result range];

        [self setSelectedRange: range]; // this will clear the current spelling
                                        // attributes

        [self setSpellingState: NSSpellingStateSpellingFlag range: range];

        NSString *word = [string substringWithRange: range];

        [checker updateSpellingPanelWithMisspelledWord: word];
    }
}

- (NSMenu *) menuForEvent: (NSEvent *) event {
    NSPoint point = [self convertPoint: [event locationInWindow] fromView: nil];
    CGFloat fraction;

    NSMenu *menu = [[[NSMenu alloc] initWithTitle: @""] autorelease];

    @try {
        NSUInteger clickedIndex = [self glyphIndexForPoint: point
                                fractionOfDistanceThroughGlyph: &fraction];

        // A contextual click inside an existing selection should operate on
        // that selection (as on macOS). Only move the selection to the word
        // under the pointer when the click is outside it or there is no
        // selection yet.
        NSRange selection = [self selectedRange];
        BOOL clickInSelection = selection.length != 0 &&
                clickedIndex >= selection.location &&
                clickedIndex < NSMaxRange(selection);
        if (!clickInSelection && clickedIndex < [_textStorage length]) {
            NSRange range = [_textStorage doubleClickAtIndex: clickedIndex];
            [self setSelectedRange: range];

            NSSpellChecker *checker = [NSSpellChecker sharedSpellChecker];
            NSArray *guesses =
                [checker guessesForWordRange: range
                                      inString: [self string]
                                      language: [[NSLocale currentLocale]
                                                        localeIdentifier]
                        inSpellDocumentWithTag: [self spellCheckerDocumentTag]];

            if ([guesses count] == 0) {
                NSMenuItem *item = [menu
                    addItemWithTitle:
                            NSLocalizedStringFromTableInBundle(
                                    @"No Guesses Found", nil,
                                    [NSBundle
                                            bundleForClass: [NSTextView class]],
                                    @"Spell checker guesses")
                              action: NULL
                       keyEquivalent: @""];
                [item setEnabled: NO];
            } else {
                for (NSString *guess in guesses) {
                    [menu addItemWithTitle: guess
                                action: @selector(_changeSpellingFromMenuItem:)
                         keyEquivalent: @""];
                }
            }
        } else if (!clickInSelection) {
            [self setSelectedRange: NSMakeRange([_textStorage length], 0)];
        }
        if ([[menu itemArray] count] > 0)
            [menu addItem: [NSMenuItem separatorItem]];
    } @catch (NSException *e) {
        // Ignore - doubleClickAtIndex: can throw a range exception - which
        // means there's nothing to spellcheck
    }
    [menu addItemWithTitle: NSLocalizedStringFromTableInBundle(
                                    @"Cut", nil,
                                    [NSBundle
                                            bundleForClass: [NSTextView class]],
                                    @"Cut the selection")
                    action: @selector(cut:)
             keyEquivalent: @""];
    [menu addItemWithTitle: NSLocalizedStringFromTableInBundle(
                                    @"Copy", nil,
                                    [NSBundle
                                            bundleForClass: [NSTextView class]],
                                    @"Copy the selection")
                    action: @selector(copy:)
             keyEquivalent: @""];
    [menu addItemWithTitle: NSLocalizedStringFromTableInBundle(
                                    @"Paste", nil,
                                    [NSBundle
                                            bundleForClass: [NSTextView class]],
                                    @"Paste the selection")
                    action: @selector(paste:)
             keyEquivalent: @""];
    [menu addItem: [NSMenuItem separatorItem]];
    [menu addItemWithTitle: NSLocalizedStringFromTableInBundle(
                                    @"Select All", nil,
                                    [NSBundle
                                            bundleForClass: [NSTextView class]],
                                    @"Select all the content")
                    action: @selector(selectAll:)
             keyEquivalent: @""];

    return menu;
}

- (NSInteger) spellCheckerDocumentTag {
    /* There is no explicity invalid document tag, this is indirectly documented
     as zero in the full checkSpellingOfString: method. and supported by
     behavior. */
    if (_spellCheckerDocumentTag == 0) {

        /* Check if any other text view in the group has a document tag and use
         * it. */
        /* We could put this in the text storage, but there are no provisions
         * for that. */
        for (NSLayoutManager *checkLayout in
             [[self textStorage] layoutManagers])
            for (NSTextContainer *checkContainer in
                 [checkLayout textContainers])
                if ([checkContainer textView]->_spellCheckerDocumentTag != 0) {
                    // Direct access the ivar to avoid the method logic here.
                    _spellCheckerDocumentTag =
                            [checkContainer textView]->_spellCheckerDocumentTag;
                }

        if (_spellCheckerDocumentTag == 0)
            _spellCheckerDocumentTag = [NSSpellChecker uniqueSpellDocumentTag];
    }

    return _spellCheckerDocumentTag;
}

- (BOOL) isContinuousSpellCheckingEnabled {
    return _isContinuousSpellCheckingEnabled;
}

- (void) setContinuousSpellCheckingEnabled: (BOOL) value {
    _isContinuousSpellCheckingEnabled = value;

    [self _continuousSpellCheck];
}

- (void) toggleContinuousSpellChecking: sender {
    _isContinuousSpellCheckingEnabled = !_isContinuousSpellCheckingEnabled;

    [self _continuousSpellCheck];
}

- (BOOL) isAutomaticSpellingCorrectionEnabled {
    return _isAutomaticSpellingCorrectionEnabled;
}

- (void) setAutomaticSpellingCorrectionEnabled: (BOOL) value {
    _isAutomaticSpellingCorrectionEnabled = value;
}

- (void) toggleAutomaticSpellingCorrection: sender {
    _isAutomaticSpellingCorrectionEnabled =
            !_isAutomaticSpellingCorrectionEnabled;
    NSUnimplementedMethod();
}

- (NSTextCheckingTypes) enabledTextCheckingTypes {
    return _enabledTextCheckingTypes;
}

- (void) setEnabledTextCheckingTypes: (NSTextCheckingTypes) checkingTypes {
    _enabledTextCheckingTypes = checkingTypes;
}

- (BOOL) smartInsertDeleteEnabled {
    return _smartInsertDeleteEnabled;
}

- (void) setSmartInsertDeleteEnabled: (BOOL) boolForKey {
    _smartInsertDeleteEnabled = boolForKey;
}

- (BOOL) allowsDocumentBackgroundColorChange {
    return _allowsDocumentBackgroundColorChange;
}

- (void) setAllowsDocumentBackgroundColorChange: (BOOL) value {
    _allowsDocumentBackgroundColorChange = value;
}

- (void) setSpellingState: (NSInteger) value range: (NSRange) characterRange {
    [[self _darlingLayoutManager]
            addTemporaryAttribute: NSSpellingStateAttributeName
                            value: [NSNumber numberWithLong: value]
                forCharacterRange: characterRange];
}

#pragma mark Ruler client view
- (void) rulerView: (NSRulerView *) rulerView
        willSetClientView: (NSView *) clientView
{
}

- (void) rulerView: (NSRulerView *) rulerView
        handleMouseDown: (NSEvent *) event
{
    // Add a new tab stop
    NSPoint point = [self convertPoint: event.locationInWindow fromView: nil];
    CGFloat delta = rulerView.originOffset;
    NSRulerMarker *marker =
            [NSRulerMarker leftTabMarkerWithRulerView: rulerView
                                             location: point.x + delta];
    NSTextTab *tabstop =
            [[[NSTextTab alloc] initWithType: NSLeftTabStopType
                                    location: point.x] autorelease];
    [marker setRepresentedObject: tabstop];
    [rulerView trackMarker: marker withMouseEvent: event];
}

- (BOOL) rulerView: (NSRulerView *) rulerView
        shouldMoveMarker: (NSRulerMarker *) marker
{
    return YES;
}

- (CGFloat) rulerView: (NSRulerView *) rulerView
        willMoveMarker: (NSRulerMarker *) marker
            toLocation: (CGFloat) location
{
    if (location < rulerView.originOffset) {
        location = rulerView.originOffset;
    }
    if (location > self.textContainer.containerSize.width -
                           self.textContainer.lineFragmentPadding) {
        location = self.textContainer.containerSize.width -
                   self.textContainer.lineFragmentPadding;
    }
    return location;
}

- (void) rulerView: (NSRulerView *) rulerView
        didMoveMarker: (NSRulerMarker *) marker
{
    CGFloat delta = rulerView.originOffset;
    CGFloat location = marker.markerLocation - delta;

    id representedObject = marker.representedObject;
    if ([representedObject isKindOfClass: [NSTextTab class]]) {
        NSTextTab *textTab = (NSTextTab *) representedObject;
        NSTextTab *newTab =
                [[[NSTextTab alloc] initWithType: [textTab tabStopType]
                                        location: location] autorelease];

        // We need to expand the range to full paragraphs
        NSRange range = [self rangeForUserParagraphAttributeChange];

        // Change the tab stop value for all of the selection
        NSUInteger location = range.location;
        [_textStorage beginEditing];
        while (location < NSMaxRange(range)) {
            NSRange effectiveRange;
            NSParagraphStyle *style =
                    [_textStorage attribute: NSParagraphStyleAttributeName
                                    atIndex: location
                             effectiveRange: &effectiveRange];
            NSRange rangeToChange = NSIntersectionRange(effectiveRange, range);
            if (style == nil) {
                style = [NSParagraphStyle defaultParagraphStyle];
            }
            // Copy the paragraph style, changing only the tab
            NSMutableParagraphStyle *newStyle =
                    [[style mutableCopy] autorelease];
            NSMutableArray *tabstops =
                    [[[newStyle tabStops] mutableCopy] autorelease];
            [tabstops addObject: newTab];
            [tabstops removeObject: textTab];
            // keep the tabstops sorted
            [tabstops
                    sortUsingDescriptors:
                            [NSArray arrayWithObject:
                                             [NSSortDescriptor
                                                     sortDescriptorWithKey:
                                                             @"location"
                                                                 ascending:
                                                                         YES]]];
            [newStyle setTabStops: tabstops];
            [_textStorage addAttribute: NSParagraphStyleAttributeName
                                 value: newStyle
                                 range: rangeToChange];
            location = NSMaxRange(effectiveRange);
        }
        [_textStorage endEditing];
        [self didChangeText];

        // Update the typing attributes too
        NSParagraphStyle *style =
                [_typingAttributes objectForKey: NSParagraphStyleAttributeName];
        if (style == nil) {
            style = [NSParagraphStyle defaultParagraphStyle];
        }
        // Copy the paragraph style, changing only the tab
        NSMutableParagraphStyle *newStyle = [[style mutableCopy] autorelease];
        NSMutableArray *tabstops =
                [[[newStyle tabStops] mutableCopy] autorelease];
        [tabstops addObject: newTab];
        [tabstops removeObject: textTab];
        // keep the tabstops sorted
        [tabstops
                sortUsingDescriptors:
                        [NSArray arrayWithObject:
                                         [NSSortDescriptor
                                                 sortDescriptorWithKey:
                                                         @"location"
                                                             ascending: YES]]];
        [newStyle setTabStops: tabstops];
        if (![_typingAttributes isKindOfClass: [NSMutableDictionary class]]) {
            NSDictionary *dict = [_typingAttributes mutableCopy];
            [_typingAttributes release];
            _typingAttributes = dict;
        }
        [(NSMutableDictionary *) _typingAttributes
                setObject: newStyle
                   forKey: NSParagraphStyleAttributeName];

        marker.representedObject = newTab;
    } else if ([representedObject isEqual: @"NSHeadIndentRulerMarkerTag"] ||
               [representedObject isEqual: @"NSTailIndentRulerMarkerTag"] ||
               [representedObject
                       isEqual: @"NSFirstLineHeadIndentRulerMarkerTag"]) {
        // TODO
        // style.headIndent = location
        // style.tailIndent = view.textContainer.containerSize.width - location
        // style.firstLineHeadIndent = location
    }
}

- (BOOL) rulerView: (NSRulerView *) rulerView
        shouldAddMarker: (NSRulerMarker *) marker
{
    return YES;
}

- (CGFloat) rulerView: (NSRulerView *) rulerView
        willAddMarker: (NSRulerMarker *) marker
           atLocation: (CGFloat) location
{
    if (location < rulerView.originOffset) {
        location = rulerView.originOffset;
    }
    if (location > self.textContainer.containerSize.width -
                           self.textContainer.lineFragmentPadding) {
        location = self.textContainer.containerSize.width -
                   self.textContainer.lineFragmentPadding;
    }
    return location;
}

- (void) rulerView: (NSRulerView *) rulerView
        didAddMarker: (NSRulerMarker *) marker
{
    CGFloat delta = rulerView.originOffset;

    CGFloat location = marker.markerLocation - delta;

    id representedObject = marker.representedObject;
    if ([representedObject isKindOfClass: [NSTextTab class]]) {
        NSTextTab *textTab = (NSTextTab *) representedObject;
        NSTextTab *newTab =
                [[[NSTextTab alloc] initWithType: [textTab tabStopType]
                                        location: location] autorelease];

        // Change the tab stop value for all of the selection
        NSRange range = [self rangeForUserParagraphAttributeChange];
        NSUInteger location = range.location;
        [_textStorage beginEditing];
        while (location < NSMaxRange(range)) {
            NSRange effectiveRange;
            NSParagraphStyle *style =
                    [_textStorage attribute: NSParagraphStyleAttributeName
                                    atIndex: location
                             effectiveRange: &effectiveRange];
            NSRange rangeToChange = NSIntersectionRange(effectiveRange, range);
            if (style == nil) {
                style = [NSParagraphStyle defaultParagraphStyle];
            }
            // Copy the paragraph style, changing only the tab
            NSMutableParagraphStyle *newStyle =
                    [[style mutableCopy] autorelease];
            NSMutableArray *tabstops =
                    [[[newStyle tabStops] mutableCopy] autorelease];
            [tabstops addObject: newTab];
            // keep the tabstops sorted
            [tabstops
                    sortUsingDescriptors:
                            [NSArray arrayWithObject:
                                             [NSSortDescriptor
                                                     sortDescriptorWithKey:
                                                             @"location"
                                                                 ascending:
                                                                         YES]]];
            [newStyle setTabStops: tabstops];
            [_textStorage addAttribute: NSParagraphStyleAttributeName
                                 value: newStyle
                                 range: rangeToChange];
            location = NSMaxRange(effectiveRange);
        }
        [_textStorage endEditing];

        // Update the typing attributes too
        NSParagraphStyle *style =
                [_typingAttributes objectForKey: NSParagraphStyleAttributeName];
        if (style == nil) {
            style = [NSParagraphStyle defaultParagraphStyle];
        }
        // Copy the paragraph style, changing only the tab
        NSMutableParagraphStyle *newStyle = [[style mutableCopy] autorelease];
        NSMutableArray *tabstops =
                [[[newStyle tabStops] mutableCopy] autorelease];
        [tabstops addObject: newTab];
        // keep the tabstops sorted
        [tabstops
                sortUsingDescriptors:
                        [NSArray arrayWithObject:
                                         [NSSortDescriptor
                                                 sortDescriptorWithKey:
                                                         @"location"
                                                             ascending: YES]]];
        [newStyle setTabStops: tabstops];
        if (![_typingAttributes isKindOfClass: [NSMutableDictionary class]]) {
            NSDictionary *dict = [_typingAttributes mutableCopy];
            [_typingAttributes release];
            _typingAttributes = dict;
        }
        [(NSMutableDictionary *) _typingAttributes
                setObject: newStyle
                   forKey: NSParagraphStyleAttributeName];

        marker.representedObject = newTab;

        [self didChangeText];
    }
}

- (BOOL) rulerView: (NSRulerView *) rulerView
        shouldRemoveMarker: (NSRulerMarker *) marker
{
    return [(NSObject *) marker.representedObject
            isKindOfClass: [NSTextTab class]];
}

- (void) rulerView: (NSRulerView *) rulerView
        didRemoveMarker: (NSRulerMarker *) marker
{
    id representedObject = marker.representedObject;
    if ([representedObject isKindOfClass: [NSTextTab class]]) {
        NSTextTab *textTab = (NSTextTab *) representedObject;

        // Change the tab stop value for all of the selection
        NSRange range = [self rangeForUserParagraphAttributeChange];
        NSUInteger location = range.location;

        [_textStorage beginEditing];
        while (location < NSMaxRange(range)) {
            NSRange effectiveRange;
            NSParagraphStyle *style =
                    [_textStorage attribute: NSParagraphStyleAttributeName
                                    atIndex: location
                             effectiveRange: &effectiveRange];
            NSRange rangeToChange = NSIntersectionRange(effectiveRange, range);
            if (style == nil) {
                style = [NSParagraphStyle defaultParagraphStyle];
            }
            // Copy the paragraph style, changing only the tab
            NSMutableParagraphStyle *newStyle =
                    [[style mutableCopy] autorelease];
            NSMutableArray *tabstops =
                    [[[newStyle tabStops] mutableCopy] autorelease];
            [tabstops removeObject: textTab];
            [newStyle setTabStops: tabstops];
            [_textStorage addAttribute: NSParagraphStyleAttributeName
                                 value: newStyle
                                 range: rangeToChange];
            location = NSMaxRange(effectiveRange);
        }
        [_textStorage endEditing];

        // Update the typing attributes
        NSParagraphStyle *style =
                [_typingAttributes objectForKey: NSParagraphStyleAttributeName];
        if (style == nil) {
            style = [NSParagraphStyle defaultParagraphStyle];
        }
        // Copy the paragraph style, changing only the tab
        NSMutableParagraphStyle *newStyle = [[style mutableCopy] autorelease];
        NSMutableArray *tabstops =
                [[[newStyle tabStops] mutableCopy] autorelease];
        [tabstops removeObject: textTab];
        [newStyle setTabStops: tabstops];
        if (![_typingAttributes isKindOfClass: [NSMutableDictionary class]]) {
            NSDictionary *dict = [_typingAttributes mutableCopy];
            [_typingAttributes release];
            _typingAttributes = dict;
        }
        [(NSMutableDictionary *) _typingAttributes
                setObject: newStyle
                   forKey: NSParagraphStyleAttributeName];

        marker.representedObject = nil;

        [self didChangeText];
    }
}

- (id) replacementObjectForKeyedArchiver {
    NSUnimplementedMethod();
    return self;
}
- (NSTextLayoutOrientation) layoutOrientation {
    return _layoutOrientation;
}

- (void) setLayoutOrientation: (NSTextLayoutOrientation) orientation {
    _layoutOrientation = orientation;
}

- (BOOL) isIncrementalSearchingEnabled {
    return _incrementalSearchingEnabled;
}

- (BOOL) usesFindBar {
    return _usesFindBar;
}

- (BOOL) usesInspectorBar {
    return _usesInspectorBar;
}

- (void) setIncrementalSearchingEnabled: (BOOL) value {
    _incrementalSearchingEnabled = value;
}

- (void) setUsesFindBar: (BOOL) value {
    _usesFindBar = value;
}

- (void) setUsesInspectorBar: (BOOL) value {
    _usesInspectorBar = value;
}

- (BOOL) isGrammarCheckingEnabled {
    return _grammarCheckingEnabled;
}

- (BOOL) isAutomaticQuoteSubstitutionEnabled {
    return _automaticQuoteSubstitutionEnabled;
}

- (BOOL) isAutomaticDashSubstitutionEnabled {
    return _automaticDashSubstitutionEnabled;
}

- (BOOL) isAutomaticLinkDetectionEnabled {
    return _automaticLinkDetectionEnabled;
}

- (BOOL) isAutomaticDataDetectionEnabled {
    return _automaticDataDetectionEnabled;
}

- (BOOL) isAutomaticTextReplacementEnabled {
    return _automaticTextReplacementEnabled;
}

- (void) setGrammarCheckingEnabled: (BOOL) value {
    _grammarCheckingEnabled = value;
}

- (void) setAutomaticQuoteSubstitutionEnabled: (BOOL) value {
    _automaticQuoteSubstitutionEnabled = value;
}

- (void) setAutomaticDashSubstitutionEnabled: (BOOL) value {
    _automaticDashSubstitutionEnabled = value;
}

- (void) setAutomaticLinkDetectionEnabled: (BOOL) value {
    _automaticLinkDetectionEnabled = value;
}

- (void) setAutomaticDataDetectionEnabled: (BOOL) value {
    _automaticDataDetectionEnabled = value;
}

- (void) setAutomaticTextReplacementEnabled: (BOOL) value {
    _automaticTextReplacementEnabled = value;
}

// Stored only: dropped or pasted graphics aren't handled differently.
- (BOOL) importsGraphics {
    return _importsGraphics;
}

- (void) setImportsGraphics: (BOOL) value {
    _importsGraphics = value;
}

+ (BOOL) _supportsWritingTools {
    return NO;
}

@end

@implementation NSTextView (NSFindIndicatorAndPasteboard)

// There's no find indicator animation; make the range visible instead.
- (void) showFindIndicatorForRange: (NSRange) range {
    [self scrollRangeToVisible: range];
}

// No link panel in Cocotron.
- (void) orderFrontLinkPanel: (id) sender {
}

// Replaces the selection with the pasteboard's contents of the given type:
// RTF/RTFD as attributed text, anything string-like as plain text.
- (BOOL) readSelectionFromPasteboard: (NSPasteboard *) pasteboard
                                type: (NSString *) type
{
    NSData *data = nil;
    NSAttributedString *attributed = nil;

    if ([type isEqualToString: NSPasteboardTypeRTFD] || [type isEqualToString: NSRTFDPboardType]) {
        data = [pasteboard dataForType: type];
        if (data != nil)
            attributed = [[[NSAttributedString alloc] initWithRTFD: data documentAttributes: NULL] autorelease];
    } else if ([type isEqualToString: NSPasteboardTypeRTF] || [type isEqualToString: NSRTFPboardType]) {
        data = [pasteboard dataForType: type];
        if (data != nil)
            attributed = [[[NSAttributedString alloc] initWithRTF: data documentAttributes: NULL] autorelease];
    }

    if (attributed != nil) {
        NSRange selection = [self selectedRange];
        if (![self shouldChangeTextInRange: selection replacementString: [attributed string]])
            return NO;
        [[self textStorage] replaceCharactersInRange: selection withAttributedString: attributed];
        [self setSelectedRange: NSMakeRange(selection.location + [attributed length], 0)];
        [self didChangeText];
        return YES;
    }

    NSString *string = [pasteboard stringForType: type];
    if (string == nil)
        return NO;
    [self insertText: string];
    return YES;
}

@end

@implementation NSTextView (NSTextViewLayoutOrientationAndHighlights)

+ (NSArray *) _textHighlightMenuItems {
    return [NSArray array];
}

- (BOOL) usesAdaptiveColorMappingForDarkAppearance {
    return _usesAdaptiveColorMappingForDarkAppearance;
}

- (void) setUsesAdaptiveColorMappingForDarkAppearance: (BOOL) flag {
    _usesAdaptiveColorMappingForDarkAppearance = flag;
}

- (void) changeLayoutOrientation: (id) sender {
    [self setLayoutOrientation: [self layoutOrientation] ==
                                                NSTextLayoutOrientationVertical
                                        ? NSTextLayoutOrientationHorizontal
                                        : NSTextLayoutOrientationVertical];
}

// NSText.h: the base writing direction of the whole text, like -setAlignment:.
// It lives in the paragraph styles, so the getter reads the typing attributes'
// style (the default style before any is set), which -setBaseWritingDirection:
// range: keeps in step with the text it changes.
- (NSWritingDirection) baseWritingDirection {
    NSParagraphStyle *style = [[self typingAttributes]
            objectForKey: NSParagraphStyleAttributeName];

    if (style == nil)
        style = [NSParagraphStyle defaultParagraphStyle];
    return [style baseWritingDirection];
}

- (void) setBaseWritingDirection: (NSWritingDirection) direction {
    [self setBaseWritingDirection: direction
                            range: NSMakeRange(0, [[self textStorage] length])];
}

// Sets the paragraph styles' writing direction over the range, with undo, and
// in the typing attributes when the insertion point is in the range.
- (void) setBaseWritingDirection: (NSWritingDirection) direction
                           range: (NSRange) range
{
    NSTextStorage *storage = [self textStorage];
    if (NSMaxRange(range) > [storage length])
        [NSException raise: NSRangeException
                    format: @"%@: range %@ beyond length %lu",
                            NSStringFromSelector(_cmd),
                            NSStringFromRange(range),
                            (unsigned long) [storage length]];

    if (range.length > 0) {
        if (![self shouldChangeTextInRange: range replacementString: nil])
            return;
        [self _registerAttributesUndoForRange: range];
        [storage setBaseWritingDirection: direction range: range];
        [self didChangeText];
    }

    NSRange selection = [self selectedRange];
    if (selection.location >= range.location &&
        selection.location <= NSMaxRange(range)) {
        NSMutableDictionary *attributes =
                [[[self typingAttributes] mutableCopy] autorelease];
        NSParagraphStyle *style =
                [attributes objectForKey: NSParagraphStyleAttributeName];
        NSMutableParagraphStyle *changed =
                [[(style ? style : [NSParagraphStyle defaultParagraphStyle])
                        mutableCopy] autorelease];
        [changed setBaseWritingDirection: direction];
        [attributes setObject: changed forKey: NSParagraphStyleAttributeName];
        [self setTypingAttributes: attributes];
    }
}

- (void) _darlingMakeBaseWritingDirection: (NSWritingDirection) direction {
    if ([self selectedRange].location == NSNotFound)
        return;
    NSRange range = [self rangeForUserParagraphAttributeChange];
    if (range.location == NSNotFound)
        return;
    [self setBaseWritingDirection: direction range: range];
}

- (void) makeBaseWritingDirectionNatural: (id) sender {
    [self _darlingMakeBaseWritingDirection: NSWritingDirectionNatural];
}

- (void) makeBaseWritingDirectionLeftToRight: (id) sender {
    [self _darlingMakeBaseWritingDirection: NSWritingDirectionLeftToRight];
}

- (void) makeBaseWritingDirectionRightToLeft: (id) sender {
    [self _darlingMakeBaseWritingDirection: NSWritingDirectionRightToLeft];
}

@end

// The container follows its text view's frame (NSTextContainer observes the frame
// change and calls this). Kept in AppKit, with the view, and written against the
// container's public accessors, so it also works on a container that is not
// Cocotron's.
@implementation NSTextContainer (NSTextContainer_textViewTracking)

- (void) _darlingResizeToTextView {
    NSTextView *textView = [self textView];
    NSSize newSize = [self containerSize];
    NSSize tracked =
            [textView _textContainerSizeForViewSize: [textView frame].size];

    if ([self widthTracksTextView])
        newSize.width = tracked.width;
    if ([self heightTracksTextView])
        newSize.height = tracked.height;
    [self setContainerSize: newSize];
}

@end

// The glyphs of the soft (wrapped) line that holds a character, for the visual
// keyboard movement commands. It lives in AppKit, with them, and uses the layout
// manager's public API only, so it also works on a layout manager that is not
// Cocotron's. A glyph has no layout when its line fragment rect is empty.
@implementation NSLayoutManager (NSLayoutManager_visualKeyboardMovement)

static BOOL glyphHasLayout(NSLayoutManager *manager, NSUInteger glyphIndex) {
    return !NSEqualRects([manager lineFragmentRectForGlyphAtIndex: glyphIndex
                                                   effectiveRange: NULL],
                         NSZeroRect);
}

- (NSRange) _softLineRangeForCharacterAtIndex: (NSUInteger) location {
    NSUInteger length = [[[self textStorage] string] length];
    if (length == 0)
        return NSMakeRange(0, 0);
    if (location >= length)
        location = length - 1;

    // The insertion point at EOF belongs to the last glyph's line.
    NSRange result = [self glyphRangeForCharacterRange: NSMakeRange(location, 0)
                                  actualCharacterRange: NULL];
    if (!glyphHasLayout(self, result.location))
        return result;

    CGFloat origin = [self locationForGlyphAtIndex: result.location].y;
    NSUInteger i = result.location, j = result.location;

    while (i > 0 && glyphHasLayout(self, i - 1) &&
           [self locationForGlyphAtIndex: i - 1].y == origin)
        i--;
    while (glyphHasLayout(self, j) &&
           [self locationForGlyphAtIndex: j].y == origin)
        j++;

    result.location = i;
    result.length = j - i;
    return [self characterRangeForGlyphRange: result actualGlyphRange: NULL];
}

@end
