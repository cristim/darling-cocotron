/*
Guest test: +[NSFont fontWithDescriptor:size:] with size 0 uses the size of the descriptor (the system font size when the
descriptor has none). Cocotron made a font of size 0, which draws nothing: an application that builds its text font from a
descriptor and size 0 got invisible text.

Deletion probe: remove the size-0 line in +fontWithDescriptor:size: and checks 1 and 2 report size 0.
*/
#import <AppKit/AppKit.h>
#include <stdio.h>

static int failures;
static void expect(BOOL pass, const char *name) {
    fprintf(stderr, "%s %s\n", pass ? "PASS" : "FAIL", name);
    if (!pass) failures++;
}

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    NSFont *system = [NSFont systemFontOfSize:17];
    NSFontDescriptor *sized = [[system fontDescriptor] fontDescriptorWithSize:17];
    NSFont *fromDescriptor = [NSFont fontWithDescriptor:sized size:0];
    expect([fromDescriptor pointSize] == 17, "size 0 takes the size of the descriptor");

    NSFontDescriptor *unsized = [[[system fontDescriptor] fontDescriptorByAddingAttributes:[NSDictionary dictionary]] fontDescriptorWithSize:0];
    NSFont *fallback = [NSFont fontWithDescriptor:unsized size:0];
    expect([fallback pointSize] == [NSFont systemFontSize], "size 0 and a descriptor without size give the system font size");

    NSFont *explicit = [NSFont fontWithDescriptor:sized size:9];
    expect([explicit pointSize] == 9, "an explicit size still wins");
    fprintf(stderr, "RESULT failures=%d\n", failures);
    [pool drain];
    return failures ? 1 : 0;
}
