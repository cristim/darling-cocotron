// Copyright (C) 2026 Cristian Magherusan-Stanciu
//
// Licensed under the MIT license, the same as the rest of this project.
//
// The class _NSConstraintBasedLayoutHostingView, the base class of SwiftUI's AppKitPlatformViewHost, was missing here;
// the Swift runtime aborted ("failed to demangle superclass of AppKitPlatformViewHost from mangled name
// 'So35_NSConstraintBasedLayoutHostingViewC'") when Xcode launched under Darling. Ported from upstream
// darling-cocotron (which this base predates). Checked: the class exists, derives from NSView, and a host made with
// -initWithHostedView: has the hosted view as a filling subview.
// Needs no window server. Prints PASS, or FAIL lines on stderr and exit status 1. No ARC.
// Build: clang -framework AppKit appkit-constraint-based-layout-hosting-view.m
#import <AppKit/AppKit.h>
#import <objc/message.h>
#include <stdio.h>

static int failures;
#define CHECK(c) do { if (!(c)) { fprintf(stderr, "FAIL line %d: %s\n", __LINE__, #c); failures++; } } while (0)

int main(void)
{
	@autoreleasepool {
		Class hosting = NSClassFromString(@"_NSConstraintBasedLayoutHostingView");
		CHECK(hosting != Nil);
		if (hosting == Nil)
			return 1;
		CHECK([hosting isSubclassOfClass: [NSView class]]);
		NSView *hosted = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 40, 20)] autorelease];
		id host = ((id (*)(id, SEL, id)) objc_msgSend)([hosting alloc], sel_registerName("initWithHostedView:"), hosted);
		CHECK(host != nil && [hosted superview] == host);
		CHECK(NSEqualRects([hosted frame], [host bounds]));
		[host release];
	}
	if (failures)
		return 1;
	printf("PASS\n");
	return 0;
}
