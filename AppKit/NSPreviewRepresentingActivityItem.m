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

// From Apple's documentation: the two initialisers and the four properties (item, title, imageProvider, iconProvider)
// of the protocol; the item "must conform to NSPasteboardWriting, or be an NSItemProvider or NSDocument";
// the image and icon of the first initialiser are the "preview" and "thumbnail" the second one takes as providers.
//
// GUESS (not in the public documentation, not observed on a Mac), all of it:
//  - the image and icon of the first initialiser become providers through -[NSItemProvider initWithObject:] (the
//    documentation gives no mechanism); a nil image or icon gives a nil provider;
//  - this tree's Foundation declares NSItemProvider as an empty class without -initWithObject:, so there the
//    providers cannot be made: reading -imageProvider or -iconProvider of an item built from a non-nil image or icon
//    raises NSInternalInconsistencyException. Returning nil would silently drop a preview the app supplied. Building
//    the item itself never raises, so a sharing flow that never reads the providers (the picker here shows no
//    preview) is unaffected. The root fix is a documented -[NSItemProvider initWithObject:] in Foundation;
//  - the lazy provider is made under @synchronized(self) so two first reads cannot both make one;
//  - a nil item raises NSInvalidArgumentException (the documented type is the non-optional Any; the exception name
//    is not documented);
//  - the item's class is not checked against the documented list (NSPasteboardWriting, NSItemProvider, NSDocument).

#import <AppKit/NSPreviewRepresentingActivityItem.h>

@implementation NSPreviewRepresentingActivityItem {
    id _item;
    NSString *_title;
    NSItemProvider *_imageProvider;
    NSItemProvider *_iconProvider;
    NSImage *_image;
    NSImage *_icon;
}

- (instancetype) initWithItem: (id) item
                        title: (NSString *) title
                imageProvider: (NSItemProvider *) imageProvider
                 iconProvider: (NSItemProvider *) iconProvider {
    if (item == nil) {
        [self release];
        [NSException raise: NSInvalidArgumentException
                    format: @"-[NSPreviewRepresentingActivityItem initWithItem:...]: the item must not be nil "
                             "(GUESS: the exception name is not in the public documentation)"];
    }
    if ((self = [super init])) {
        _item = [item retain];
        _title = [title copy];
        _imageProvider = [imageProvider retain];
        _iconProvider = [iconProvider retain];
    }
    return self;
}

- (instancetype) initWithItem: (id) item title: (NSString *) title image: (NSImage *) image icon: (NSImage *) icon {
    if ((self = [self initWithItem: item title: title imageProvider: nil iconProvider: nil])) {
        _image = [image retain];
        _icon = [icon retain];
    }
    return self;
}

- (void) dealloc {
    [_item release];
    [_title release];
    [_imageProvider release];
    [_iconProvider release];
    [_image release];
    [_icon release];
    [super dealloc];
}

- (id) item {
    return _item;
}

- (NSString *) title {
    return _title;
}

- (NSItemProvider *) imageProvider {
    @synchronized(self) {
        if (_imageProvider == nil && _image != nil) {
            _imageProvider = [[self _providerForObject: _image name: @"imageProvider"] retain];
        }
        return _imageProvider;
    }
}

- (NSItemProvider *) iconProvider {
    @synchronized(self) {
        if (_iconProvider == nil && _icon != nil) {
            _iconProvider = [[self _providerForObject: _icon name: @"iconProvider"] retain];
        }
        return _iconProvider;
    }
}

- (NSItemProvider *) _providerForObject: (id) object name: (NSString *) name {
    SEL initWithObject = NSSelectorFromString(@"initWithObject:");
    if (![NSItemProvider instancesRespondToSelector: initWithObject]) {
        [NSException raise: NSInternalInconsistencyException
                    format: @"-[NSPreviewRepresentingActivityItem %@] is not implemented: this Foundation's NSItemProvider "
                             "has no -initWithObject:, so the image given to initWithItem:title:image:icon: cannot become a "
                             "provider (GUESS: raising is not in the public documentation)", name];
    }
    return [[[NSItemProvider alloc] performSelector: initWithObject withObject: object] autorelease];
}

@end
