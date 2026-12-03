// Copyright (C) 2026 Cristian Magherusan-Stanciu
//
// Licensed under the MIT license, the same as the rest of this project.
//
// LOCAL EXPERIMENT (QUIRK, inference, nothing here was observed on macOS). SwiftUI's own NSButton subclass was
// sent -contentView, -setContentView:, -addTarget:action:forControlEvents: and -set_glassMaterialContext: while
// Xcode launched under Darling. Checked: -contentView is a non-nil subview of the button filling its bounds;
// -setContentView: replaces it (the old one leaves the button); -setContentView:nil makes the next -contentView
// make a new view; -addTarget:action:forControlEvents: leaves the control's target and action alone;
// -set_glassMaterialContext: exists. Needs no window server. Prints PASS, or FAIL lines on stderr and exit
// status 1. No ARC.
// Build: clang -framework AppKit appkit-nsbutton-content-view.m
#import <AppKit/AppKit.h>
#import <objc/message.h>
#include <stdio.h>

static int failures;
#define CHECK(c) do { if (!(c)) { fprintf(stderr, "FAIL line %d: %s\n", __LINE__, #c); failures++; } } while (0)

int main(void)
{
	@autoreleasepool {
		NSButton *button = [[[NSButton alloc] initWithFrame: NSMakeRect(0, 0, 100, 30)] autorelease];
		SEL contentView = sel_registerName("contentView"), setContentView = sel_registerName("setContentView:");
		SEL addTarget = sel_registerName("addTarget:action:forControlEvents:"), glass = sel_registerName("set_glassMaterialContext:");
		CHECK([button respondsToSelector: contentView] && [button respondsToSelector: setContentView]);
		CHECK([button respondsToSelector: addTarget] && [button respondsToSelector: glass]);
		if (failures)
			return 1;
		NSView *first = ((id (*)(id, SEL)) objc_msgSend)(button, contentView);
		CHECK(first != nil && [first superview] == button);
		CHECK(NSEqualRects([first frame], [button bounds]));
		NSView *second = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 5, 5)] autorelease];
		((void (*)(id, SEL, id)) objc_msgSend)(button, setContentView, second);
		CHECK([first superview] == nil && [second superview] == button);
		CHECK(((id (*)(id, SEL)) objc_msgSend)(button, contentView) == second);
		((void (*)(id, SEL, id)) objc_msgSend)(button, setContentView, nil);
		CHECK([second superview] == nil);
		NSView *third = ((id (*)(id, SEL)) objc_msgSend)(button, contentView);
		CHECK(third != nil && third != second && [third superview] == button);

		id target = [NSObject new];
		[button setTarget: target];
		[button setAction: @selector(description)];
		((void (*)(id, SEL, id, SEL, NSUInteger)) objc_msgSend)(button, addTarget, button, @selector(copy), 64);
		CHECK([button target] == target && [button action] == @selector(description));
		((void (*)(id, SEL, NSInteger)) objc_msgSend)(button, glass, 3);
		[target release];
	}
	if (failures)
		return 1;
	printf("PASS\n");
	return 0;
}
