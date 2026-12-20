/*
Guest test: an NSTextField accepts -_setUsesNonVibrantAppearance:. A guest application's text field subclass sends it from its
nib's -awakeFromNib; the unrecognized selector exception made every instantiation of that nib fail (a folder sidebar of a note
app never got its cell views).

Deletion probe: remove the method and the call raises NSInvalidArgumentException.
*/
#import <AppKit/AppKit.h>
#include <stdio.h>

@interface NSTextField (NonVibrantProbe)
- (void)_setUsesNonVibrantAppearance:(BOOL)flag;
@end

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    NSTextField *field = [[[NSTextField alloc] initWithFrame:NSMakeRect(0, 0, 10, 10)] autorelease];
    BOOL raised = NO;
    @try { [field _setUsesNonVibrantAppearance:YES]; } @catch (NSException *e) { raised = YES; }
    fprintf(stderr, "%s a text field accepts -_setUsesNonVibrantAppearance:\n", raised ? "FAIL" : "PASS");
    [pool drain];
    return raised ? 1 : 0;
}
