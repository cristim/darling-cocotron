// Tests NSWindow prefersFullWidthTitlebarWhenAccessoriesVisible and
// setShowsContentSeparator:forEdge: / showsContentSeparatorForEdge: storage,
// per-instance and per-edge isolation, KVC, and out-of-range edge safety.
#import <AppKit/AppKit.h>
#include <stdio.h>

@interface NSWindow (WindowTitlebarSeparatorTest)
- (BOOL) prefersFullWidthTitlebarWhenAccessoriesVisible;
- (void) setPrefersFullWidthTitlebarWhenAccessoriesVisible: (BOOL) value;
- (BOOL) showsContentSeparatorForEdge: (NSRectEdge) edge;
- (void) setShowsContentSeparator: (BOOL) shows
                            forEdge: (NSRectEdge) edge;
@end

static int failures = 0;

#define CHECK(cond, ...) do { \
    if (!(cond)) { \
        failures++; \
        fprintf(stderr, "FAIL line %d: ", __LINE__); \
        fprintf(stderr, __VA_ARGS__); \
        fputc('\n', stderr); \
    } \
} while (0)

int main(void) {
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    [NSApplication sharedApplication];

    NSWindow *win = [[NSWindow alloc] initWithContentRect: NSMakeRect(0, 0, 200, 150)
                                                styleMask: NSWindowStyleMaskTitled
                                                  backing: NSBackingStoreBuffered
                                                    defer: YES];
    [win setReleasedWhenClosed: NO];

    NSWindow *win2 = [[NSWindow alloc] initWithContentRect: NSMakeRect(0, 0, 200, 150)
                                                 styleMask: NSWindowStyleMaskTitled
                                                   backing: NSBackingStoreBuffered
                                                     defer: YES];
    [win2 setReleasedWhenClosed: NO];

    CHECK([win respondsToSelector: @selector(prefersFullWidthTitlebarWhenAccessoriesVisible)],
          "respondsToSelector: prefersFullWidthTitlebarWhenAccessoriesVisible");
    CHECK([win respondsToSelector: @selector(setPrefersFullWidthTitlebarWhenAccessoriesVisible:)],
          "respondsToSelector: setPrefersFullWidthTitlebarWhenAccessoriesVisible:");
    CHECK([win respondsToSelector: @selector(showsContentSeparatorForEdge:)],
          "respondsToSelector: showsContentSeparatorForEdge:");
    CHECK([win respondsToSelector: @selector(setShowsContentSeparator:forEdge:)],
          "respondsToSelector: setShowsContentSeparator:forEdge:");

    CHECK([win prefersFullWidthTitlebarWhenAccessoriesVisible] == NO,
          "default prefersFullWidthTitlebarWhenAccessoriesVisible should be NO");
    [win setPrefersFullWidthTitlebarWhenAccessoriesVisible: YES];
    CHECK([win prefersFullWidthTitlebarWhenAccessoriesVisible] == YES,
          "prefersFullWidthTitlebarWhenAccessoriesVisible should round-trip YES");
    CHECK([win2 prefersFullWidthTitlebarWhenAccessoriesVisible] == NO,
          "win2 prefersFullWidthTitlebarWhenAccessoriesVisible must stay independent");

    [win setValue: [NSNumber numberWithBool: NO]
           forKey: @"prefersFullWidthTitlebarWhenAccessoriesVisible"];
    CHECK([[win valueForKey: @"prefersFullWidthTitlebarWhenAccessoriesVisible"] boolValue] == NO,
          "KVC round-trip NO");
    [win setValue: [NSNumber numberWithBool: YES]
           forKey: @"prefersFullWidthTitlebarWhenAccessoriesVisible"];
    CHECK([[win valueForKey: @"prefersFullWidthTitlebarWhenAccessoriesVisible"] boolValue] == YES,
          "KVC round-trip YES");
    [win setPrefersFullWidthTitlebarWhenAccessoriesVisible: NO];

    NSRectEdge edges[] = {
        NSRectEdgeMinX,
        NSRectEdgeMinY,
        NSRectEdgeMaxX,
        NSRectEdgeMaxY
    };
    for (int i = 0; i < 4; i++) {
        CHECK([win showsContentSeparatorForEdge: edges[i]] == NO,
              "default showsContentSeparatorForEdge:%d should be NO", i);
    }

    // Round-trip YES -> NO for MinY and MaxX individually.
    [win setShowsContentSeparator: YES forEdge: NSRectEdgeMinY];
    CHECK([win showsContentSeparatorForEdge: NSRectEdgeMinY] == YES, "MinY should be YES");
    [win setShowsContentSeparator: NO forEdge: NSRectEdgeMinY];
    CHECK([win showsContentSeparatorForEdge: NSRectEdgeMinY] == NO, "MinY should clear to NO");

    [win setShowsContentSeparator: YES forEdge: NSRectEdgeMaxX];
    CHECK([win showsContentSeparatorForEdge: NSRectEdgeMaxX] == YES, "MaxX should be YES");
    [win setShowsContentSeparator: NO forEdge: NSRectEdgeMaxX];
    CHECK([win showsContentSeparatorForEdge: NSRectEdgeMaxX] == NO, "MaxX should clear to NO");

    // Multi-edge isolation and per-instance isolation against win2.
    [win setShowsContentSeparator: YES forEdge: NSRectEdgeMaxY];
    [win setShowsContentSeparator: YES forEdge: NSRectEdgeMinX];
    CHECK([win showsContentSeparatorForEdge: NSRectEdgeMaxY] == YES, "MaxY should be YES");
    CHECK([win showsContentSeparatorForEdge: NSRectEdgeMinX] == YES, "MinX should be YES");
    CHECK([win showsContentSeparatorForEdge: NSRectEdgeMinY] == NO, "MinY should remain NO");
    CHECK([win showsContentSeparatorForEdge: NSRectEdgeMaxX] == NO, "MaxX should remain NO");
    CHECK([win2 showsContentSeparatorForEdge: NSRectEdgeMaxY] == NO, "win2 MaxY must stay NO");
    CHECK([win2 showsContentSeparatorForEdge: NSRectEdgeMinX] == NO, "win2 MinX must stay NO");

    [win setShowsContentSeparator: NO forEdge: NSRectEdgeMaxY];
    CHECK([win showsContentSeparatorForEdge: NSRectEdgeMaxY] == NO, "MaxY should clear to NO");
    CHECK([win showsContentSeparatorForEdge: NSRectEdgeMinX] == YES, "MinX should remain YES");

    // Boundary and out-of-range edges must be safe no-ops and preserve existing state.
    [win setShowsContentSeparator: YES forEdge: (NSRectEdge) 4];
    [win setShowsContentSeparator: YES forEdge: (NSRectEdge) 8];
    [win setShowsContentSeparator: YES forEdge: (NSRectEdge) 99];
    [win setShowsContentSeparator: YES forEdge: (NSRectEdge) -1];
    CHECK([win showsContentSeparatorForEdge: (NSRectEdge) 4] == NO, "edge 4 should return NO");
    CHECK([win showsContentSeparatorForEdge: (NSRectEdge) 8] == NO, "edge 8 should return NO");
    CHECK([win showsContentSeparatorForEdge: (NSRectEdge) 99] == NO, "edge 99 should return NO");
    CHECK([win showsContentSeparatorForEdge: (NSRectEdge) -1] == NO, "edge -1 should return NO");
    CHECK([win showsContentSeparatorForEdge: NSRectEdgeMinX] == YES, "MinX preserved after OOB");
    CHECK([win showsContentSeparatorForEdge: NSRectEdgeMaxY] == NO, "MaxY preserved after OOB");

    [win2 close];
    [win2 release];
    [win close];
    [win release];
    [pool drain];
    puts(failures ? "FAIL" : "PASS");
    return failures != 0;
}
