/*
Guest test: NSTreeController notifies its observers when the selection is set again to the paths it already holds.
An application (Notes' folder list) registers KVO observers on its tree controller and then selects its default row. The controller
had already made that row the selection (the first node is selected when the content arrives), so the set changed nothing, no
notification went out, and everything driven by it stayed empty: the note list never filled until the user picked another folder.
The return value still reports whether the selection changed. Behaviour observed in the app (rung 4); that Cocoa's controller
notifies on an unchanged explicit set is a GUESS (rung 6), made because the app only works that way.

Deletion probe: restore the early `return NO` for an unchanged selection and the three "notified" checks report FAIL (0).
NSTreeController deallocation with content crashes at process teardown (existing bug): the test ends with _exit.
*/
#import <AppKit/AppKit.h>
#include <stdio.h>
#include <unistd.h>

@interface KeyCounter : NSObject {
@public
    NSMutableDictionary *counts;
}
@end
@implementation KeyCounter
- (id)init { if ((self = [super init])) counts = [[NSMutableDictionary alloc] init]; return self; }
- (void)dealloc { [counts release]; [super dealloc]; }
- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary *)change context:(void *)context {
    NSNumber *n = [counts objectForKey:keyPath];
    [counts setObject:[NSNumber numberWithInt:[n intValue] + 1] forKey:keyPath];
}
- (int)count:(NSString *)key { return [[counts objectForKey:key] intValue]; }
- (void)reset { [counts removeAllObjects]; }
@end

@interface Resetter : NSObject {
@public
    NSTreeController *tree;
    int calls;
}
@end
@implementation Resetter
- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary *)change context:(void *)context {
    if (++calls < 50)
        [tree setSelectionIndexPaths:[tree selectionIndexPaths]];
}
@end

static int failures;
static void expect(BOOL pass, const char *name) {
    fprintf(stderr, "%s %s\n", pass ? "PASS" : "FAIL", name);
    if (!pass) failures++;
}

int main(void) {
    [NSAutoreleasePool new];
    KeyCounter *counter = [[[KeyCounter alloc] init] autorelease];

    NSMutableDictionary *leaf = [NSMutableDictionary dictionaryWithObjectsAndKeys:@"leaf", @"n", [NSMutableArray array], @"children", nil];
    NSMutableDictionary *root = [NSMutableDictionary dictionaryWithObjectsAndKeys:@"root", @"n", [NSMutableArray arrayWithObject:leaf], @"children", nil];
    NSTreeController *tree = [[[NSTreeController alloc] initWithContent:nil] autorelease];
    [tree setChildrenKeyPath:@"children"];
    [tree setContent:[NSMutableArray arrayWithObject:root]];
    NSIndexPath *path = [[NSIndexPath indexPathWithIndex:0] indexPathByAddingIndex:0];
    expect([tree setSelectionIndexPaths:[NSArray arrayWithObject:path]], "the first set changes the selection");

    for (NSString *key in @[@"selectionIndexPaths", @"selectionIndexPath", @"selectedObjects"])
        [tree addObserver:counter forKeyPath:key options:0 context:NULL];
    [counter reset];
    BOOL changed = [tree setSelectionIndexPaths:[NSArray arrayWithObject:path]];
    expect(!changed, "setting the held selection again reports no change");
    expect([counter count:@"selectionIndexPaths"] >= 1, "selectionIndexPaths notified by a set of the held selection");
    expect([counter count:@"selectionIndexPath"] >= 1, "selectionIndexPath notified by a set of the held selection");
    expect([counter count:@"selectedObjects"] >= 1, "selectedObjects notified by a set of the held selection");
    expect([[tree selectionIndexPaths] count] == 1 && [[[tree selectionIndexPaths] objectAtIndex:0] isEqual:path], "the selection is unchanged");

    [counter reset];
    expect([tree setSelectionIndexPath:[NSIndexPath indexPathWithIndex:0]], "a different path changes the selection");
    expect([counter count:@"selectionIndexPaths"] >= 1, "selectionIndexPaths notified by a real change");

    for (NSString *key in @[@"selectionIndexPaths", @"selectionIndexPath", @"selectedObjects"])
        [tree removeObserver:counter forKeyPath:key];

    // An observer that sets the held selection again from its own notification must not start a loop.
    Resetter *resetter = [[[Resetter alloc] init] autorelease];
    resetter->tree = tree;
    [tree addObserver:resetter forKeyPath:@"selectionIndexPaths" options:0 context:NULL];
    [tree setSelectionIndexPath:path];
    [tree setSelectionIndexPath:path];
    expect(resetter->calls >= 1 && resetter->calls <= 4, "an observer that re-sets the held selection is not notified without end");
    [tree removeObserver:resetter forKeyPath:@"selectionIndexPaths"];

    fprintf(stderr, "RESULT failures=%d\n", failures);
    _exit(failures ? 1 : 0); // not [pool drain]: see the header
}
