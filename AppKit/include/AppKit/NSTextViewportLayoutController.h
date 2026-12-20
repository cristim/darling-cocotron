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

// NSTextViewportLayoutController, written from the public AppKit documentation: the viewport of a text layout manager. Layout
// fragments are not produced by this TextKit 2 subset, so -layoutViewport reports the viewport to the delegate but configures no
// rendering surfaces.

#import <AppKit/NSTextRange.h>
#import <Foundation/Foundation.h>

@class NSTextLayoutManager, NSTextLayoutFragment, NSTextViewportLayoutController;

@protocol NSTextViewportLayoutControllerDelegate <NSObject>
- (NSRect) viewportBoundsForTextViewportLayoutController: (NSTextViewportLayoutController *) controller;
- (void) textViewportLayoutController: (NSTextViewportLayoutController *) controller
        configureRenderingSurfaceForTextLayoutFragment: (NSTextLayoutFragment *) textLayoutFragment;
@optional
- (void) textViewportLayoutControllerWillLayout: (NSTextViewportLayoutController *) controller;
- (void) textViewportLayoutControllerDidLayout: (NSTextViewportLayoutController *) controller;
@end

@interface NSTextViewportLayoutController : NSObject {
    id _textLayoutManager; // weak
    id _delegate;          // weak
    id _renderingSurfaceUpdater;
    NSRect _viewportBounds;
    NSTextRange *_viewportRange;
}
- (instancetype) initWithTextLayoutManager: (NSTextLayoutManager *) textLayoutManager;
@property(readonly, assign) NSTextLayoutManager *textLayoutManager;
@property(assign) id<NSTextViewportLayoutControllerDelegate> delegate;
// Stored only: an object (retained) or a block (copied) the application sets (not documented); no fragments are produced for it to update.
@property(retain) id renderingSurfaceUpdater;
@property(readonly) NSRect viewportBounds;
@property(readonly, retain) NSTextRange *viewportRange;
- (void) layoutViewport;
- (CGFloat) relocateViewportToTextLocation: (id<NSTextLocation>) textLocation;
- (void) adjustViewportByVerticalOffset: (CGFloat) verticalOffset;
@end
