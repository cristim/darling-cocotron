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

// The members are the ones Apple's documentation lists for NSPreviewRepresentableActivityItem and
// NSPreviewRepresentingActivityItem (macOS 13). The Objective-C spellings are the documentation's own selectors.

#import <Foundation/Foundation.h>

@class NSImage;

@protocol NSPreviewRepresentableActivityItem <NSObject>

@property(readonly, strong) id item;

@optional
@property(readonly, copy) NSString *title;
@property(readonly, strong) NSItemProvider *imageProvider;
@property(readonly, strong) NSItemProvider *iconProvider;

@end

@interface NSPreviewRepresentingActivityItem : NSObject <NSPreviewRepresentableActivityItem>

// The image and icon are turned into item providers when a provider is asked for. See the .m for what that needs.
- (instancetype) initWithItem: (id) item title: (NSString *) title image: (NSImage *) image icon: (NSImage *) icon;

// The designated initialiser. The item must not be nil.
- (instancetype) initWithItem: (id) item
                        title: (NSString *) title
                imageProvider: (NSItemProvider *) imageProvider
                 iconProvider: (NSItemProvider *) iconProvider;

@end
