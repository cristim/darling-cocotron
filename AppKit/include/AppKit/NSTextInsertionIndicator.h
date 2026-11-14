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

// macOS 14 text insertion indicator, with the members Apple's documentation lists. The raw values of the two enums
// are not in the public documentation (GUESS, see the .m).

#import <AppKit/NSView.h>

@class NSColor;

typedef NS_ENUM(NSInteger, NSTextInsertionIndicatorDisplayMode) {
    NSTextInsertionIndicatorDisplayModeAutomatic = 0,
    NSTextInsertionIndicatorDisplayModeHidden = 1,
    NSTextInsertionIndicatorDisplayModeVisible = 2,
} NS_SWIFT_NAME(NSTextInsertionIndicator.DisplayMode);

typedef NS_OPTIONS(NSUInteger, NSTextInsertionIndicatorAutomaticModeOptions) {
    NSTextInsertionIndicatorAutomaticModeOptionsShowEffectsView = 1 << 0,
    NSTextInsertionIndicatorAutomaticModeOptionsShowWhileTracking = 1 << 1,
} NS_SWIFT_NAME(NSTextInsertionIndicator.AutomaticModeOptions);

@interface NSTextInsertionIndicator : NSView

@property NSTextInsertionIndicatorDisplayMode displayMode;
@property NSTextInsertionIndicatorAutomaticModeOptions automaticModeOptions;
@property(copy) NSColor *color;
@property(copy, nullable) void (^effectsViewInserter)(NSView *effectsView);

@end
