#import <AppKit/NSViewBackingLayer.h>
#include <dlfcn.h>
#include <execinfo.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

// STAGE-ONLY DIAGNOSTIC (lane edtabs, never upstream): the sublayers of the strip host (set by NSView's trace) are logged
// with the image names of the calling frames each time they are set.
CALayer *EdtabsTraceHostLayer;

@implementation NSViewBackingLayer

// On macOS, -[CALayer context] returns a CAContext, not Darling's internal
// CALayerContext; return nil so callers receive a valid id instead of hitting
// the void forwarding stub.
- (id) context
{
    return nil;
}

- (void) setSublayers: (NSArray *) sublayers
{
    if (self == EdtabsTraceHostLayer && getenv("EDTABS_SYNCLOG") != NULL) {
        void *frames[10];
        int n = backtrace(frames, 10);
        fprintf(stderr, "EDTABS-SYNC setSublayers new:");
        for (CALayer *l in sublayers)
            fprintf(stderr, " l%p", (void *) l);
        fprintf(stderr, " | frames:");
        for (int i = 1; i < n; i++) {
            Dl_info info;
            const char *name = dladdr(frames[i], &info) && info.dli_fname != NULL ? info.dli_fname : "?";
            const char *base = strrchr(name, '/');
            fprintf(stderr, " %s", base != NULL ? base + 1 : name);
        }
        fprintf(stderr, "\n");
    }
    [super setSublayers: sublayers];
}

- (NSMethodSignature *)methodSignatureForSelector:(SEL)aSelector
{
    NSMethodSignature *signature = [super methodSignatureForSelector: aSelector];
    return signature != nil ? signature : [NSMethodSignature signatureWithObjCTypes: "v@:"];
}

- (void)forwardInvocation:(NSInvocation *)anInvocation
{
    NSLog(@"Stub called: %@ in %@", NSStringFromSelector([anInvocation selector]), [self class]);
}

@end
