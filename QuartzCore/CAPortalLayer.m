/*
 This file is part of Darling.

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

#import <Foundation/Foundation.h>
#import <QuartzCore/CALayer.h>
#include <objc/runtime.h>

// Private layer class (Podcasts) that shows the content of another layer. It exists on the real Mac (probe 12,
// darling_probe12.txt line 21). Facts from open-source callers, which set and read these names through key-value
// coding on a layer made from the class name: WebKit declares `weak CALayer *sourceLayer`, `BOOL matchesPosition` and
// `BOOL matchesTransform` (Source/WebCore/PAL/pal/spi/cocoa/QuartzCoreSPI.h); FluidInterfaceKit (PortalView.swift) and
// Datadog's session replay read and write `hidesSourceLayer` and `matchesOpacity` as booleans, and `sourceLayer` as a
// layer or nil; Telegram for macOS (LensPortal.swift) sets `sourceLayer`, `hidesSourceLayer`, `matchesPosition` and
// `matchesTransform` on a freshly made CAPortalLayer.
//
// GUESS (not in the public documentation, not observed): everything below the names and types above.
// - CAPortalLayer is a CALayer subclass with no other behaviour: nothing mirrors the source layer, so a portal draws
//   nothing and hidesSourceLayer hides nothing (hiding a source that no portal draws would remove content from the
//   screen).
// - The five booleans start NO. `allowsBackdropGroups` is a name that open-source callers set on a UIKit portal view, not
//   on a layer; its presence on the layer is a guess.
// - A copy made by -initWithLayer: carries the source layer and the booleans; an archive carries the booleans but not the
//   source layer (it is a weak reference to a layer elsewhere in the tree, and archiving it would archive that tree).
//   The archive keys are made up.
@interface CAPortalLayer : CALayer {
    id _sourceLayer; // zeroing weak reference, kept through the runtime because this file is not compiled with ARC
    BOOL _matchesPosition;
    BOOL _matchesTransform;
    BOOL _matchesOpacity;
    BOOL _hidesSourceLayer;
    BOOL _allowsBackdropGroups;
}
@property(assign, nonatomic) CALayer *sourceLayer;
@property(assign, nonatomic) BOOL matchesPosition;
@property(assign, nonatomic) BOOL matchesTransform;
@property(assign, nonatomic) BOOL matchesOpacity;
@property(assign, nonatomic) BOOL hidesSourceLayer;
@property(assign, nonatomic) BOOL allowsBackdropGroups;
@end

@implementation CAPortalLayer

- (void) dealloc {
    objc_storeWeak(&_sourceLayer, nil);
    [super dealloc];
}

- (CALayer *) sourceLayer {
    return objc_loadWeak(&_sourceLayer);
}

- (void) setSourceLayer: (CALayer *) layer {
    if (layer != nil && ![layer isKindOfClass: [CALayer class]])
        [NSException raise: NSInvalidArgumentException
                    format: @"-[CAPortalLayer setSourceLayer:] needs a CALayer, not %@", layer];
    objc_storeWeak(&_sourceLayer, layer);
}

@synthesize matchesPosition = _matchesPosition;
@synthesize matchesTransform = _matchesTransform;
@synthesize matchesOpacity = _matchesOpacity;
@synthesize hidesSourceLayer = _hidesSourceLayer;
@synthesize allowsBackdropGroups = _allowsBackdropGroups;

- initWithLayer: (id) layer {
    self = [super initWithLayer: layer];
    if (self != nil && [layer isKindOfClass: [CAPortalLayer class]]) {
        CAPortalLayer *other = layer;
        objc_storeWeak(&_sourceLayer, objc_loadWeak(&other->_sourceLayer));
        _matchesPosition = other->_matchesPosition;
        _matchesTransform = other->_matchesTransform;
        _matchesOpacity = other->_matchesOpacity;
        _hidesSourceLayer = other->_hidesSourceLayer;
        _allowsBackdropGroups = other->_allowsBackdropGroups;
    }
    return self;
}

- (void) encodeWithCoder: (NSCoder *) coder {
    [super encodeWithCoder: coder];
    [coder encodeBool: _matchesPosition forKey: @"matchesPosition"];
    [coder encodeBool: _matchesTransform forKey: @"matchesTransform"];
    [coder encodeBool: _matchesOpacity forKey: @"matchesOpacity"];
    [coder encodeBool: _hidesSourceLayer forKey: @"hidesSourceLayer"];
    [coder encodeBool: _allowsBackdropGroups forKey: @"allowsBackdropGroups"];
}

- initWithCoder: (NSCoder *) coder {
    self = [super initWithCoder: coder];
    if (self != nil) {
        _matchesPosition = [coder decodeBoolForKey: @"matchesPosition"];
        _matchesTransform = [coder decodeBoolForKey: @"matchesTransform"];
        _matchesOpacity = [coder decodeBoolForKey: @"matchesOpacity"];
        _hidesSourceLayer = [coder decodeBoolForKey: @"hidesSourceLayer"];
        _allowsBackdropGroups = [coder decodeBoolForKey: @"allowsBackdropGroups"];
    }
    return self;
}

@end
