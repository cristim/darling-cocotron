/*
Guest test: the keys that depend on the selection are notified to KVO observers of an application's SUBCLASS of NSArrayController
(selectedObjects, selectionIndex, canRemove, canSelectNext, canSelectPrevious) and NSTreeController (selectedObjects, selectedNodes,
selectionIndexPath). They were registered with +setKeys:triggerChangeNotificationsForDependentKey: in +initialize. The guest's Foundation keeps that table
per class and the runtime runs the inherited +initialize for a subclass, so a subclass registered itself UNLESS it defines its own
+initialize (as the test's subclasses do): then nothing was registered and its selection keys were never notified.
They are +keyPathsForValuesAffecting<Key> class methods now, which every subclass inherits.

Deletion probe: remove one of the selectedObjects, selectionIndex, canSelectNext, canSelectPrevious (array) or selectedObjects,
selectedNodes, selectionIndexPath (tree) class methods and the count of its key reports FAIL (0). canRemove is also given by the
superclass's list (selection), so it is not a probe.
NSTreeController deallocation with content crashes at process teardown (an existing bug, not this test's subject): the test ends
with _exit after reporting.
*/
#import <AppKit/AppKit.h>
#include <stdio.h>
#include <unistd.h>

// Each defines its own +initialize, as an application subclass may: that is what kept the legacy registration from reaching it.
@interface SubArrayController : NSArrayController @end
@implementation SubArrayController + (void)initialize {} @end
@interface SubTreeController : NSTreeController @end
@implementation SubTreeController + (void)initialize {} @end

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

static int failures;
static void expect(BOOL pass, const char *name) {
    fprintf(stderr, "%s %s\n", pass ? "PASS" : "FAIL", name);
    if (!pass) failures++;
}

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    KeyCounter *counter = [[[KeyCounter alloc] init] autorelease];

    NSArrayController *array = [[[SubArrayController alloc] initWithContent:[NSMutableArray arrayWithObjects:
        [NSMutableDictionary dictionaryWithObject:@"a" forKey:@"n"], [NSMutableDictionary dictionaryWithObject:@"b" forKey:@"n"], nil]] autorelease];
    [array setSelectionIndex:0];
    for (NSString *key in @[@"selectedObjects", @"selectionIndex", @"canRemove", @"canSelectNext", @"canSelectPrevious"])
        [array addObserver:counter forKeyPath:key options:0 context:NULL];
    [counter reset];
    [array setSelectionIndex:1];
    expect([counter count:@"selectedObjects"] >= 1, "subclass of NSArrayController: selectedObjects notified");
    expect([counter count:@"selectionIndex"] >= 1, "subclass of NSArrayController: selectionIndex notified");
    expect([counter count:@"canRemove"] >= 1, "subclass of NSArrayController: canRemove notified");
    expect([counter count:@"canSelectNext"] >= 1, "subclass of NSArrayController: canSelectNext notified");
    expect([counter count:@"canSelectPrevious"] >= 1, "subclass of NSArrayController: canSelectPrevious notified");
    expect([[[[array selectedObjects] objectAtIndex:0] objectForKey:@"n"] isEqual:@"b"] && [array selectionIndex] == 1, "the selection did move to the second object");
    for (NSString *key in @[@"selectedObjects", @"selectionIndex", @"canRemove", @"canSelectNext", @"canSelectPrevious"])
        [array removeObserver:counter forKeyPath:key];

    NSMutableDictionary *leaf = [NSMutableDictionary dictionaryWithObjectsAndKeys:@"leaf", @"n", [NSMutableArray array], @"children", nil];
    NSMutableDictionary *root = [NSMutableDictionary dictionaryWithObjectsAndKeys:@"root", @"n", [NSMutableArray arrayWithObject:leaf], @"children", nil];
    NSTreeController *tree = [[[SubTreeController alloc] initWithContent:nil] autorelease];
    [tree setChildrenKeyPath:@"children"];
    [tree setContent:[NSMutableArray arrayWithObject:root]];
    NSIndexPath *first = [NSIndexPath indexPathWithIndex:0];
    [tree setSelectionIndexPath:first];
    for (NSString *key in @[@"selectedObjects", @"selectedNodes", @"selectionIndexPath"])
        [tree addObserver:counter forKeyPath:key options:0 context:NULL];
    [counter reset];
    [tree setSelectionIndexPath:[first indexPathByAddingIndex:0]];
    expect([counter count:@"selectedObjects"] >= 1, "subclass of NSTreeController: selectedObjects notified");
    expect([counter count:@"selectedNodes"] >= 1, "subclass of NSTreeController: selectedNodes notified");
    expect([counter count:@"selectionIndexPath"] >= 1, "subclass of NSTreeController: selectionIndexPath notified");
    expect([[tree selectedObjects] count] == 1 && [[tree selectedObjects] objectAtIndex:0] == leaf, "tree controller: the selected object is the child");
    for (NSString *key in @[@"selectedObjects", @"selectedNodes", @"selectionIndexPath"])
        [tree removeObserver:counter forKeyPath:key];

    fprintf(stderr, "RESULT failures=%d\n", failures);
    _exit(failures ? 1 : 0); // not [pool drain]: see the header
}
