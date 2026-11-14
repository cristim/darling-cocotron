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

// GUESS (not in the public documentation, not observed on a Mac), all of it:
//  - the raw values of NSMediaLibrary (audio 1, image 2, movie 4);
//  - defaults: not visible, a zero frame, and the audio library (the documentation says one library is in use at a time and
//    gives no default; the dossier proposed all three, which the documentation rules out; audio is the lowest value).
// From Apple's documentation: only one nonzero library value is supported at a time; combined values use the lowest, which
// the setter applies.
// There is no Media Library Browser panel on Darling (the MediaLibrary framework does not exist), and a controller that
// answered "visible" without showing anything would drop the effect without a trace, so asking it to become visible,
// by setVisible:YES or togglePanel:, raises NSInternalInconsistencyException. The state that Mail and Notes read at
// launch (the class itself, frame, isVisible, mediaLibraries) works.

#import <AppKit/NSMediaLibraryBrowserController.h>

@implementation NSMediaLibraryBrowserController {
    NSRect _frame;
    NSMediaLibrary _mediaLibraries;
}

+ (NSMediaLibraryBrowserController *) sharedMediaLibraryBrowserController {
    static NSMediaLibraryBrowserController *shared;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        shared = [[NSMediaLibraryBrowserController alloc] init];
    });
    return shared;
}

- (instancetype) init {
    if ((self = [super init])) {
        _mediaLibraries = NSMediaLibraryAudio;
    }
    return self;
}

- (NSRect) frame {
    return _frame;
}

- (void) setFrame: (NSRect) frame {
    _frame = frame;
}

- (BOOL) isVisible {
    return NO;
}

- (void) setVisible: (BOOL) visible {
    if (visible) {
        [self raiseNoPanel: @"-[NSMediaLibraryBrowserController setVisible:]"];
    }
}

- (NSMediaLibrary) mediaLibraries {
    return _mediaLibraries;
}

- (void) setMediaLibraries: (NSMediaLibrary) libraries {
    _mediaLibraries = libraries & (0 - libraries);
}

- (IBAction) togglePanel: (id) sender {
    [self raiseNoPanel: @"-[NSMediaLibraryBrowserController togglePanel:]"];
}

- (void) raiseNoPanel: (NSString *) method {
    [NSException raise: NSInternalInconsistencyException
                format: @"%@ is not implemented: there is no Media Library Browser on Darling "
                         "(GUESS: raising is not in the public documentation)", method];
}

@end
