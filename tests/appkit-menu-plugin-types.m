/*
 * Guest test: -[NSMenu _setMenuPluginTypes:] (observed at runtime, rung 4, when
 * clicking inside a table cell in Notes; GUESS rung 6 signature/no-op) accepts
 * plugin types without raising NSInvalidArgumentException.
 */
#import <AppKit/AppKit.h>
#include <stdio.h>

@interface NSMenu (MenuPluginTypesProbe)
- (void) _setMenuPluginTypes: (id) types;
@end

static int failures;
static void expect(BOOL pass, const char *name) {
    fprintf(stderr, "%s %s\n", pass ? "PASS" : "FAIL", name);
    if (!pass) failures++;
}

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];

    NSMenu *menu = [[[NSMenu alloc] initWithTitle:@"TableActions"] autorelease];
    [menu addItemWithTitle:@"Row" action:NULL keyEquivalent:@""];
    expect([menu respondsToSelector:@selector(_setMenuPluginTypes:)],
           "NSMenu respondsToSelector:_setMenuPluginTypes:");

    BOOL threw = NO;
    @try {
        [menu _setMenuPluginTypes:[NSArray arrayWithObject:@"com.apple.test"]];
        [menu _setMenuPluginTypes:nil];
    } @catch (NSException *ex) {
        threw = YES;
        fprintf(stderr, "unexpected exception: %s\n", [[ex description] UTF8String]);
    }
    expect(!threw, "_setMenuPluginTypes: handles array and nil without throwing");
    expect([menu numberOfItems] == 1, "_setMenuPluginTypes: preserves existing menu items");

    [pool drain];
    fprintf(stderr, "RESULT failures=%d\n", failures);
    return failures ? 1 : 0;
}
