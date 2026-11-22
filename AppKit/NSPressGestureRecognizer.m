/*
 This file is part of Darling.

 Copyright (C) 2021 Lubos Dolezel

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

#import <AppKit/NSPressGestureRecognizer.h>

#import <objc/runtime.h>

static char pressButtonMaskKey, pressDurationKey, pressMovementKey, pressTouchesKey;

@implementation NSPressGestureRecognizer

- (NSUInteger) buttonMask {
    NSNumber *value = objc_getAssociatedObject(self, &pressButtonMaskKey);
    return value ? [value unsignedIntegerValue] : 1;
}

- (void) setButtonMask: (NSUInteger) mask {
    objc_setAssociatedObject(self, &pressButtonMaskKey, [NSNumber numberWithUnsignedInteger: mask], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

- (NSTimeInterval) minimumPressDuration {
    NSNumber *value = objc_getAssociatedObject(self, &pressDurationKey);
    return value ? [value doubleValue] : 0.5;  // GUESS: the default is not documented
}

- (void) setMinimumPressDuration: (NSTimeInterval) duration {
    objc_setAssociatedObject(self, &pressDurationKey, [NSNumber numberWithDouble: duration], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

- (CGFloat) allowableMovement {
    NSNumber *value = objc_getAssociatedObject(self, &pressMovementKey);
    return value ? [value doubleValue] : 10;  // GUESS: the default is not documented
}

- (void) setAllowableMovement: (CGFloat) movement {
    objc_setAssociatedObject(self, &pressMovementKey, [NSNumber numberWithDouble: movement], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

- (NSInteger) numberOfTouchesRequired {
    NSNumber *value = objc_getAssociatedObject(self, &pressTouchesKey);
    return value ? [value integerValue] : 1;
}

- (void) setNumberOfTouchesRequired: (NSInteger) count {
    objc_setAssociatedObject(self, &pressTouchesKey, [NSNumber numberWithInteger: count], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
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
