#import <AppKit/NSTextFinder.h>

@implementation NSTextFinder

- (id<NSTextFinderBarContainer>) findBarContainer {
    return NS_EXTRA(NSTextFinder, self)->_findBarContainer;
}

- (void) setFindBarContainer: (id<NSTextFinderBarContainer>) container {
    NS_EXTRA(NSTextFinder, self)->_findBarContainer = container;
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
