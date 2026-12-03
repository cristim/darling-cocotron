/* Copyright (c) 2006-2007 Christopher J. W. Lloyd <cjwl@objc.net>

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

#import "NSTextStorage_concrete.h"
#import <AppKit/NSAttributedString.h>
#import <AppKit/NSLayoutManager.h>
#import <AppKit/NSTextStorage.h>
#import <Foundation/NSKeyedArchiver.h>

NSString *const NSTextStorageWillProcessEditingNotification =
        @"NSTextStorageWillProcessEditingNotification";
NSString *const NSTextStorageDidProcessEditingNotification =
        @"NSTextStorageDidProcessEditingNotification";

@implementation NSTextStorage

+ allocWithZone: (NSZone *) zone {
    if (self == [NSTextStorage class])
        return NSAllocateObject([NSTextStorage_concrete class], 0, NULL);

    return NSAllocateObject(self, 0, zone);
}

- init {
    if ((self = [super init]) == nil)
        return nil;
    _layoutManagers = [NSMutableArray new];
    _editedRange = NSMakeRange(NSNotFound, 0);
    return self;
}

- initWithCoder: (NSCoder *) coder {
    _layoutManagers = [NSMutableArray new];
    _editedRange = NSMakeRange(NSNotFound, 0);
    return self;
}

- (void) encodeWithCoder: (NSCoder *) coder {
}

- initWithString: (NSString *) string {
    _layoutManagers = [NSMutableArray new];
    _editedRange = NSMakeRange(NSNotFound, 0);
    return self;
}

- (void) dealloc {
    [_layoutManagers release];
    [super dealloc];
}

- delegate {
    return _delegate;
}

- (NSArray *) layoutManagers {
    return _layoutManagers ?: [NSArray array];
}

- (NSInteger) changeInLength {
    return _changeInLength;
}

- (NSUInteger) editedMask {
    return _editedMask;
}

- (NSRange) editedRange {
    return _editedRange;
}

- (void) setDelegate: delegate {
    _delegate = delegate;
}

- (void) addLayoutManager: (NSLayoutManager *) layoutManager {
    if (layoutManager == nil)
        return;
    // A subclass made with -init has no array yet (only -initWithString: and -initWithCoder: make it), and a message to a nil array
    // answers 0, which is not NSNotFound: the layout manager was never registered and never told about edits.
    if (_layoutManagers == nil)
        _layoutManagers = [NSMutableArray new];
    if ([_layoutManagers indexOfObjectIdenticalTo: layoutManager] != NSNotFound)
        return;
    [_layoutManagers addObject: layoutManager];
    [layoutManager setTextStorage: self];
}

- (void) removeLayoutManager: (NSLayoutManager *) layoutManager {
    [_layoutManagers removeObjectIdenticalTo: layoutManager];
}

- (void) beginEditing {

    if (_beginEditing == 0 && !_flags._isProcessingEditing) {
        _editedMask = 0;
        _editedRange = NSMakeRange(NSNotFound, 0);
        _changeInLength = 0;
    }

    _beginEditing++;
}

- (void) endEditing {
    if (_beginEditing <= 0)
        return;
    _beginEditing--;
    // With nothing edited the edited range is still the "none" value, which a delegate must not see.
    if (_beginEditing == 0 && !_flags._isProcessingEditing) {
        if (_editedMask != 0) {
            _flags._isProcessingEditing = 1;
            @try {
                [self processEditing];
            } @finally {
                _flags._isProcessingEditing = 0;
                _editedMask = 0;
                _editedRange = NSMakeRange(NSNotFound, 0);
                _changeInLength = 0;
            }
        } else {
            _editedRange = NSMakeRange(NSNotFound, 0);
            _changeInLength = 0;
        }
    }
}

// Private UIFoundation method seen sent by Notes (-[ICTableAttachmentViewController updateTiles])
// to ICTableColumnTextStorage (rung 4). GUESS (rung 6): reports whether a beginEditing/endEditing
// batch is open.
- (BOOL) _isEditing {
    return _beginEditing > 0;
}

- (NSRange) invalidatedRange {
    return _editedRange;
}

- (void) processEditing {
    int i, count;

    if ([_delegate respondsToSelector: @selector
                   (textStorage:willProcessEditing:range:changeInLength:)])
        [_delegate textStorage: self
                willProcessEditing: [self editedMask]
                             range: [self editedRange]
                    changeInLength: [self changeInLength]];
    if ([_delegate respondsToSelector: @selector
                   (textStorageWillProcessEditing:)]) {
        NSNotification *note = [NSNotification
                notificationWithName:
                        NSTextStorageWillProcessEditingNotification
                              object: self
                            userInfo: nil];
        [_delegate textStorageWillProcessEditing: note];
    }

    [[NSNotificationCenter defaultCenter]
            postNotificationName: NSTextStorageWillProcessEditingNotification
                          object: self];

    [self fixAttributesInRange: _editedRange];

    if ([_delegate respondsToSelector: @selector
                   (textStorage:didProcessEditing:range:changeInLength:)])
        [_delegate textStorage: self
                didProcessEditing: [self editedMask]
                            range: [self editedRange]
                   changeInLength: [self changeInLength]];
    if ([_delegate
                respondsToSelector: @selector(textStorageDidProcessEditing:)]) {
        NSNotification *note = [NSNotification
                notificationWithName: NSTextStorageDidProcessEditingNotification
                              object: self
                            userInfo: nil];
        [_delegate textStorageDidProcessEditing: note];
    }

    [[NSNotificationCenter defaultCenter]
            postNotificationName: NSTextStorageDidProcessEditingNotification
                          object: self];

    count = [_layoutManagers count];
    for (i = 0; i < count; i++) {
        NSLayoutManager *layout = [_layoutManagers objectAtIndex: i];

        [layout textStorage: self
                          edited: [self editedMask]
                           range: [self editedRange]
                  changeInLength: [self changeInLength]
                invalidatedRange: [self invalidatedRange]];
    }
}

- (void) edited: (NSUInteger) editedMask
                 range: (NSRange) range
        changeInLength: (NSInteger) delta
{
    NSUInteger postLength;
    if (delta >= 0) {
        postLength = range.length + (NSUInteger) delta;
    } else {
        NSUInteger shrink = (NSUInteger) 0 - (NSUInteger) delta;
        postLength = range.length > shrink ? range.length - shrink : 0;
    }

    if (_beginEditing == 0 && !_flags._isProcessingEditing) {
        _editedMask = (unsigned) editedMask;
        _changeInLength = delta;
        _editedRange = NSMakeRange(range.location, postLength);

        _flags._isProcessingEditing = 1;
        @try {
            [self processEditing];
        } @finally {
            _flags._isProcessingEditing = 0;
            _editedMask = 0;
            _editedRange = NSMakeRange(NSNotFound, 0);
            _changeInLength = 0;
        }
    } else {
        _editedMask |= (unsigned) editedMask;
        _changeInLength += delta;

        NSUInteger editStart = range.location;
        NSUInteger editEndBefore = NSMaxRange(range);
        NSUInteger editEndAfter = editStart + postLength;

        if (_editedRange.location == NSNotFound) {
            _editedRange = NSMakeRange(editStart, postLength);
        } else {
            // Map the existing pre-edit range into post-edit coordinates before taking the union.
            NSUInteger oldStart = _editedRange.location;
            NSUInteger oldEnd = NSMaxRange(_editedRange);
            NSUInteger newStart = MIN(oldStart, editStart);
            NSUInteger newEnd;
            if (oldEnd > editEndBefore) {
                if (delta >= 0) {
                    newEnd = oldEnd + (NSUInteger) delta;
                } else {
                    NSUInteger shrink = (NSUInteger) 0 - (NSUInteger) delta;
                    newEnd = (oldEnd > editEndAfter && oldEnd - editEndAfter > shrink)
                            ? oldEnd - shrink
                            : editEndAfter;
                }
            } else {
                newEnd = editEndAfter;
            }
            _editedRange = NSMakeRange(newStart, newEnd - newStart);
        }
    }
}

- (void) setFont: (NSFont *) font {
    [self addAttribute: NSFontAttributeName
                 value: font
                 range: NSMakeRange(0, [self length])];
}

- (void) ensureAttributesAreFixedInRange: (NSRange) range {
    static BOOL sIsFixing = NO;
    if (sIsFixing || _beginEditing > 0)
        return;
    sIsFixing = YES;
    @try {
        [self fixAttributesInRange: range];
    } @finally {
        sIsFixing = NO;
    }
}

@end
