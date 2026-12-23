// CFLAGS: -framework AppKit -framework Foundation
// -[NSToolbar minimumInlineWindowTitleWidth] and its setter are private and undocumented; an application was seen
// to call the setter. GUESS from the name: a width, 0 until it is set. This pins Darling's behaviour: the value is
// stored for each toolbar and changes nothing else. Not covered: any effect on the layout, which does not use it.
#import <AppKit/AppKit.h>
#include <stdio.h>

@interface NSToolbar (InlineTitleWidth)
- (CGFloat)minimumInlineWindowTitleWidth;
- (void)setMinimumInlineWindowTitleWidth:(CGFloat)width;
@end

static int failures;
#define CHECK(c) do { if (!(c)) { \
    fprintf(stderr, "FAIL line %d: %s\n", __LINE__, #c); failures++; } } while (0)

int main(void) {
    @autoreleasepool {
        if (![NSToolbar instancesRespondToSelector:@selector(setMinimumInlineWindowTitleWidth:)]
            || ![NSToolbar instancesRespondToSelector:@selector(minimumInlineWindowTitleWidth)]) {
            fprintf(stderr, "FAIL: the accessors do not exist\n");
            return 1;
        }
        NSToolbar *first = [[NSToolbar alloc] initWithIdentifier:@"first"];
        NSToolbar *second = [[NSToolbar alloc] initWithIdentifier:@"second"];
        CHECK([first minimumInlineWindowTitleWidth] == 0);
        [first setCenteredItemIdentifier:@"centered"];
        CGFloat ratio = [first preferredPrincipalItemWidthRatio];

        [first setMinimumInlineWindowTitleWidth:120.5];
        CHECK([first minimumInlineWindowTitleWidth] == 120.5);
        CHECK([second minimumInlineWindowTitleWidth] == 0);
        CHECK([[first centeredItemIdentifier] isEqualToString:@"centered"]);
        CHECK([first preferredPrincipalItemWidthRatio] == ratio);

        [first setPreferredPrincipalItemWidthRatio:0.5];
        CHECK([first minimumInlineWindowTitleWidth] == 120.5);
        [first setMinimumInlineWindowTitleWidth:0];
        CHECK([first minimumInlineWindowTitleWidth] == 0);
    }
    if (failures) return 1;
    printf("PASS: appkit-toolbar-inline-title-width\n");
    return 0;
}
