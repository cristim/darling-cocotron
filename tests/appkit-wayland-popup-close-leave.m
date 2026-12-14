// Copyright (C) 2026 Darling Developers
//
// Regression test for darlinghq/darling#4000: closing a pop-up window must not leave the Wayland backend with a listener
// that points at the freed window. A borderless child window maps as an xdg_popup; ordering it out only flushes, so the
// compositor's wl_surface.leave for it arrives after the window is freed (a titled toplevel is ordered out with a round
// trip, which delivers it first). The leave then used to be dispatched to the freed WaylandWindow: an exception or, once
// the memory was reused, an abort or a lost connection (the backend exits the process).
//
// Run it on a Wayland session with MallocScribble=1. PASS = the process is still running after the close and no exception
// reached the application; the window is freed before the connection is read (status 2 when it is not). A lost connection
// ends the process with status 1.
#import <AppKit/AppKit.h>
#include <stdio.h>
#include <unistd.h>

static int gExceptions, gFreed;

// NSApp keeps every window in its window list and drops it from -nextEventMatchingMask:untilDate:inMode:dequeue: once it is
// the only owner (AppKit/NSApplication.m:1996-2015, 2285); the test frees the popup without taking events, so it asks directly.
@interface NSApplication (WindowList)
- (void)_checkForReleasedWindows;
@end

@interface TestApp : NSApplication
@end
@implementation TestApp
// The backend catches what a handler throws and reports it here.
- (void)reportException:(NSException*)e
{
	gExceptions++;
	printf("exception: %s\n", [[e description] UTF8String]);
}
@end

@interface Popup : NSWindow
@end
@implementation Popup
- (void)dealloc
{
	gFreed = 1;
	[super dealloc];
}
@end

static void runLoopFor(NSTimeInterval seconds)
{
	[[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:seconds]];
}

int main(void)
{
	int status = 1;
	@autoreleasepool {
		[TestApp sharedApplication];
		[NSApp setActivationPolicy:NSApplicationActivationPolicyRegular];
		NSWindow* main = [[NSWindow alloc] initWithContentRect:NSMakeRect(100, 300, 400, 200) styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
		[main setReleasedWhenClosed:NO];
		[main makeKeyAndOrderFront:nil];
		runLoopFor(2);

		// Borderless, not main, with a parent: DarlingWindowPresentationPopup (AppKit/DarlingWindowPresentation.h).
		// The popup is owned by this scope, its parent's child list (until -removeChildWindow:) and NSApp's window list.
		Popup* popup = nil;
		@autoreleasepool {
			popup = [[Popup alloc] initWithContentRect:NSMakeRect(150, 250, 200, 80) styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
			[popup setReleasedWhenClosed:NO];
			[main addChildWindow:popup ordered:NSWindowAbove];
			[popup orderFront:nil];
		}
		runLoopFor(2);

		@autoreleasepool {
			[main removeChildWindow:popup];
			[popup close];
			[popup release];
		}
		popup = nil;
		[NSApp _checkForReleasedWindows];
		if (!gFreed) {
			printf("FAIL: setup: popup not freed, the test exercises nothing\n");
			fflush(stdout);
			return 2;
		}
		usleep(50000);	// the leave reaches the socket; nothing has dispatched it yet
		runLoopFor(3);
		(void)[NSEvent modifierFlags];

		status = gExceptions == 0 ? 0 : 1;
		printf("%s: freed before the leave %d, exceptions %d\n", status == 0 ? "PASS" : "FAIL", gFreed, gExceptions);
		[main orderOut:nil];
		[main release];
	}
	fflush(stdout);
	return status;
}
