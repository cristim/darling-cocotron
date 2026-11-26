/*
 This file is part of Darling.

 Copyright (C) 2026 Darling developers

 Darling is free software: you can redistribute it and/or modify
 it under the terms of the GNU General Public License as published by
 the Free Software Foundation, either version 3 of the License, or
 (at your option) any later version.

 Darling is distributed in the hope that it will be useful,
 but WITHOUT ANY WARRANTY; without even the implied warranty of
 MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 GNU General Public License for more details.

 You should have received a copy of the GNU General Public License
 along with Darling.  If not, see <http://www.gnu.org/licenses/>.
*/

// Minimal TextKit 2 (NSTextRange, NSTextContentManager, NSTextContentStorage,
// NSTextLayoutManager), written from the public AppKit documentation. The
// content lives in an NSTextStorage and layout is done by a TextKit 1
// NSLayoutManager, so apps that create TextKit 2 objects can bind and use the
// basics; there are no text elements, text layout fragments or viewport layout.

#import <AppKit/NSAttributedString.h>
#import <AppKit/NSLayoutManager.h>
#import <AppKit/NSTextContainer.h>
#import <AppKit/NSTextContentManager.h>
#import <AppKit/NSTextElement.h>
#import <AppKit/NSTextLayoutFragment.h>
#import <AppKit/NSTextLayoutManager.h>
#import <AppKit/NSTextRange.h>
#import <AppKit/NSTextStorage.h>
#import <AppKit/NSTextView.h>
#import <AppKit/NSTextViewportLayoutController.h>
#import <objc/runtime.h>

NSString *const NSTextContentStorageUnsupportedAttributeAddedNotification =
        @"NSTextContentStorageUnsupportedAttributeAddedNotification";
NSAttributedStringDocumentReadingOptionKey const
        NSTextKit1ListMarkerFormatDocumentOption =
                @"NSTextKit1ListMarkerFormatDocumentOption";

#pragma mark - Locations

// A character offset into an NSTextContentStorage.
@interface _NSTextOffsetLocation : NSObject <NSTextLocation, NSCopying> {
    NSUInteger _offset;
}
+ (instancetype) locationWithOffset: (NSUInteger) offset;
- (NSUInteger) offset;
@end

@implementation _NSTextOffsetLocation

+ (instancetype) locationWithOffset: (NSUInteger) offset {
    _NSTextOffsetLocation *location = [[[self alloc] init] autorelease];
    location->_offset = offset;
    return location;
}

- (NSUInteger) offset {
    return _offset;
}

- (NSComparisonResult) compare: (id<NSTextLocation>) location {
    if (![(id) location isKindOfClass: [_NSTextOffsetLocation class]])
        return (NSComparisonResult) (-[location compare: self]);

    NSUInteger other = ((_NSTextOffsetLocation *) location)->_offset;
    if (_offset < other)
        return NSOrderedAscending;
    if (_offset > other)
        return NSOrderedDescending;
    return NSOrderedSame;
}

- (BOOL) isEqual: (id) object {
    return [object isKindOfClass: [_NSTextOffsetLocation class]] &&
           ((_NSTextOffsetLocation *) object)->_offset == _offset;
}

- (NSUInteger) hash {
    return _offset;
}

- (id) copyWithZone: (NSZone *) zone {
    return [self retain];
}

- (NSString *) description {
    return [NSString stringWithFormat: @"%lu", (unsigned long) _offset];
}

@end

#pragma mark - NSTextRange

@implementation NSTextRange

- (instancetype) initWithLocation: (id<NSTextLocation>) location
                      endLocation: (id<NSTextLocation>) endLocation
{
    self = [super init];
    if (self == nil)
        return nil;

    if (location == nil) {
        [self release];
        return nil;
    }
    if (endLocation == nil)
        endLocation = location;
    if ([location compare: endLocation] == NSOrderedDescending) {
        [self release];
        return nil;
    }

    _location = [(id) location retain];
    _endLocation = [(id) endLocation retain];
    return self;
}

- (instancetype) initWithLocation: (id<NSTextLocation>) location {
    return [self initWithLocation: location endLocation: nil];
}

- (void) dealloc {
    [(id) _location release];
    [(id) _endLocation release];
    [super dealloc];
}

- (id<NSTextLocation>) location {
    return _location;
}

- (id<NSTextLocation>) endLocation {
    return _endLocation;
}

- (BOOL) isEmpty {
    return [_location compare: _endLocation] == NSOrderedSame;
}

- (BOOL) isEqualToTextRange: (NSTextRange *) textRange {
    return textRange != nil &&
           [_location compare: textRange.location] == NSOrderedSame &&
           [_endLocation compare: textRange.endLocation] == NSOrderedSame;
}

- (BOOL) isEqual: (id) object {
    return [object isKindOfClass: [NSTextRange class]] &&
           [self isEqualToTextRange: object];
}

- (NSUInteger) hash {
    return [(id) _location hash] ^ ([(id) _endLocation hash] << 1);
}

- (BOOL) containsLocation: (id<NSTextLocation>) location {
    return [location compare: _location] != NSOrderedAscending &&
           [location compare: _endLocation] == NSOrderedAscending;
}

- (BOOL) containsRange: (NSTextRange *) textRange {
    return [textRange.location compare: _location] != NSOrderedAscending &&
           [textRange.endLocation compare: _endLocation] !=
                   NSOrderedDescending;
}

- (BOOL) intersectsWithTextRange: (NSTextRange *) textRange {
    return [_location compare: textRange.endLocation] == NSOrderedAscending &&
           [textRange.location compare: _endLocation] == NSOrderedAscending;
}

- (NSTextRange *) textRangeByIntersectingWithTextRange:
        (NSTextRange *) textRange
{
    id<NSTextLocation> start =
            [_location compare: textRange.location] == NSOrderedAscending
                    ? textRange.location
                    : _location;
    id<NSTextLocation> end =
            [_endLocation compare: textRange.endLocation] == NSOrderedDescending
                    ? textRange.endLocation
                    : _endLocation;

    if ([start compare: end] == NSOrderedDescending)
        return nil;
    return [[[NSTextRange alloc] initWithLocation: start endLocation: end]
            autorelease];
}

- (NSTextRange *) textRangeByFormingUnionWithTextRange:
        (NSTextRange *) textRange
{
    id<NSTextLocation> start =
            [_location compare: textRange.location] == NSOrderedDescending
                    ? textRange.location
                    : _location;
    id<NSTextLocation> end =
            [_endLocation compare: textRange.endLocation] == NSOrderedAscending
                    ? textRange.endLocation
                    : _endLocation;

    return [[[NSTextRange alloc] initWithLocation: start endLocation: end]
            autorelease];
}

- (id) copyWithZone: (NSZone *) zone {
    return [self retain];
}

- (NSString *) description {
    return [NSString stringWithFormat: @"<%@ %p> %@-%@", [self class], self,
                                       _location, _endLocation];
}

@end

#pragma mark - NSTextLayoutManager (private)

@interface NSTextLayoutManager (NSTextContentManagerPrivate)
- (void) _setTextContentManager: (NSTextContentManager *) manager;
@end

// Weak associations (defined below) and their keys.
static id NSTextKit2WeakAssociation(id owner, const void *key);
static void NSTextKit2SetWeakAssociation(id owner, const void *key, id object);
static const char NSTextContainerTextLayoutManagerKey;
static const char NSTextLayoutManagerDelegateKey;
static const char NSTextContentManagerDelegateKey;

#pragma mark - NSTextContentManager

@implementation NSTextContentManager

- (instancetype) init {
    self = [super init];
    if (self != nil) {
        _textLayoutManagers = [[NSMutableArray alloc] init];
        _automaticallySynchronizesTextLayoutManagers = YES;
        _automaticallySynchronizesToBackingStore = YES;
    }
    return self;
}

- (void) dealloc {
    for (NSTextLayoutManager *manager in _textLayoutManagers)
        [manager _setTextContentManager: nil];
    [_textLayoutManagers release];
    [super dealloc];
}

- (id<NSTextContentManagerDelegate>) delegate {
    return NSTextKit2WeakAssociation(self, &NSTextContentManagerDelegateKey);
}

- (void) setDelegate: (id<NSTextContentManagerDelegate>) delegate {
    NSTextKit2SetWeakAssociation(self, &NSTextContentManagerDelegateKey, delegate);
}

- (NSArray *) textLayoutManagers {
    return [[_textLayoutManagers copy] autorelease];
}

- (NSTextLayoutManager *) primaryTextLayoutManager {
    return _primaryTextLayoutManager;
}

- (void) setPrimaryTextLayoutManager: (NSTextLayoutManager *) manager {
    if (manager == nil ||
        [_textLayoutManagers indexOfObjectIdenticalTo: manager] != NSNotFound)
        _primaryTextLayoutManager = manager;
}

- (BOOL) automaticallySynchronizesTextLayoutManagers {
    return _automaticallySynchronizesTextLayoutManagers;
}

- (void) setAutomaticallySynchronizesTextLayoutManagers: (BOOL) value {
    _automaticallySynchronizesTextLayoutManagers = value;
}

- (BOOL) automaticallySynchronizesToBackingStore {
    return _automaticallySynchronizesToBackingStore;
}

- (void) setAutomaticallySynchronizesToBackingStore: (BOOL) value {
    _automaticallySynchronizesToBackingStore = value;
}

- (BOOL) includesTextListMarkers {
    return _includesTextListMarkers;
}

- (void) setIncludesTextListMarkers: (BOOL) value {
    _includesTextListMarkers = value;
}

- (void) addTextLayoutManager: (NSTextLayoutManager *) manager {
    if (manager == nil ||
        [_textLayoutManagers indexOfObjectIdenticalTo: manager] != NSNotFound)
        return;

    // The old content manager may hold the only reference, so keep the manager
    // alive while it moves.
    [manager retain];
    [manager.textContentManager removeTextLayoutManager: manager];
    [_textLayoutManagers addObject: manager];
    if (_primaryTextLayoutManager == nil)
        _primaryTextLayoutManager = manager;
    [manager _setTextContentManager: self];
    [manager release];
}

- (void) removeTextLayoutManager: (NSTextLayoutManager *) manager {
    NSUInteger index = [_textLayoutManagers indexOfObjectIdenticalTo: manager];
    if (index == NSNotFound)
        return;

    [manager retain];
    [_textLayoutManagers removeObjectAtIndex: index];
    if (_primaryTextLayoutManager == manager)
        _primaryTextLayoutManager = [_textLayoutManagers firstObject];
    [manager _setTextContentManager: nil];
    [manager release];
}

- (NSTextRange *) documentRange {
    return [[[NSTextRange alloc]
            initWithLocation: [_NSTextOffsetLocation locationWithOffset: 0]]
            autorelease];
}

- (id<NSTextLocation>) locationFromLocation: (id<NSTextLocation>) location
                                 withOffset: (NSInteger) offset
{
    return nil;
}

- (NSInteger) offsetFromLocation: (id<NSTextLocation>) from
                      toLocation: (id<NSTextLocation>) to
{
    return 0;
}

- (BOOL) hasEditingTransaction {
    return _editingTransactionDepth > 0;
}

- (void) performEditingTransactionUsingBlock: (void (^)(void)) transaction {
    _editingTransactionDepth++;
    @try {
        if (transaction)
            transaction();
    } @finally {
        _editingTransactionDepth--;
    }
}

- (id<NSTextLocation>) enumerateTextElementsFromLocation: (id<NSTextLocation>) textLocation
                                                 options: (NSTextContentManagerEnumerationOptions) options
                                              usingBlock: (BOOL (^)(NSTextElement *element)) block
{
    return nil;
}

@end

#pragma mark - NSTextContentStorage

@implementation NSTextContentStorage

- (instancetype) init {
    self = [super init];
    if (self != nil)
        _textStorage = [[NSTextStorage alloc] init];
    return self;
}

- (void) dealloc {
    // Detach layout managers while the text storage is still alive.
    for (NSTextLayoutManager *manager in [self textLayoutManagers])
        [self removeTextLayoutManager: manager];
    [_textStorage release];
    [super dealloc];
}

- (NSTextStorage *) textStorage {
    return _textStorage;
}

- (void) setTextStorage: (NSTextStorage *) textStorage {
    if (textStorage == _textStorage)
        return;

    [textStorage retain];
    // Move each layout manager's TextKit 1 layout manager to the new storage.
    for (NSTextLayoutManager *manager in _textLayoutManagers)
        [manager _setTextContentManager: nil];
    [_textStorage release];
    _textStorage = textStorage;
    for (NSTextLayoutManager *manager in _textLayoutManagers)
        [manager _setTextContentManager: self];
}

- (NSAttributedString *) attributedString {
    return _textStorage;
}

- (void) setAttributedString: (NSAttributedString *) attributedString {
    if (_textStorage == nil)
        [self setTextStorage: [[[NSTextStorage alloc] init] autorelease]];

    NSAttributedString *value = attributedString
                                        ?: [[[NSAttributedString alloc]
                                                   initWithString: @""]
                                                   autorelease];
    [_textStorage beginEditing];
    [_textStorage
            replaceCharactersInRange: NSMakeRange(0, [_textStorage length])
                withAttributedString: value];
    [_textStorage endEditing];
}

- (NSTextRange *) documentRange {
    return [[[NSTextRange alloc]
            initWithLocation: [_NSTextOffsetLocation locationWithOffset: 0]
                 endLocation: [_NSTextOffsetLocation
                                      locationWithOffset: [_textStorage
                                                                  length]]]
            autorelease];
}

- (id<NSTextLocation>) locationFromLocation: (id<NSTextLocation>) location
                                 withOffset: (NSInteger) offset
{
    if (![(id) location isKindOfClass: [_NSTextOffsetLocation class]])
        return nil;

    NSInteger target =
            (NSInteger) ((_NSTextOffsetLocation *) location).offset + offset;
    if (target < 0 || target > (NSInteger) [_textStorage length])
        return nil;
    return [_NSTextOffsetLocation locationWithOffset: (NSUInteger) target];
}

- (NSInteger) offsetFromLocation: (id<NSTextLocation>) from
                      toLocation: (id<NSTextLocation>) to
{
    if (![(id) from isKindOfClass: [_NSTextOffsetLocation class]] ||
        ![(id) to isKindOfClass: [_NSTextOffsetLocation class]])
        return 0;
    return (NSInteger) ((_NSTextOffsetLocation *) to).offset -
           (NSInteger) ((_NSTextOffsetLocation *) from).offset;
}

static NSTextParagraph *makeTextParagraph(NSTextContentManager *content,
                                          NSTextStorage *storage,
                                          NSRange paraRange,
                                          NSTextRange **outRange)
{
    NSTextRange *document = [content documentRange];
    if (document == nil)
        return nil;
    id<NSTextLocation> from = [content locationFromLocation: [document location] withOffset: paraRange.location];
    id<NSTextLocation> to = [content locationFromLocation: [document location] withOffset: NSMaxRange(paraRange)];
    if (from == nil || to == nil)
        return nil;
    NSTextRange *range = [[[NSTextRange alloc] initWithLocation: from endLocation: to] autorelease];
    NSTextParagraph *para = [[[NSTextParagraph alloc] initWithAttributedString:
            [storage attributedSubstringFromRange: paraRange]] autorelease];
    para.textContentManager = content;
    para.elementRange = range;
    if (outRange != NULL)
        *outRange = range;
    return para;
}

- (id<NSTextLocation>) enumerateTextElementsFromLocation: (id<NSTextLocation>) textLocation
                                                 options: (NSTextContentManagerEnumerationOptions) options
                                              usingBlock: (BOOL (^)(NSTextElement *element)) block
{
    NSUInteger length = [_textStorage length];
    if (length == 0 || block == nil)
        return nil;

    BOOL reverse = (options & NSTextContentManagerEnumerationOptionsReverse) != 0;
    NSUInteger pos;
    if (textLocation == nil)
        pos = reverse ? length : 0;
    else if ([(id) textLocation isKindOfClass: [_NSTextOffsetLocation class]])
        pos = MIN(((_NSTextOffsetLocation *) textLocation).offset, length);
    else
        return nil;

    NSString *str = [_textStorage string];
    id<NSTextLocation> last = nil;
    if (!reverse) {
        while (pos < length) {
            NSRange paraRange = [str paragraphRangeForRange: NSMakeRange(pos, 0)];
            if (paraRange.length == 0)
                break;
            NSTextRange *range = nil;
            NSTextParagraph *para = makeTextParagraph(self, _textStorage, paraRange, &range);
            if (para == nil)
                break;
            last = [range location];
            if (!block(para))
                break;
            pos = NSMaxRange(paraRange);
        }
    } else {
        while (pos > 0) {
            NSRange paraRange = [str paragraphRangeForRange: NSMakeRange(pos - 1, 0)];
            if (paraRange.length == 0)
                break;
            NSTextRange *range = nil;
            NSTextParagraph *para = makeTextParagraph(self, _textStorage, paraRange, &range);
            if (para == nil)
                break;
            last = [range location];
            if (!block(para))
                break;
            pos = paraRange.location;
        }
    }
    return last;
}

@end

#pragma mark - Weak associations

// Weak references kept in associated objects, so the classes need no new instance variable (applications subclass them): the text
// container's textLayoutManager and the delegates of a layout manager and a content manager.
@interface _NSTextKit2WeakReference : NSObject {
    id _object; // weak (objc_storeWeak)
}
- (id) object;
- (void) setObject: (id) object;
@end

@implementation _NSTextKit2WeakReference
- (void) dealloc {
    objc_storeWeak(&_object, nil);
    [super dealloc];
}
- (id) object {
    return objc_loadWeak(&_object);
}
- (void) setObject: (id) object {
    objc_storeWeak(&_object, object);
}
@end

static id NSTextKit2WeakAssociation(id owner, const void *key) {
    return [(_NSTextKit2WeakReference *) objc_getAssociatedObject(owner, key) object];
}

static void NSTextKit2SetWeakAssociation(id owner, const void *key, id object) {
    _NSTextKit2WeakReference *reference = objc_getAssociatedObject(owner, key);
    if (reference == nil) {
        if (object == nil)
            return;
        reference = [[[_NSTextKit2WeakReference alloc] init] autorelease];
        objc_setAssociatedObject(owner, key, reference, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    [reference setObject: object];
}

#pragma mark - NSTextContainer back link

@interface NSTextContainer (NSTextContainer_textKit2)
- (void) _darlingSetTextLayoutManager: (NSTextLayoutManager *) manager;
@end

@implementation NSTextContainer (NSTextContainer_textKit2)

- (NSTextLayoutManager *) textLayoutManager {
    return NSTextKit2WeakAssociation(self, &NSTextContainerTextLayoutManagerKey);
}

- (void) _darlingSetTextLayoutManager: (NSTextLayoutManager *) manager {
    NSTextKit2SetWeakAssociation(self, &NSTextContainerTextLayoutManagerKey, manager);
}

@end

#pragma mark - NSTextViewportLayoutController

@implementation NSTextViewportLayoutController

- (instancetype) initWithTextLayoutManager: (NSTextLayoutManager *) textLayoutManager {
    if ((self = [super init]))
        objc_storeWeak(&_textLayoutManager, textLayoutManager);
    return self;
}

- (void) dealloc {
    objc_storeWeak(&_textLayoutManager, nil);
    objc_storeWeak(&_delegate, nil);
    [_viewportRange release];
    [_renderingSurfaceUpdater release];
    [super dealloc];
}

- (id) renderingSurfaceUpdater {
    return _renderingSurfaceUpdater;
}

// GUESS: the type of this property is not documented. A block (which may live on the stack) is copied, any other object retained.
- (void) setRenderingSurfaceUpdater: (id) updater {
    id kept = [updater isKindOfClass: objc_getClass("NSBlock")] ? [updater copy] : [updater retain];
    [_renderingSurfaceUpdater release];
    _renderingSurfaceUpdater = kept;
}

- (NSTextLayoutManager *) textLayoutManager {
    return objc_loadWeak(&_textLayoutManager);
}

- (id<NSTextViewportLayoutControllerDelegate>) delegate {
    return objc_loadWeak(&_delegate);
}

- (void) setDelegate: (id<NSTextViewportLayoutControllerDelegate>) delegate {
    objc_storeWeak(&_delegate, delegate);
}

- (NSRect) viewportBounds {
    return _viewportBounds;
}

- (NSTextRange *) viewportRange {
    return _viewportRange;
}

// GUESS (the documentation does not say what a layout without fragments reports): the viewport covers the document, and no fragment
// is handed to the delegate because none is produced.
- (void) layoutViewport {
    id delegate = [self delegate];
    if ([delegate respondsToSelector: @selector(textViewportLayoutControllerWillLayout:)])
        [delegate textViewportLayoutControllerWillLayout: self];
    if ([delegate respondsToSelector: @selector(viewportBoundsForTextViewportLayoutController:)])
        _viewportBounds = [delegate viewportBoundsForTextViewportLayoutController: self];

    NSTextLayoutManager *manager = [self textLayoutManager];
    NSTextRange *range = [manager documentRange];
    [manager ensureLayoutForRange: range];
    [range retain];
    [_viewportRange release];
    _viewportRange = range;

    if ([delegate respondsToSelector: @selector(textViewportLayoutControllerDidLayout:)])
        [delegate textViewportLayoutControllerDidLayout: self];
}

// GUESS: lays out the viewport and reports that nothing needs to scroll (the offset of the located fragment is not tracked).
- (CGFloat) relocateViewportToTextLocation: (id<NSTextLocation>) textLocation {
    [self layoutViewport];
    return 0;
}

// GUESS: the documentation says the fragments move; without fragments the stored bounds follow until the delegate is asked again.
- (void) adjustViewportByVerticalOffset: (CGFloat) verticalOffset {
    _viewportBounds.origin.y += verticalOffset;
}

@end

#pragma mark - NSTextLayoutManager

@implementation NSTextLayoutManager

- (instancetype) init {
    self = [super init];
    if (self != nil)
        _layoutManager = [[NSLayoutManager alloc] init];
    return self;
}

- (void) dealloc {
    [_textContentManager removeTextLayoutManager: self];
    [[_layoutManager textStorage] removeLayoutManager: _layoutManager];
    [_textContainer release];
    [_templateTextContainer release];
    [_layoutManager release];
    [super dealloc];
}

- (NSTextContentManager *) textContentManager {
    return _textContentManager;
}

// Called by NSTextContentManager when this layout manager is added or removed.
- (void) _setTextContentManager: (NSTextContentManager *) manager {
    NSTextStorage *oldStorage = [_layoutManager textStorage];
    NSTextStorage *newStorage = nil;

    if ([manager isKindOfClass: [NSTextContentStorage class]])
        newStorage = ((NSTextContentStorage *) manager).textStorage;

    if (oldStorage != newStorage) {
        [_layoutManager retain];
        [oldStorage removeLayoutManager: _layoutManager];
        [newStorage addLayoutManager: _layoutManager];
        [_layoutManager release];
        // The layout manager can now outlive the storage (a text view keeps it alive): it must not keep a dangling pointer.
        if (newStorage == nil)
            [_layoutManager setTextStorage: nil];
    }
    _textContentManager = manager;
}

- (void) replaceTextContentManager: (NSTextContentManager *) manager {
    NSTextContentManager *old = _textContentManager;
    NSArray *managers = old ? [old textLayoutManagers] : @[ self ];

    for (NSTextLayoutManager *layoutManager in managers) {
        [old removeTextLayoutManager: layoutManager];
        [manager addTextLayoutManager: layoutManager];
    }
}

- (NSTextContainer *) textContainer {
    return _textContainer;
}

- (NSArray *) textContainers {
    return _textContainer ? [NSArray arrayWithObject: _textContainer]
                          : [NSArray array];
}

- (void) setTextContainer: (NSTextContainer *) container {
    if (container == _textContainer)
        return;
    [[self retain] autorelease]; // refreshing the old view's keep-alive below may drop its reference to this manager

    [container retain];
    if (_textContainer != nil &&
        [_layoutManager respondsToSelector: @selector
                        (removeTextContainerAtIndex:)]) {
        NSUInteger index = [[_layoutManager textContainers]
                indexOfObjectIdenticalTo: _textContainer];
        if (index != NSNotFound)
            [_layoutManager removeTextContainerAtIndex: index];
    }
    if ([_textContainer textLayoutManager] == self) {
        [_textContainer _darlingSetTextLayoutManager: nil];
        [[_textContainer textView] _darlingKeepTextLayoutManager];
    }
    [_textContainer release];
    _textContainer = container;
    if (container != nil) {
        [container _darlingSetTextLayoutManager: self];
        [_layoutManager addTextContainer: container];
        [[container textView] _darlingKeepTextLayoutManager];
    }
}

- (NSRect) usageBoundsForTextContainer {
    if (_textContainer == nil)
        return NSZeroRect;
    [_layoutManager glyphRangeForTextContainer: _textContainer];
    return [_layoutManager usedRectForTextContainer: _textContainer];
}

- (NSTextRange *) documentRange {
    return [_textContentManager documentRange];
}

- (void) ensureLayoutForRange: (NSTextRange *) range {
    if (_textContainer != nil)
        [_layoutManager glyphRangeForTextContainer: _textContainer];
}

- (NSTextContainer *) templateTextContainer {
    return _templateTextContainer;
}

- (void) setTemplateTextContainer: (NSTextContainer *) container {
    [container retain];
    [_templateTextContainer release];
    _templateTextContainer = container;
}

- (BOOL) usesDefaultHyphenation {
    return _usesDefaultHyphenation;
}

- (void) setUsesDefaultHyphenation: (BOOL) flag {
    _usesDefaultHyphenation = flag;
}

- (NSTextRange *) rangeForTextContainerAtIndex: (NSUInteger) index {
    if (index != 0)
        return nil;
    if (_textContainer == nil)
        return [self documentRange];

    NSRange glyphs = [_layoutManager glyphRangeForTextContainer: _textContainer];
    NSRange characters = [_layoutManager characterRangeForGlyphRange: glyphs
                                                     actualGlyphRange: NULL];
    if (characters.length == 0)
        return [self documentRange];
    return [[[NSTextRange alloc]
            initWithLocation: [_NSTextOffsetLocation
                                      locationWithOffset: characters.location]
                 endLocation: [_NSTextOffsetLocation
                                      locationWithOffset: NSMaxRange(characters)]]
            autorelease];
}

// Locations don't map to glyphs here, so the whole document is invalidated.
- (void) invalidateLayoutForRange: (NSTextRange *) range {
    NSUInteger length = [[_layoutManager textStorage] length];
    [_layoutManager invalidateLayoutForCharacterRange: NSMakeRange(0, length)
                                               isSoft: NO
                                 actualCharacterRange: NULL];
}


- (id<NSTextLocation>) locationFromLocation: (id<NSTextLocation>) location withOffset: (NSInteger) offset {
    return [_textContentManager locationFromLocation: location withOffset: offset];
}

- (NSInteger) offsetFromLocation: (id<NSTextLocation>) from toLocation: (id<NSTextLocation>) to {
    return [_textContentManager offsetFromLocation: from toLocation: to];
}

- (id<NSTextLayoutManagerDelegate>) delegate {
    return NSTextKit2WeakAssociation(self, &NSTextLayoutManagerDelegateKey);
}

- (void) setDelegate: (id<NSTextLayoutManagerDelegate>) delegate {
    NSTextKit2SetWeakAssociation(self, &NSTextLayoutManagerDelegateKey, delegate);
}

// The viewport controller is kept in an associated reference rather than a new instance variable (applications subclass this class).
static const char NSTextLayoutManagerViewportControllerKey;

- (NSTextViewportLayoutController *) textViewportLayoutController {
    NSTextViewportLayoutController *controller = objc_getAssociatedObject(
            self, &NSTextLayoutManagerViewportControllerKey);
    if (controller == nil) {
        controller = [[[NSTextViewportLayoutController alloc]
                initWithTextLayoutManager: self] autorelease];
        objc_setAssociatedObject(self, &NSTextLayoutManagerViewportControllerKey,
                                 controller, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return controller;
}

static const char NSTextLayoutFragmentElementKeepAliveKey;

- (NSTextLayoutFragment *) textLayoutFragmentForPosition: (CGPoint) position {
    NSTextContentManager *content = _textContentManager;
    if (content == nil || _textContainer == nil)
        return nil;
    [self ensureLayoutForRange: nil];
    NSTextStorage *storage = [_layoutManager textStorage];
    NSUInteger length = [storage length];
    if (length == 0)
        return nil;
    CGFloat fraction = 0;
    NSUInteger glyphIndex = [_layoutManager glyphIndexForPoint: position
                                               inTextContainer: _textContainer
                                fractionOfDistanceThroughGlyph: &fraction];
    if (glyphIndex == NSNotFound)
        return nil;
    NSRect lineRect = [_layoutManager lineFragmentRectForGlyphAtIndex: glyphIndex effectiveRange: NULL];
    if (!NSPointInRect(position, lineRect))
        return nil;
    NSUInteger charIndex = [_layoutManager characterIndexForGlyphAtIndex: glyphIndex];
    if (charIndex >= length)
        charIndex = length - 1;
    NSRange paraRange = [[storage string] paragraphRangeForRange: NSMakeRange(charIndex, 0)];
    NSTextRange *range = nil;
    NSTextParagraph *para = makeTextParagraph(content, storage, paraRange, &range);
    if (para == nil || range == nil)
        return nil;
    NSTextLayoutFragment *fragment = [[[NSTextLayoutFragment alloc] initWithTextElement: para range: range] autorelease];
    // NSTextLayoutFragment keeps _textElement weakly; retain the synthetic paragraph for the fragment's lifetime.
    objc_setAssociatedObject(fragment, &NSTextLayoutFragmentElementKeepAliveKey,
                             para, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return fragment;
}

// The segments are the line fragment runs of the TextKit 1 layout (a line with several runs gives several), in the container's
// coordinates. GUESS (the documentation is silent): an empty range gives one zero-width segment at the insertion point, the baseline
// is the y of the glyph's layout location (TextKit 1 stores it in container coordinates), and the options other than RangeNotRequired
// are not applied.
- (void) enumerateTextSegmentsInRange: (NSTextRange *) textRange
                                 type: (NSTextLayoutManagerSegmentType) type
                              options: (NSTextLayoutManagerSegmentOptions) options
                           usingBlock: (BOOL (^)(NSTextRange *textSegmentRange,
                                                 NSRect textSegmentFrame,
                                                 CGFloat baselinePosition,
                                                 NSTextContainer *textContainer)) block
{
    NSTextContentManager *content = _textContentManager;
    NSTextRange *document = [self documentRange];
    NSTextRange *wanted = textRange ? [textRange textRangeByIntersectingWithTextRange: document] : document;
    if (content == nil || _textContainer == nil || wanted == nil || document == nil)
        return;
    NSInteger first = [content offsetFromLocation: [document location] toLocation: [wanted location]];
    NSInteger last = [content offsetFromLocation: [document location] toLocation: [wanted endLocation]];
    if (first < 0 || last < first)
        return;
    [self ensureLayoutForRange: wanted];

    BOOL wantsRanges = !(options & NSTextLayoutManagerSegmentOptionsRangeNotRequired);
    NSTextRange * (^rangeOf)(NSRange) = ^NSTextRange *(NSRange characters) {
        if (!wantsRanges)
            return nil;
        id<NSTextLocation> from = [content locationFromLocation: [document location] withOffset: characters.location];
        id<NSTextLocation> to = [content locationFromLocation: [document location] withOffset: NSMaxRange(characters)];
        return from && to ? [[[NSTextRange alloc] initWithLocation: from endLocation: to] autorelease] : nil;
    };

    if (last == first) {
        NSUInteger length = [[_layoutManager textStorage] length];
        NSRect lineRect = NSZeroRect;
        CGFloat x = 0, baseline = 0;
        if ((NSUInteger) first < length) {
            NSUInteger glyph = [_layoutManager glyphRangeForCharacterRange: NSMakeRange(first, 1)
                                                      actualCharacterRange: NULL].location;
            lineRect = [_layoutManager lineFragmentRectForGlyphAtIndex: glyph effectiveRange: NULL];
            x = [_layoutManager boundingRectForGlyphRange: NSMakeRange(glyph, 1) inTextContainer: _textContainer].origin.x;
            baseline = [_layoutManager locationForGlyphAtIndex: glyph].y;
        } else {
            lineRect = [_layoutManager extraLineFragmentRect];
            if (NSIsEmptyRect(lineRect) && length > 0) {
                NSUInteger glyph = [_layoutManager glyphRangeForCharacterRange: NSMakeRange(length - 1, 1)
                                                          actualCharacterRange: NULL].location;
                lineRect = [_layoutManager lineFragmentUsedRectForGlyphAtIndex: glyph effectiveRange: NULL];
                x = NSMaxX(lineRect);
                baseline = [_layoutManager locationForGlyphAtIndex: glyph].y;
            } else {
                x = lineRect.origin.x;
                baseline = NSMaxY(lineRect);
            }
        }
        block(rangeOf(NSMakeRange(first, 0)), NSMakeRect(x, lineRect.origin.y, 0, lineRect.size.height), baseline, _textContainer);
    } else {
        NSRange glyphs = [_layoutManager glyphRangeForCharacterRange: NSMakeRange(first, last - first)
                                                actualCharacterRange: NULL];
        [_layoutManager enumerateLineFragmentsForGlyphRange: glyphs
                                                 usingBlock: ^(NSRect lineRect, NSRect usedRect, NSTextContainer *container,
                                                               NSRange lineGlyphs, BOOL *stop) {
            NSRange part = NSIntersectionRange(glyphs, lineGlyphs);
            if (part.length == 0)
                return;
            NSRange characters = [_layoutManager characterRangeForGlyphRange: part actualGlyphRange: NULL];
            NSRect frame = [_layoutManager boundingRectForGlyphRange: part inTextContainer: container];
            CGFloat baseline = [_layoutManager locationForGlyphAtIndex: part.location].y;
            if (!block(rangeOf(characters), frame, baseline, container))
                *stop = YES;
        }];
    }
}

@end
