#import <CoreFoundation/CoreFoundation.h>
#import <Foundation/NSObject.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>

// A style is an Objective-C object, so CFRetain and CFRelease work on it (WebKit adopts a CGStyleRef and releases it
// with CFRelease). The arguments of CGStyleCreateShadow are not read: no permitted source says what they are
// (GUESS, not in the public documentation).
@interface CGStyleObject : NSObject
@end

@implementation CGStyleObject
@end

void *CGStyleCreateShadow(void *parameters, void *unused) {
    return [[CGStyleObject alloc] init];
}

// Observed on a real Mac (probe 11): CGStyleRetain returns its argument.
void *CGStyleRetain(void *style) {
    return style != NULL ? (void *)CFRetain(style) : NULL;
}

void CGStyleRelease(void *style) {
    if (style != NULL)
        CFRelease(style);
}

// Observed on a real Mac (probe 11): two shadow styles with equal parameters are equal (although different objects),
// different parameters are not, a style and NULL are not, NULL and NULL are. What the parameters of
// CGStyleCreateShadow are is not known here (GUESS: not in the public documentation), so two different objects
// cannot be compared and the call aborts naming the function rather than answer 0 for styles that may be equal.
bool CGStyleEqualToStyle(void *a, void *b) {
    if (a == b)
        return true;
    if (a == NULL || b == NULL)
        return false;
    fprintf(stderr, "CoreGraphics: CGStyleEqualToStyle is not implemented for two different style objects "
                    "(GUESS: not in the public documentation)\n");
    abort();
}
