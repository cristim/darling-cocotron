// Copyright (C) 2026 Cristian Magherusan-Stanciu
//
// Licensed under the MIT license, the same as the rest of this project.
//
// LOCAL EXPERIMENT (QUIRK, inference, nothing here was observed on macOS). SwiftUI's text field subclass was sent
// setAllowsWritingTools:, setAllowsWritingToolsAffordance:, setContentType: and setLineBreakStrategy:. They store
// their value (NO, nil or 0 until set); the NSButton additions of the same experiment (bezelColor, springLoaded,
// the cautionary-appearance flag, removeTarget:...) are checked too. Needs no window server. Prints PASS, or FAIL
// lines on stderr and exit status 1. No ARC.
// Build: clang -framework AppKit appkit-nstextfield-stored-state.m
#import <AppKit/AppKit.h>
#import <objc/message.h>
#include <stdio.h>

static int failures;
#define CHECK(c) do { if (!(c)) { fprintf(stderr, "FAIL line %d: %s\n", __LINE__, #c); failures++; } } while (0)

static BOOL flagRoundTrip(id object, const char *setter, const char *getter) {
	SEL set = sel_registerName(setter), get = sel_registerName(getter);
	if (![object respondsToSelector: set] || ![object respondsToSelector: get])
		return NO;
	if (((BOOL (*)(id, SEL)) objc_msgSend)(object, get))
		return NO;
	((void (*)(id, SEL, BOOL)) objc_msgSend)(object, set, YES);
	return ((BOOL (*)(id, SEL)) objc_msgSend)(object, get);
}

int main(void)
{
	@autoreleasepool {
		NSTextField *field = [[[NSTextField alloc] initWithFrame: NSMakeRect(0, 0, 50, 20)] autorelease];
		CHECK(flagRoundTrip(field, "setAllowsWritingTools:", "allowsWritingTools"));
		CHECK(flagRoundTrip(field, "setAllowsWritingToolsAffordance:", "allowsWritingToolsAffordance"));
		SEL setType = sel_registerName("setContentType:"), type = sel_registerName("contentType");
		CHECK([field respondsToSelector: setType] && [field respondsToSelector: type]);
		if (!failures) {
			CHECK(((id (*)(id, SEL)) objc_msgSend)(field, type) == nil);
			((void (*)(id, SEL, id)) objc_msgSend)(field, setType, @"username");
			CHECK([((id (*)(id, SEL)) objc_msgSend)(field, type) isEqual: @"username"]);
			SEL setStrategy = sel_registerName("setLineBreakStrategy:"), strategy = sel_registerName("lineBreakStrategy");
			((void (*)(id, SEL, NSInteger)) objc_msgSend)(field, setStrategy, 3);
			CHECK(((NSInteger (*)(id, SEL)) objc_msgSend)(field, strategy) == 3);
		}
		NSButton *button = [[[NSButton alloc] initWithFrame: NSMakeRect(0, 0, 50, 20)] autorelease];
		CHECK(flagRoundTrip(button, "setSpringLoaded:", "isSpringLoaded"));
		CHECK(flagRoundTrip(button, "_setUsesCautionaryAppearanceWhenActionIsDestructive:", "_usesCautionaryAppearanceWhenActionIsDestructive"));
		SEL setColor = sel_registerName("setBezelColor:"), color = sel_registerName("bezelColor");
		CHECK([button respondsToSelector: setColor] && [button respondsToSelector: color]);
		if ([button respondsToSelector: setColor] && [button respondsToSelector: color]) {
			((void (*)(id, SEL, id)) objc_msgSend)(button, setColor, [NSColor redColor]);
			CHECK([((id (*)(id, SEL)) objc_msgSend)(button, color) isEqual: [NSColor redColor]]);
		}
		SEL remove = sel_registerName("removeTarget:action:forControlEvents:");
		CHECK([button respondsToSelector: remove]);
	}
	if (failures)
		return 1;
	printf("PASS\n");
	return 0;
}
