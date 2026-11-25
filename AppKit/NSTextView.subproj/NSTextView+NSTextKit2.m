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

// The NSTextView half of the minimal TextKit 2 surface. It lives apart from
// NSTextKit2.m because NSTextView belongs to AppKit while the text classes
// are served by UIFoundation.

#import <AppKit/NSTextContentManager.h>
#import <AppKit/NSTextLayoutManager.h>
#import <AppKit/NSTextView.h>
#import <objc/runtime.h>

@implementation NSTextView (NSTextKit2)

+ (instancetype) textViewUsingTextLayoutManager: (BOOL) usingTextLayoutManager {
    // The text view made here is a TextKit 1 view (no text layout manager).
    return [[[self alloc] initWithFrame: NSZeroRect] autorelease];
}

static const char NSTextViewBareTextLayoutManagerKey;

- (NSTextLayoutManager *) textLayoutManager {
    NSTextLayoutManager *manager = [[self textContainer] textLayoutManager];
    if (manager != nil) {
        objc_setAssociatedObject(self, &NSTextViewBareTextLayoutManagerKey, nil, OBJC_ASSOCIATION_ASSIGN);
        return manager;
    }
    // GUESS: a TextKit 1 view answers with a bare manager, so Notes' TextKit 2 code paths get a non-nil object. It has no
    // container or content manager; layout stays with the view's NSLayoutManager.
    manager = objc_getAssociatedObject(self, &NSTextViewBareTextLayoutManagerKey);
    if (manager == nil) {
        manager = [[[NSTextLayoutManager alloc] init] autorelease];
        objc_setAssociatedObject(self, &NSTextViewBareTextLayoutManagerKey, manager, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return manager;
}

static const char NSTextViewTextLayoutManagerKey;

- (void) _darlingKeepTextLayoutManager {
    NSTextLayoutManager *manager = [[self textContainer] textLayoutManager];
    if (manager != nil)
        objc_setAssociatedObject(self, &NSTextViewBareTextLayoutManagerKey, nil, OBJC_ASSOCIATION_ASSIGN);
    objc_setAssociatedObject(self, &NSTextViewTextLayoutManagerKey, manager,
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

- (NSTextContentStorage *) textContentStorage {
    NSTextContentManager *manager = [[self textLayoutManager] textContentManager];
    return [manager isKindOfClass: [NSTextContentStorage class]]
                   ? (NSTextContentStorage *) manager
                   : nil;
}

@end
