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

#import <AppKit/NSTextCheckingController.h>
#import <objc/runtime.h>

static char textCheckingControllerKey;

@implementation NSTextCheckingController

- (instancetype) initWithClient: (id) client {
    self = [super init];
    if (self != nil)
        _client = client;
    return self;
}

- (id) client {
    return _client;
}

// GUESS: the method names of Apple's controller (invalidate, text change notifications, check actions) were not confirmed, so
// anything not declared above is logged and ignored.
- (NSMethodSignature *) methodSignatureForSelector: (SEL) selector {
    NSMethodSignature *signature = [super methodSignatureForSelector: selector];
    return signature ? signature : [NSMethodSignature signatureWithObjCTypes: "v@:"];
}

- (void) forwardInvocation: (NSInvocation *) invocation {
    NSLog(@"Stub called: %@ in %@", NSStringFromSelector([invocation selector]), [self class]);
}

@end

@implementation NSTextView (NSTextCheckingController)

- (NSTextCheckingController *) textCheckingController {
    NSTextCheckingController *controller = objc_getAssociatedObject(self, &textCheckingControllerKey);
    if (controller == nil) {
        controller = [[[NSTextCheckingController alloc] initWithClient: self] autorelease];
        objc_setAssociatedObject(self, &textCheckingControllerKey, controller, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return controller;
}

@end
