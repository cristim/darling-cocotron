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

// From Apple's documentation: the default file name is "Untitled".
// GUESS (not in the public documentation, not observed on a Mac): a new panel shows the paper size menu (the default of
// the GNUstep implementation, LGPL), and a nil default file name becomes empty. There is no PDF panel on Darling, and
// answering "cancelled" would drop an export the app asked for without a trace, so presenting the panel raises
// NSInternalInconsistencyException and never calls the completion handler.

#import <AppKit/NSPDFPanel.h>
#import <AppKit/NSViewController.h>

@implementation NSPDFPanel {
    NSViewController *_accessoryController;
    NSPDFPanelOptions _options;
    NSString *_defaultFileName;
}

+ (NSPDFPanel *) panel {
    return [[[self alloc] init] autorelease];
}

- (instancetype) init {
    if ((self = [super init])) {
        _options = NSPDFPanelShowsPaperSize;
        _defaultFileName = @"Untitled";
    }
    return self;
}

- (void) dealloc {
    [_accessoryController release];
    [_defaultFileName release];
    [super dealloc];
}

- (NSViewController *) accessoryController {
    return _accessoryController;
}

- (void) setAccessoryController: (NSViewController *) controller {
    controller = [controller retain];
    [_accessoryController release];
    _accessoryController = controller;
}

- (NSPDFPanelOptions) options {
    return _options;
}

- (void) setOptions: (NSPDFPanelOptions) options {
    _options = options;
}

- (NSString *) defaultFileName {
    return _defaultFileName;
}

- (void) setDefaultFileName: (NSString *) name {
    name = [(name ? name : @"") copy];
    [_defaultFileName release];
    _defaultFileName = name;
}

- (void) beginSheetWithPDFInfo: (NSPDFInfo *) pdfInfo
                modalForWindow: (NSWindow *) docWindow
             completionHandler: (void (^)(NSInteger result)) completionHandler {
    [NSException raise: NSInternalInconsistencyException
                format: @"-[NSPDFPanel beginSheetWithPDFInfo:modalForWindow:completionHandler:] is not implemented: "
                         "there is no PDF panel on Darling (GUESS: raising is not in the public documentation)"];
}

@end
