/*
 * Guest test: NSMenu font, allowsContextMenuPlugIns, and
 * automaticallyInsertsWritingToolsItems properties, defaults, and copying.
 */
#import <AppKit/AppKit.h>
#include <stdio.h>
#include <unistd.h>

static int failures;
static void expect(BOOL pass, const char *name) {
    fprintf(stderr, "%s %s\n", pass ? "PASS" : "FAIL", name);
    if (!pass) failures++;
}

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];

    NSMenu *menu = [[NSMenu alloc] initWithTitle: @"Context"];
    expect([menu font] == nil, "NSMenu font defaults to nil");
    expect([menu allowsContextMenuPlugIns] == YES,
           "NSMenu allowsContextMenuPlugIns defaults to YES");
    expect([menu automaticallyInsertsWritingToolsItems] == YES,
           "NSMenu automaticallyInsertsWritingToolsItems defaults to YES");

    NSFont *font = [NSFont systemFontOfSize: 13.0];
    [menu setFont: font];
    [menu setAllowsContextMenuPlugIns: NO];
    [menu setAutomaticallyInsertsWritingToolsItems: NO];

    expect([[menu font] isEqual: font], "NSMenu setFont:/font round-trips");
    expect([menu allowsContextMenuPlugIns] == NO,
           "NSMenu setAllowsContextMenuPlugIns:NO round-trips");
    expect([menu automaticallyInsertsWritingToolsItems] == NO,
           "NSMenu setAutomaticallyInsertsWritingToolsItems:NO round-trips");

    NSMenu *copy = [menu copy];
    expect([[copy font] isEqual: font], "NSMenu copy preserves font");
    expect([copy allowsContextMenuPlugIns] == NO,
           "NSMenu copy preserves allowsContextMenuPlugIns");
    expect([copy automaticallyInsertsWritingToolsItems] == NO,
           "NSMenu copy preserves automaticallyInsertsWritingToolsItems");

    [copy release];
    [menu release];
    [pool drain];
    fprintf(stderr, "RESULT failures=%d\n", failures);
    _exit(failures ? 1 : 0);
}
