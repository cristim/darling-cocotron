/*
Guest test: an NSTextList keeps a marker text attachment set with -setMarkerTextAttachment:. A guest application's list code sends it
while it builds a note's list formatting; the unrecognized selector exception was uncaught and ended the process.

Deletion probe: remove the two methods and the call raises NSInvalidArgumentException.
*/
#import <AppKit/AppKit.h>
#include <stdio.h>

@interface NSTextList (MarkerProbe)
- (id)markerTextAttachment;
- (void)setMarkerTextAttachment:(id)attachment;
@end

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    NSTextList *list = [[[NSTextList alloc] initWithMarkerFormat:NSTextListMarkerDisc options:0] autorelease];
    NSTextAttachment *attachment = [[[NSTextAttachment alloc] init] autorelease];
    BOOL raised = NO;
    @try { [list setMarkerTextAttachment:attachment]; } @catch (NSException *e) { raised = YES; }
    BOOL pass = !raised && [list markerTextAttachment] == attachment;
    fprintf(stderr, "%s a text list keeps the marker text attachment it is given\n", pass ? "PASS" : "FAIL");
    [list setMarkerTextAttachment:nil];
    BOOL cleared = [list markerTextAttachment] == nil;
    fprintf(stderr, "%s and forgets it when set to nil\n", cleared ? "PASS" : "FAIL");
    [pool drain];
    return pass && cleared ? 0 : 1;
}
