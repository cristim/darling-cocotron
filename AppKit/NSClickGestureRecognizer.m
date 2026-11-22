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

#import <AppKit/NSClickGestureRecognizer.h>

#import <objc/runtime.h>

static char clickButtonMaskKey, clickCountKey, clickTouchesKey;

@implementation NSClickGestureRecognizer

- (NSUInteger) buttonMask {
    NSNumber *value = objc_getAssociatedObject(self, &clickButtonMaskKey);
    return value ? [value unsignedIntegerValue] : 1;
}

- (void) setButtonMask: (NSUInteger) mask {
    objc_setAssociatedObject(self, &clickButtonMaskKey, [NSNumber numberWithUnsignedInteger: mask], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

- (NSInteger) numberOfClicksRequired {
    NSNumber *value = objc_getAssociatedObject(self, &clickCountKey);
    return value ? [value integerValue] : 1;
}

- (void) setNumberOfClicksRequired: (NSInteger) count {
    objc_setAssociatedObject(self, &clickCountKey, [NSNumber numberWithInteger: count], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

- (NSInteger) numberOfTouchesRequired {
    NSNumber *value = objc_getAssociatedObject(self, &clickTouchesKey);
    return value ? [value integerValue] : 1;
}

- (void) setNumberOfTouchesRequired: (NSInteger) count {
    objc_setAssociatedObject(self, &clickTouchesKey, [NSNumber numberWithInteger: count], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

- (NSMethodSignature *)methodSignatureForSelector:(SEL)aSelector
{
    return [NSMethodSignature signatureWithObjCTypes: "v@:"];
}

- (void)forwardInvocation:(NSInvocation *)anInvocation
{
    NSLog(@"Stub called: %@ in %@", NSStringFromSelector([anInvocation selector]), [self class]);
}

@end
