/*
Guest test: NSAnimationContext grouping and completionHandler behaviour.
Verifies nested beginGrouping/endGrouping, completionHandler execution order,
stack-block copying across stack frames, clearing/replacing handlers,
unmatched endGrouping, re-entrant grouping, exception safety in
runAnimationGroup:completionHandler:, and duration isolation across groups.
*/
#import <AppKit/AppKit.h>
#include <stdio.h>

static int failures;
static void expect(BOOL pass, const char *name) {
    fprintf(stderr, "%s %s\n", pass ? "PASS" : "FAIL", name);
    if (!pass) failures++;
}

__attribute__((noinline))
static void setStackCompletionHandler(NSAnimationContext *ctx, int *outVal, int expected) {
    int captured = expected;
    [ctx setCompletionHandler:^{
        *outVal = captured;
    }];
}

int main(void) {
    @autoreleasepool {
        NSAnimationContext *root = [NSAnimationContext currentContext];
        expect(root != nil, "root currentContext is non-nil");

        // Unmatched endGrouping on empty stack is a safe no-op.
        [NSAnimationContext endGrouping];
        expect([NSAnimationContext currentContext] == root,
               "unmatched endGrouping leaves root currentContext intact");

        __block int order = 0;
        __block int innerOrder = 0;
        __block int outerOrder = 0;
        __block BOOL innerSawOuter = NO;
        __block int reentrantRan = 0;

        [NSAnimationContext beginGrouping];
        NSAnimationContext *outer = [NSAnimationContext currentContext];
        expect(outer != root, "beginGrouping pushes a new currentContext");
        [outer setDuration: 1.5];
        [outer setCompletionHandler: ^{
            outerOrder = ++order;
            [NSAnimationContext beginGrouping];
            [[NSAnimationContext currentContext] setCompletionHandler:^{
                reentrantRan = 1;
            }];
            [NSAnimationContext endGrouping];
        }];

        [NSAnimationContext beginGrouping];
        NSAnimationContext *inner = [NSAnimationContext currentContext];
        expect(inner != outer, "nested beginGrouping pushes a distinct context");
        [inner setCompletionHandler: ^{
            innerOrder = ++order;
            innerSawOuter = ([NSAnimationContext currentContext] == outer);
        }];
        [NSAnimationContext endGrouping];

        expect(innerOrder == 1, "inner completionHandler ran on inner endGrouping");
        expect(innerSawOuter, "inner completionHandler ran after popping to outer context");
        expect([NSAnimationContext currentContext] == outer, "currentContext restored to outer");
        expect([outer duration] == 1.5, "outer duration preserved across inner group");

        [NSAnimationContext endGrouping];
        expect(outerOrder == 2 && reentrantRan == 1,
               "outer completionHandler and re-entrant grouping ran on outer endGrouping");
        expect([NSAnimationContext currentContext] == root, "currentContext restored to root");

        // Stack-allocated block must be copied so it survives caller frame unwind.
        int stackResult = 0;
        [NSAnimationContext beginGrouping];
        setStackCompletionHandler([NSAnimationContext currentContext], &stackResult, 42);
        [NSAnimationContext endGrouping];
        expect(stackResult == 42, "stack-block completionHandler survives caller frame return");

        // Replacing and clearing completionHandler with nil.
        __block int firstRan = 0;
        __block int secondRan = 0;
        [NSAnimationContext beginGrouping];
        [[NSAnimationContext currentContext] setCompletionHandler:^{ firstRan = 1; }];
        [[NSAnimationContext currentContext] setCompletionHandler:^{ secondRan = 1; }];
        [[NSAnimationContext currentContext] setCompletionHandler:nil];
        [NSAnimationContext endGrouping];
        expect(firstRan == 0 && secondRan == 0, "clearing completionHandler with nil prevents execution");

        __block int groupChanged = 0;
        __block int groupCompleted = 0;
        [NSAnimationContext runAnimationGroup:^(NSAnimationContext *ctx) {
            [ctx setCompletionHandler:^{
                groupChanged++;
            }];
        } completionHandler:^{
            groupCompleted = (groupChanged == 1) ? 1 : 0;
        }];
        expect(groupChanged == 1 && groupCompleted == 1,
               "runAnimationGroup:completionHandler: runs both context and group completion");

        // Exception inside runAnimationGroup: still pops the group stack.
        __block int excGroupCompleted = 0;
        @try {
            [NSAnimationContext runAnimationGroup:^(NSAnimationContext *ctx) {
                (void)ctx;
                [NSException raise:@"TestException" format:@"boom"];
            } completionHandler:^{
                excGroupCompleted = 1;
            }];
        } @catch (NSException *e) {
            (void)e;
        }
        expect([NSAnimationContext currentContext] == root && excGroupCompleted == 0,
               "exception in runAnimationGroup: pops group stack and skips group completion");

        fprintf(stderr, "RESULT failures=%d\n", failures);
    }
    return failures ? 1 : 0;
}
