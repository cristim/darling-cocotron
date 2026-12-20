//
//  NSUndoTextOperation.m
//  AppKit
//
//  Created by Airy ANDRE on 23/11/12.
//
//

#import "NSUndoTextOperation.h"

#import <AppKit/NSRaise.h>

@implementation NSUndoTextOperation
- (id) initWithAffectedRange: (NSRange) affectedRange
               layoutManager: (NSLayoutManager *) layoutManager
                 undoManager: (NSUndoManager *) undoManager
{
    if ((self = [super init])) {
        _affectedRange = affectedRange;
        _layoutManager = [layoutManager retain];
        _undoManager = [undoManager retain];
    }
    return self;
}

- (void) dealloc {
    [_undoManager release];
    [_layoutManager release];

    [super dealloc];
}

- (void) undoRedo: (NSTextStorage *) textStorage {
    NSInvalidAbstractInvocation();
}

- (NSTextView *) firstTextViewForTextStorage: (NSTextStorage *) textStorage {
    return [[textStorage.layoutManagers objectAtIndex: 0] firstTextView];
    ;
}

- (BOOL) isSupportingCoalescing {
    return NO;
}

- (NSRange) affectedRange {
    return _affectedRange;
}

- (void) setAffectedRange: (NSRange) range {
    _affectedRange = range;
}

- (NSUndoManager *) undoManager {
    return _undoManager;
}

- (void) setUndoManager: (NSUndoManager *) undoManager {
    undoManager = [undoManager retain];
    [_undoManager release];
    _undoManager = undoManager;
}

@end

@implementation NSUndoTyping
- (id) initWithAffectedRange: (NSRange) affectedRange
               layoutManager: (NSLayoutManager *) layoutManager
                 undoManager: (NSUndoManager *) undoManager
            replacementRange: (NSRange) replacementRange
{
    if ((self = [super initWithAffectedRange: affectedRange
                               layoutManager: layoutManager
                                 undoManager: undoManager])) {
        _replacementRange = replacementRange;
        NSTextStorage *storage = layoutManager.textStorage;
        if (affectedRange.location == NSNotFound || affectedRange.location > [storage length])
            affectedRange = NSMakeRange([storage length], 0);
        if (affectedRange.location + affectedRange.length > [storage length])
            affectedRange.length = [storage length] - affectedRange.location;
        _attributedString = [[storage
                attributedSubstringFromRange: affectedRange] mutableCopy];
    }
    return self;
}

- (void) dealloc {
    [_attributedString release];
    [super dealloc];
}

- (BOOL) coalesceAffectedRange: (NSRange) affectedRange
              replacementRange: (NSRange) replacementRange
                 selectedRange: (NSRange) selectedRange
                          text: (NSAttributedString *) string
{
    if (affectedRange.location == NSNotFound || replacementRange.location == NSNotFound || selectedRange.location == NSNotFound)
        return NO;

    // - selection is at the end of the known replaced range and zero length and
    // the affected & replacement range location matches
    if ((selectedRange.length == 0) &&
        (selectedRange.location == NSMaxRange(_replacementRange)) &&
        (affectedRange.location == replacementRange.location)) {
        if (replacementRange.length > 0) {
            // Extending the replacement range - new text is just added
            _replacementRange.length += replacementRange.length;
            return YES;
        } else {
            // First try to shorten the replacement range (we're deleting some
            // chars previously inserted)
            if (_replacementRange.length > affectedRange.length) {
                _replacementRange.length -= affectedRange.length;
            } else {
                // Then, when empty, extend the affected range (we're attacking
                // the original text - we must save it from being forgotten)
                int delta = affectedRange.length - _replacementRange.length;
                _replacementRange.length = 0;
                if (_replacementRange.location >= delta)
                    _replacementRange.location -= delta;
                else
                    _replacementRange.location = 0;

                _affectedRange.length += delta;
                if (_affectedRange.location >= delta)
                    _affectedRange.location -= delta;
                else
                    _affectedRange.location = 0;

                if (_affectedRange.location + delta <= [string length]) {
                    NSAttributedString *killedString = [string
                            attributedSubstringFromRange: NSMakeRange(
                                                                  _affectedRange
                                                                          .location,
                                                                  delta)];
                    [_attributedString insertAttributedString: killedString
                                                      atIndex: 0];
                }
            }
            return YES;
        }
    }
    // We can't coalesce the new change
    return NO;
}

- (void) undoRedo: (NSTextStorage *) textStorage {
    [[self firstTextViewForTextStorage: textStorage] breakUndoCoalescing];

    // Register the undo/redo operation
    NSUndoTyping *undoOperation = [[[[self class] alloc]
            initWithAffectedRange: _replacementRange
                    layoutManager: _layoutManager
                      undoManager: _undoManager
                 replacementRange: _affectedRange] autorelease];
    [[_undoManager prepareWithInvocationTarget: undoOperation]
            undoRedo: textStorage];

    // Undo the change
    // Reset the old value and select it
    [textStorage replaceCharactersInRange: _replacementRange
                     withAttributedString: _attributedString];
    [[self firstTextViewForTextStorage: textStorage]
            setSelectedRange: _affectedRange];

    [[self firstTextViewForTextStorage: textStorage] didChangeText];
}

- (BOOL) isSupportingCoalescing {
    return YES;
}

@end

@implementation NSUndoSetAttributes
- (id) initWithAffectedRange: (NSRange) affectedRange
               layoutManager: (NSLayoutManager *) layoutManager
                 undoManager: (NSUndoManager *) undoManager
{
    if ((self = [super initWithAffectedRange: affectedRange
                               layoutManager: layoutManager
                                 undoManager: undoManager])) {
        // One {range, attributes} pair per attribute run of the affected range,
        // so undo can put the attributes back with NSTextStorage's public API.
        NSTextStorage *textStorage = layoutManager.textStorage;
        _savedRuns = [[NSMutableArray alloc] init];
        NSUInteger location = affectedRange.location;
        // integration fix (#575 empty-range rule on #571's code): no attributes to save for an empty range
        while (location < NSMaxRange(affectedRange) && location < [textStorage length]) {
            NSRange effectiveRange;
            NSDictionary *attrs = [textStorage attributesAtIndex: location
                                                  effectiveRange: &effectiveRange];
            NSRange runRange = NSIntersectionRange(affectedRange, effectiveRange);
            [_savedRuns addObject: @[ [NSValue valueWithRange: runRange],
                                      [[attrs copy] autorelease] ]];
            location = NSMaxRange(effectiveRange);
        }
    }
    return self;
}

- (void) dealloc {
    [_savedRuns release];

    [super dealloc];
}

- (void) undoRedo: (NSTextStorage *) textStorage {
    [[self firstTextViewForTextStorage: textStorage] breakUndoCoalescing];

    // Register the undo/redo operation
    NSUndoSetAttributes *undoOperation = [[[[self class] alloc]
            initWithAffectedRange: _affectedRange
                    layoutManager: _layoutManager
                      undoManager: _undoManager] autorelease];
    [[_undoManager prepareWithInvocationTarget: undoOperation]
            undoRedo: textStorage];

    // Undo the change
    [textStorage beginEditing];
    for (NSArray *run in _savedRuns)
        [textStorage setAttributes: run[1] range: [run[0] rangeValue]];
    [textStorage endEditing];

    [[self firstTextViewForTextStorage: textStorage] didChangeText];
}
@end

@implementation NSUndoReplaceCharacters
- (id) initWithAffectedRange: (NSRange) affectedRange
               layoutManager: (NSLayoutManager *) layoutManager
                 undoManager: (NSUndoManager *) undoManager
            replacementRange: (NSRange) replacementRange
{
    if ((self = [super initWithAffectedRange: affectedRange
                               layoutManager: layoutManager
                                 undoManager: undoManager])) {
        _replacementRange = replacementRange;
        NSTextStorage *storage = layoutManager.textStorage;
        if (affectedRange.location == NSNotFound || affectedRange.location > [storage length])
            affectedRange = NSMakeRange([storage length], 0);
        if (affectedRange.location + affectedRange.length > [storage length])
            affectedRange.length = [storage length] - affectedRange.location;
        _attributedString = [[storage
                attributedSubstringFromRange: affectedRange] retain];
    }
    return self;
}

- (void) dealloc {
    [_attributedString release];

    [super dealloc];
}

- (void) undoRedo: (NSTextStorage *) textStorage {
    [[self firstTextViewForTextStorage: textStorage] breakUndoCoalescing];

    // Register the undo/redo operation
    NSUndoReplaceCharacters *undoOperation = [[[[self class] alloc]
            initWithAffectedRange: _replacementRange
                    layoutManager: _layoutManager
                      undoManager: _undoManager
                 replacementRange: _affectedRange] autorelease];
    [[_undoManager prepareWithInvocationTarget: undoOperation]
            undoRedo: textStorage];

    // Undo the change
    // Reset the old value and select it
    [textStorage replaceCharactersInRange: _replacementRange
                     withAttributedString: _attributedString];
    [[self firstTextViewForTextStorage: textStorage]
            setSelectedRange: _affectedRange];

    [[self firstTextViewForTextStorage: textStorage] didChangeText];
}
@end
