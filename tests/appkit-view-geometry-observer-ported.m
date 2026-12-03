// Copyright (C) 2026 Cristian Magherusan-Stanciu
//
// Licensed under the MIT license, the same as the rest of this project.
//
// -[NSView _observerForChangesInGeometryInWindow:] (private; SwiftUI's hosting view uses it) was missing and a
// constant nil answer led to a crash in NSHostingView.rootTransform when Xcode launched under Darling. Ported from
// upstream darling-cocotron (which this base predates); the part that reacts to a view being added or removed is left
// out. Checked: the observer is non-nil, the block runs once at once, again after a frame change, and no more after
// the observer is released. Needs no window server. Prints PASS, or FAIL lines on stderr and exit status 1. No ARC.
// Build: clang -framework AppKit appkit-view-geometry-observer-ported.m
#import <AppKit/AppKit.h>
#import <objc/message.h>
#include <stdio.h>

static int failures;
#define CHECK(c) do { if (!(c)) { fprintf(stderr, "FAIL line %d: %s\n", __LINE__, #c); failures++; } } while (0)

int main(void)
{
	@autoreleasepool {
		NSView *view = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 10, 10)] autorelease];
		SEL sel = sel_registerName("_observerForChangesInGeometryInWindow:");
		CHECK([view respondsToSelector: sel]);
		if (failures)
			return 1;
		[view setPostsFrameChangedNotifications: YES];
		__block int calls = 0;
		id observer = nil;
		@autoreleasepool {
			observer = [((id (*)(id, SEL, id)) objc_msgSend)(view, sel, ^(NSView *v) { calls++; }) retain];
		}
		CHECK(observer != nil);
		CHECK(calls == 1);
		[view setFrame: NSMakeRect(0, 0, 20, 20)];
		CHECK(calls == 2);
		[observer release]; // the autorelease pool above already gave up its reference
		[view setFrame: NSMakeRect(0, 0, 30, 30)];
		CHECK(calls == 2);
	}
	if (failures)
		return 1;
	printf("PASS\n");
	return 0;
}
