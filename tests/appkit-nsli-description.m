/*
Guest test: views and layout guides describe themselves to the native constraint code with -nsli_description (it builds the text
of its layout diagnostics from it). Without it, the first diagnostic about a nib's constraints raised an unrecognized selector
exception from -awakeFromNib.

Deletion probe: remove the two -nsli_description methods and both checks fail with an unrecognized selector exception.
*/
#import <AppKit/AppKit.h>
#import <AppKit/NSLayoutGuide.h>
#include <stdio.h>
#include <string.h>

static int failures;
static void expect(BOOL pass, const char *name) {
    fprintf(stderr, "%s %s\n", pass ? "PASS" : "FAIL", name);
    if (!pass) failures++;
}

@interface NSView (NSLIProbe)
- (NSString *)nsli_description;
@end
@interface NSLayoutGuide (NSLIProbe)
- (NSString *)nsli_description;
@end

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    NSTextField *field = [[[NSTextField alloc] initWithFrame:NSMakeRect(0, 0, 10, 10)] autorelease];
    NSString *text = [field nsli_description];
    expect(text != nil && strstr([text UTF8String], "NSTextField") != NULL, "a view describes itself with its class name");
    NSLayoutGuide *guide = [[[NSLayoutGuide alloc] init] autorelease];
    text = [guide nsli_description];
    expect(text != nil && strstr([text UTF8String], "NSLayoutGuide") != NULL, "a layout guide describes itself with its class name");
    fprintf(stderr, "RESULT failures=%d\n", failures);
    [pool drain];
    return failures ? 1 : 0;
}
