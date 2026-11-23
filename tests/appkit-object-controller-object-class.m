/*
Guest test for NSObjectController objectClass and setObjectClass: (public API, missing before). Local tooling style test, run in a guest.

Deletion probe: remove either method and the run stops with an unrecognized selector (or a FAIL for the default class check).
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
    NSObjectController *controller = [[[NSObjectController alloc] initWithContent:nil] autorelease];
    expect([controller objectClass] == [NSMutableDictionary class], "the default object class is NSMutableDictionary");
    [controller setObjectClass:[NSMutableArray class]];
    expect([controller objectClass] == [NSMutableArray class], "the object class is kept");
    id made = [controller newObject];
    expect([made isKindOfClass:[NSMutableArray class]], "newObject makes an instance of the object class");
    [made release];
    [controller setObjectClass:Nil];
    expect([controller objectClass] == [NSMutableDictionary class], "nil restores the default class (GUESS: not documented)");
    fprintf(stderr, "RESULT failures=%d\n", failures);
    [pool drain];
    return failures ? 1 : 0;
}
