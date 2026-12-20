/*
Guest test: an NSTextContainer keeps its layout manager unretained, so the layout manager's -dealloc must detach its containers
(otherwise the container keeps a dangling pointer, seen as garbage receivers in -[NSTextContainer setContainerSize:]).

Deletion probes: remove the loop in -[NSLayoutManager dealloc] and the "forgets a deallocated layout manager" check fails (then the
resize messages freed memory); remove the "== layoutManager" guard and the reassignment check fails; remove the detach in
-removeTextContainerAtIndex: and the removal check fails.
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

    NSTextContainer *container = [[NSTextContainer alloc] initWithContainerSize:NSMakeSize(100, 100)];
    NSLayoutManager *manager = [[NSLayoutManager alloc] init];
    [manager addTextContainer:container];
    expect([container layoutManager] == manager, "adding a container makes the layout manager its owner");
    [manager release];
    expect([container layoutManager] == nil, "the container forgets a layout manager that was deallocated");
    // The geometry path of the original crash: the container tells its layout manager about a size change.
    [container setContainerSize:NSMakeSize(200, 200)];
    expect(NSEqualSizes([container containerSize], NSMakeSize(200, 200)), "resizing a container without a layout manager is safe");

    // A container that moved to another layout manager (addTextContainer: does not remove it from the old one) is left alone when the
    // old manager goes away, and a container removed from its manager no longer points at it.
    NSTextContainer *second = [[NSTextContainer alloc] initWithContainerSize:NSMakeSize(50, 50)];
    NSLayoutManager *first = [[NSLayoutManager alloc] init];
    NSLayoutManager *other = [[NSLayoutManager alloc] init];
    [first addTextContainer:second];
    [other addTextContainer:second];
    [first release];
    expect([second layoutManager] == other, "a container reassigned to another layout manager keeps the new one");
    [other release];
    expect([second layoutManager] == nil, "and loses it when that one goes away");

    NSLayoutManager *removing = [[NSLayoutManager alloc] init];
    NSTextContainer *removed = [[NSTextContainer alloc] initWithContainerSize:NSMakeSize(10, 10)];
    [removing addTextContainer:removed];
    [removing removeTextContainerAtIndex:0];
    expect([removed layoutManager] == nil, "removing a container from its layout manager detaches it");
    [removing release];
    [removed setContainerSize:NSMakeSize(20, 20)];
    expect(NSEqualSizes([removed containerSize], NSMakeSize(20, 20)), "a removed container survives its old manager");
    [removed release];

    [container release];
    [second release];
    fprintf(stderr, "RESULT failures=%d\n", failures);
    [pool drain];
    return failures ? 1 : 0;
}
