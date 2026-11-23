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

// TextKit 2 layout manager (macOS 12), minimal: layout is done by a TextKit 1
// NSLayoutManager attached to the content storage's NSTextStorage.

#import <AppKit/NSTextContentManager.h>
#import <AppKit/NSTextView.h>

@class NSTextContainer, NSLayoutManager, NSTextLayoutManager, NSTextLayoutFragment, NSTextElement;

@protocol NSTextLayoutManagerDelegate <NSObject>
@optional
- (NSTextLayoutFragment *) textLayoutManager: (NSTextLayoutManager *) textLayoutManager
                textLayoutFragmentForLocation: (id<NSTextLocation>) location
                                inTextElement: (NSTextElement *) textElement;
- (BOOL) textLayoutManager: (NSTextLayoutManager *) textLayoutManager
        shouldBreakLineBeforeLocation: (id<NSTextLocation>) location
                          hyphenating: (BOOL) hyphenating;
- (NSDictionary *) textLayoutManager: (NSTextLayoutManager *) textLayoutManager
        renderingAttributesForLink: (id) link
                        atLocation: (id<NSTextLocation>) location
                 defaultAttributes: (NSDictionary *) renderingAttributes;
@end

@interface NSTextLayoutManager : NSObject {
    NSTextContentManager *_textContentManager; // not retained (it owns us)
    NSTextContainer *_textContainer;
    NSLayoutManager *_layoutManager;
    NSTextContainer *_templateTextContainer;
    BOOL _usesDefaultHyphenation;
}

@property(readonly, assign) NSTextContentManager *textContentManager;
@property(retain) NSTextContainer *textContainer;
@property(readonly) NSArray *textContainers;
@property(readonly) NSRect usageBoundsForTextContainer;
@property(readonly, retain) NSTextRange *documentRange;

- (void) replaceTextContentManager: (NSTextContentManager *) textContentManager;
- (void) ensureLayoutForRange: (NSTextRange *) range;

// Stored only: layout uses textContainer, with no containers made from it.
@property(retain) NSTextContainer *templateTextContainer;
// Stored only (NO by default): there's no hyphenation.
@property BOOL usesDefaultHyphenation;
// Invalidates the TextKit 1 layout of the whole document.
- (void) invalidateLayoutForRange: (NSTextRange *) range;
// The characters laid out in textContainer for index 0 (the whole document
// before layout places any); nil for other indexes.
- (NSTextRange *) rangeForTextContainerAtIndex: (NSUInteger) index;

// Location arithmetic, answered by the text content manager (nil, and 0 for the offset, without one).
- (id<NSTextLocation>) locationFromLocation: (id<NSTextLocation>) location withOffset: (NSInteger) offset;
- (NSInteger) offsetFromLocation: (id<NSTextLocation>) from toLocation: (id<NSTextLocation>) to;

// Stored only: layout does not consult it. Weak: it reads nil once the delegate is gone.
@property(assign) id<NSTextLayoutManagerDelegate> delegate;

@end

// A text view answers the text layout manager of its container (nil for a TextKit 1 view).
@interface NSTextView (NSTextKit2)
+ (instancetype) textViewUsingTextLayoutManager: (BOOL) usingTextLayoutManager;
@property(readonly) NSTextLayoutManager *textLayoutManager;
@property(readonly) NSTextContentStorage *textContentStorage;
@end
