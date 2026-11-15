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

// GUESS (not in the public documentation, not observed on a Mac): automaticallyPlacesContentView defaults to YES
// and, while YES, keeps the content view filling the bounds (the documentation says it "lays out its content to stay
// within the safe area", which this tree has no notion of). While placing automatically it also overwrites the content
// view's autoresizing mask. With NO the content view keeps the frame it has and stops following resizes.

#import <AppKit/NSBackgroundExtensionView.h>

@implementation NSBackgroundExtensionView {
    NSView *_contentView;
    BOOL _automaticallyPlacesContentView;
}

- (instancetype) initWithFrame: (NSRect) frame {
    if ((self = [super initWithFrame: frame])) {
        _automaticallyPlacesContentView = YES;
    }
    return self;
}

- (void) dealloc {
    [_contentView release];
    [super dealloc];
}

- (NSView *) contentView {
    return _contentView;
}

- (void) setContentView: (NSView *) contentView {
    if (contentView == _contentView) {
        return;
    }
    if ([_contentView superview] == self) {
        [_contentView removeFromSuperview];
    }
    [_contentView release];
    _contentView = [contentView retain];
    if (_contentView) {
        [self addSubview: _contentView];
        [self placeContentView];
    }
}

- (BOOL) automaticallyPlacesContentView {
    return _automaticallyPlacesContentView;
}

- (void) setAutomaticallyPlacesContentView: (BOOL) flag {
    _automaticallyPlacesContentView = flag;
    [self placeContentView];
}

- (void) placeContentView {
    if (!_contentView) {
        return;
    }
    if (_automaticallyPlacesContentView) {
        [_contentView setFrame: [self bounds]];
        [_contentView setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
    } else {
        [_contentView setAutoresizingMask: NSViewNotSizable];
    }
}

@end
