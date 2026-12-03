#import <AppKit/AppKit.h>
#include <stdio.h>

// NSButton bezelColor (public, copy), springLoaded (public) and the private contentView (a subview that replaces the previous
// one): stored as set; nil, NO and nil until then.
#define CHECK(c) do { if (!(c)) { printf("FAIL line %d: %s\n", __LINE__, #c); failures++; } } while (0)

@interface NSButton (Probe)
- (NSColor *)bezelColor; - (void)setBezelColor:(NSColor *)c; - (BOOL)isSpringLoaded; - (void)setSpringLoaded:(BOOL)f;
- (NSView *)contentView; - (void)setContentView:(NSView *)v;
@end

int main(void) {
    int failures = 0;
    @autoreleasepool {
        NSButton *b = [[[NSButton alloc] initWithFrame:NSMakeRect(0, 0, 50, 20)] autorelease];
        CHECK([b bezelColor] == nil && ![b isSpringLoaded] && [b contentView] == nil);
        [b setBezelColor:[NSColor redColor]]; [b setSpringLoaded:YES];
        CHECK([[b bezelColor] isEqual:[NSColor redColor]] && [b isSpringLoaded]);
        NSView *one = [[[NSView alloc] init] autorelease], *two = [[[NSView alloc] init] autorelease];
        [b setContentView:one];
        CHECK([b contentView] == one && [one superview] == b);
        [b setContentView:two];
        CHECK([b contentView] == two && [one superview] == nil && [two superview] == b);
        [b setContentView:nil];
        CHECK([b contentView] == nil && [two superview] == nil);
    }
    if (failures == 0) printf("PASS: NSButton stored properties\n");
    return failures ? 1 : 0;
}
