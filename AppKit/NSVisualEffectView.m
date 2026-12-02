/*
 This file is part of Darling.

 Copyright (C) 2019 Lubos Dolezel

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

#import <AppKit/NSVisualEffectView.h>
#import <AppKit/NSColor.h>
#import <AppKit/NSGraphics.h>

@implementation NSVisualEffectView

@synthesize material = _material;
@synthesize blendingMode = _blendingMode;
@synthesize state = _state;
@synthesize maskImage = _maskImage;
@synthesize emphasized = _emphasized;

- (void) dealloc {
    [_maskImage release];
    [super dealloc];
}

- (instancetype) initWithFrame: (NSRect) frame {
    self = [super initWithFrame: frame];
    if (self) {
        _material = NSVisualEffectMaterialWindowBackground;
        _blendingMode = NSVisualEffectBlendingModeBehindWindow;
        _state = NSVisualEffectStateFollowsWindowActiveState;
    }
    return self;
}

- (BOOL) isOpaque {
    return YES;
}

- (void) drawRect: (NSRect) rect {
    [[NSColor windowBackgroundColor] setFill];
    NSRectFill(rect);
}

- (NSMethodSignature *)methodSignatureForSelector:(SEL)aSelector
{
    return [super methodSignatureForSelector: aSelector];
}

@end

// THROWAWAY PROBE (branch v6/diag-quicklook-anchor, never merged): observe the unresolved selector.
#import <objc/runtime.h>
#import <AppKit/NSWindow.h>

static void qlaChain(NSString *tag, Class c) {
    for (; c; c = class_getSuperclass(c)) {
        const char *img = class_getImageName(c);
        NSLog(@"PROBE-QLA %@ chain %s image=%s", tag, class_getName(c), img ? img : "(none)");
    }
}

static void qlaSetAnchor(id self, SEL _cmd, long a) {
    NSLog(@"PROBE-QLA call setShouldInsetForAnchor: arg long=%ld bool=%d self=%s", a, (int)(unsigned char)a, class_getName(object_getClass(self)));
    qlaChain(@"recv", object_getClass(self));
    NSLog(@"PROBE-QLA recv isKindOfNSView=%d isKindOfNSVisualEffectView=%d frame=%@ hidden=%d",
          [self isKindOfClass: [NSView class]], [self isKindOfClass: [NSVisualEffectView class]],
          NSStringFromRect([(NSView *)self frame]), (int)[(NSView *)self isHidden]);
    int depth = 0;
    for (NSView *v = [(NSView *)self superview]; v && depth < 6; v = [v superview], depth++) {
        NSLog(@"PROBE-QLA super[%d] %s", depth, class_getName(object_getClass(v)));
    }
    NSLog(@"PROBE-QLA window=%s", class_getName(object_getClass([(NSView *)self window])));
}

@implementation NSObject (QLAProbe)

+ (BOOL) resolveInstanceMethod: (SEL) sel {
    const char *cn = class_getName(self);
    const char *sn = sel_getName(sel);
    if (strcmp(sn, "setShouldInsetForAnchor:") == 0) {
        NSLog(@"PROBE-QLA resolve %s on %s", sn, cn);
        qlaChain(@"resolve", self);
        NSLog(@"PROBE-QLA instancesRespondTo set=%d get=%d", (int)[self instancesRespondToSelector: sel],
              (int)[self instancesRespondToSelector: sel_registerName("shouldInsetForAnchor")]);
        unsigned n = 0;
        Method *ms = class_copyMethodList(self, &n);
        for (unsigned i = 0; i < n; i++) {
            const char *m = sel_getName(method_getName(ms[i]));
            if (strcasestr(m, "inset") || strcasestr(m, "anchor")) NSLog(@"PROBE-QLA own method %s", m);
        }
        free(ms);
        class_addMethod(self, sel, (IMP)qlaSetAnchor, "v@:q");
        return YES;
    }
    if (cn[0] == 'Q' && cn[1] == 'L') NSLog(@"PROBE-QLA unresolved %s on %s", sn, cn);
    return NO;
}

@end
