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

// A Save or Export as PDF panel, with the members Apple's documentation lists. The option values are GNUstep's
// (LGPL); they are not in the public documentation. There is no PDF panel on Darling: presenting one raises (see the
// .m).

#import <AppKit/NSPDFInfo.h>

@class NSViewController, NSWindow;

typedef NS_OPTIONS(NSUInteger, NSPDFPanelOptions) {
    NSPDFPanelShowsPaperSize = 1 << 2,
    NSPDFPanelShowsOrientation = 1 << 3,
    NSPDFPanelRequestsParentDirectory = 1 << 24,
} NS_SWIFT_NAME(NSPDFPanel.Options);

@interface NSPDFPanel : NSObject

+ (NSPDFPanel *) panel;

@property(strong, nullable) NSViewController *accessoryController;
@property NSPDFPanelOptions options;
@property(copy, nullable) NSString *defaultFileName;

- (void) beginSheetWithPDFInfo: (NSPDFInfo *) pdfInfo
                modalForWindow: (NSWindow *) docWindow
             completionHandler: (void (^)(NSInteger result)) completionHandler;

@end
