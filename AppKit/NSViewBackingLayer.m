#import <AppKit/NSViewBackingLayer.h>

@implementation NSViewBackingLayer

- (NSMethodSignature *)methodSignatureForSelector:(SEL)aSelector
{
    return [NSMethodSignature signatureWithObjCTypes: "q16@0:8"];
}

- (void)forwardInvocation:(NSInvocation *)anInvocation
{
    NSLog(@"Stub called: %@ in %@", NSStringFromSelector([anInvocation selector]), [self class]);
    // LOCAL EXPERIMENT, never for upstream. QUIRK: the stub answers the NSInteger 0 (nil, NO, 0) instead of leaving
    // the return register as it was, which a caller that reads an object from it used as a pointer (the value was the
    // double 1.0 in the SwiftUI crash of runs sc11 to sc16). Evidence: inference (weakest tier).
    NSInteger zero = 0;
    [anInvocation setReturnValue: &zero];
}

@end
