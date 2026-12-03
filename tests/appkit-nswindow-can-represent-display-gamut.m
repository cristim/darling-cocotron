// Copyright (C) 2026 Cristian Magherusan-Stanciu
//
// Licensed under the MIT license, the same as the rest of this project.
//
// -[NSWindow canRepresentDisplayGamut:] is public API (macOS 10.12) and was missing; Xcode launched under Darling
// died of the unrecognized selector right after its main window existed. Checked: a window responds to it; sRGB
// (NSDisplayGamutSRGB = 1) answers YES; P3 (2) answers NO because no Darling screen reports a wide gamut (that
// answer is a choice, macOS would answer per screen, and was not asked); a key-value-observed window (whose class
// is the NSKVONotifying_ subclass Xcode's window had) answers the same.
// Needs no window server: the window is allocated but never initialized.
// Prints PASS, or FAIL lines on stderr and exit status 1. No ARC.
// Build: clang -framework AppKit appkit-nswindow-can-represent-display-gamut.m
#import <AppKit/AppKit.h>
#import <objc/message.h>
#import <objc/runtime.h>
#include <stdio.h>

static int failures;
#define CHECK(c) do { if (!(c)) { fprintf(stderr, "FAIL line %d: %s\n", __LINE__, #c); failures++; } } while (0)

@interface Observer : NSObject
@end
@implementation Observer
- (void) observeValueForKeyPath: (NSString *) keyPath ofObject: (id) object change: (NSDictionary *) change context: (void *) context {
}
@end

static BOOL gamut(id window, NSInteger value) {
	return ((BOOL (*)(id, SEL, NSInteger)) objc_msgSend)(window, @selector(canRepresentDisplayGamut:), value);
}

int main(void)
{
	@autoreleasepool {
		// Allocated, never initialized: initializing a window connects to the window server.
		NSWindow *window = class_createInstance([NSWindow class], 0);
		CHECK([window respondsToSelector: @selector(canRepresentDisplayGamut:)]);
		CHECK(gamut(window, 1));
		CHECK(!gamut(window, 2));

		Observer *observer = [[Observer new] autorelease];
		[window addObserver: observer forKeyPath: @"title" options: 0 context: NULL];
		CHECK(strcmp(class_getName(object_getClass(window)), "NSKVONotifying_NSWindow") == 0);
		CHECK(gamut(window, 1));
		CHECK(!gamut(window, 2));
		[window removeObserver: observer forKeyPath: @"title"];
		object_dispose(window);
	}
	if (failures) {
		return 1;
	}
	printf("PASS\n");
	return 0;
}
