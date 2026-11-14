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

// macOS 13 combo button: a button with a pull-down menu and a default action. The members are the ones Apple's
// documentation lists. The raw values of NSComboButtonStyle and how clicks are routed are not in the public
// documentation (GUESS, see the .m). The menu is NSView's menu property, as the documentation lists it.

#import <AppKit/NSControl.h>

@class NSImage, NSMenu;

typedef NS_ENUM(NSInteger, NSComboButtonStyle) {
    NSComboButtonStyleSplit = 0,
    NSComboButtonStyleUnified = 1,
} NS_SWIFT_NAME(NSComboButton.Style);

@interface NSComboButton : NSControl

+ (instancetype) comboButtonWithTitle: (NSString *) title menu: (NSMenu *) menu target: (id) target action: (SEL) action;
+ (instancetype) comboButtonWithImage: (NSImage *) image menu: (NSMenu *) menu target: (id) target action: (SEL) action;
+ (instancetype) comboButtonWithTitle: (NSString *) title
                                image: (NSImage *) image
                                 menu: (NSMenu *) menu
                               target: (id) target
                               action: (SEL) action;

@property(copy) NSString *title;
@property(strong, nullable) NSImage *image;
@property NSImageScaling imageScaling;
@property NSComboButtonStyle style;

@end
