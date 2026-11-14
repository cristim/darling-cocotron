/*
 This file is part of Darling.

 Copyright (C) 2026 Darling Developers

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

#import <QuartzCore/CALayer.h>

// Private SPI with no public documentation. Clients look it up by name
// (NSClassFromString) and use it as a UIView layerClass, then attach CAFilter
// objects through -filters. Nothing behind the layer is sampled, and CARenderer
// does not apply filters yet.
//
// The properties below are the names open-source callers set through key-value coding or a selector: WebKit
// (QuartzCoreSPI.h) and Chromium (ui/base/cocoa/ca_backdrop_filter_api.mm) declare `BOOL windowServerAware`; DockDoor,
// Atoll and DynamicNotch set `windowServerAware`, `scale` (1.0) and `enabled`; DynamicNotch also `ignoresScreenClip` and
// `disablesOccludedBackdropBlurs`; the airi backdrop sets `allowsSubstituteColor`, `allowsGroupBlending`,
// `allowsInPlaceFiltering`, `disablesOccludedBackdropBlurs`, `ignoresOffscreenGroups`, `scale` (0.25) and `bleedAmount`.
// `groupName` (a string) and `marginWidth` (a number) have no open-source caller: their names are the task's and their
// types are guessed from the names.
// GUESS (not in the public documentation, not observed): the types, the defaults (enabled YES, scale 1, the rest NO, 0 or
// nil) and that each only stores its value: nothing samples, blends or blurs, so none changes what is drawn.
@interface CABackdropLayer : CALayer {
    BOOL _windowServerAware;
    BOOL _enabled;
    BOOL _allowsSubstituteColor;
    BOOL _allowsGroupBlending;
    BOOL _allowsInPlaceFiltering;
    BOOL _disablesOccludedBackdropBlurs;
    BOOL _ignoresOffscreenGroups;
    BOOL _ignoresScreenClip;
    CGFloat _scale;
    CGFloat _bleedAmount;
    CGFloat _marginWidth;
    NSString *_groupName;
}
@property(assign, nonatomic) BOOL windowServerAware;
@property(assign, nonatomic, getter=isEnabled) BOOL enabled;
@property(assign, nonatomic) BOOL allowsSubstituteColor;
@property(assign, nonatomic) BOOL allowsGroupBlending;
@property(assign, nonatomic) BOOL allowsInPlaceFiltering;
@property(assign, nonatomic) BOOL disablesOccludedBackdropBlurs;
@property(assign, nonatomic) BOOL ignoresOffscreenGroups;
@property(assign, nonatomic) BOOL ignoresScreenClip;
@property(assign, nonatomic) CGFloat scale;
@property(assign, nonatomic) CGFloat bleedAmount;
@property(assign, nonatomic) CGFloat marginWidth;
@property(copy, nonatomic) NSString *groupName;
@end
