/*
 * Guest test: -[NSSplitViewController toggleSidebar:] collapses and expands
 * the sidebar NSSplitViewItem (preferring NSSplitViewItemBehaviorSidebar over
 * non-sidebar collapsible items) and hides/shows its view.
 */
#import <AppKit/AppKit.h>
#include <stdio.h>
#include <unistd.h>

static int failures;
static void expect(BOOL pass, const char *name) {
    fprintf(stderr, "%s %s\n", pass ? "PASS" : "FAIL", name);
    if (!pass) failures++;
}

static NSViewController *makeVC(NSSize size) {
    NSViewController *vc = [[[NSViewController alloc] init] autorelease];
    NSView *v = [[[NSView alloc] initWithFrame:NSMakeRect(0, 0, size.width, size.height)] autorelease];
    [vc setView:v];
    return vc;
}

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    [NSApplication sharedApplication];

    NSSplitViewController *svc = [[[NSSplitViewController alloc] init] autorelease];
    [[svc splitView] setFrame:NSMakeRect(0, 0, 600, 400)];

    NSViewController *sidebarVC = makeVC(NSMakeSize(150, 400));
    NSViewController *contentVC = makeVC(NSMakeSize(450, 400));

    NSSplitViewItem *sidebar = [NSSplitViewItem sidebarWithViewController:sidebarVC];
    NSSplitViewItem *content = [NSSplitViewItem splitViewItemWithViewController:contentVC];
    [content setCanCollapse:YES];

    // Put content first to verify behavior==Sidebar takes precedence over canCollapse.
    [svc addSplitViewItem:content];
    [svc addSplitViewItem:sidebar];
    [svc view];

    expect(![sidebar isCollapsed] && ![[sidebarVC view] isHidden],
           "sidebar starts expanded and visible");

    [svc toggleSidebar:nil];
    expect([sidebar isCollapsed] && [[sidebarVC view] isHidden] && ![content isCollapsed],
           "toggleSidebar: collapses sidebar item and hides its view");

    [svc toggleSidebar:nil];
    expect(![sidebar isCollapsed] && ![[sidebarVC view] isHidden],
           "second toggleSidebar: expands sidebar item and shows its view");

    [sidebar setCanCollapse:NO];
    [svc toggleSidebar:nil];
    expect(![sidebar isCollapsed],
           "toggleSidebar: does not collapse sidebar with canCollapse == NO");

    [pool drain];
    fprintf(stderr, "RESULT failures=%d\n", failures);
    _exit(failures ? 1 : 0);
}
