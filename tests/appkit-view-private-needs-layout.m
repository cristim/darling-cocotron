/*
Guest test: a view answers -_setNeedsLayout and marks itself (and the views above it) as needing layout. A guest application
sends it to its text view; the unrecognized selector exception ended the process.

Deletion probe: remove the method and the call raises NSInvalidArgumentException.
*/
#import <AppKit/AppKit.h>
#include <stdio.h>

@interface NSView (PrivateNeedsLayoutProbe)
- (void)_setNeedsLayout;
@end

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    NSView *root = [[[NSView alloc] initWithFrame:NSMakeRect(0, 0, 100, 100)] autorelease];
    NSView *child = [[[NSView alloc] initWithFrame:NSMakeRect(0, 0, 10, 10)] autorelease];
    [root addSubview:child];
    [root layoutSubtreeIfNeeded];
    BOOL raised = NO;
    @try { [child _setNeedsLayout]; } @catch (NSException *e) { raised = YES; }
    BOOL pass = !raised && [child needsLayout] && [root needsLayout];
    fprintf(stderr, "%s a view answers -_setNeedsLayout and needs layout afterwards\n", pass ? "PASS" : "FAIL");
    [pool drain];
    return pass ? 0 : 1;
}
