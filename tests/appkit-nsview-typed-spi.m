// Copyright (C) 2026 Cristian Magherusan-Stanciu
//
// Licensed under the MIT license, the same as the rest of this project.
//
// LOCAL EXPERIMENT (QUIRK, inference, nothing here was observed on macOS). Private and SwiftUI-facing view and layer
// methods with their real C types, found by the local selector collector: -_baselineOffsetsAtSize: (a struct of two
// CGFloat), -_getIntrinsicArtworkSize:alignmentRectInsets:idealContentInsets:maxContentInsets: (out parameters, BOOL),
// -contentsEDRStrength (CGFloat round trip on a CALayer), -setContentsScaling:, -_primitiveSetNextKeyView: (sets the
// next key view). Needs no window server. Prints PASS, or FAIL lines on stderr and exit status 1. No ARC.
// Build: clang -framework AppKit -framework QuartzCore appkit-nsview-typed-spi.m
#import <AppKit/AppKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/message.h>
#include <stdio.h>

static int failures;
#define CHECK(c) do { if (!(c)) { fprintf(stderr, "FAIL line %d: %s\n", __LINE__, #c); failures++; } } while (0)

typedef struct { CGFloat first; CGFloat last; } Offsets;

int main(void)
{
	@autoreleasepool {
		NSView *view = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 10, 10)] autorelease];
		SEL baseline = sel_registerName("_baselineOffsetsAtSize:");
		CHECK([view respondsToSelector: baseline]);
		SEL artwork = sel_registerName("_getIntrinsicArtworkSize:alignmentRectInsets:idealContentInsets:maxContentInsets:");
		CHECK([view respondsToSelector: artwork]);
		if (failures)
			return 1;
		Offsets offsets = ((Offsets (*)(id, SEL, NSSize)) objc_msgSend)(view, baseline, NSMakeSize(10, 10));
		CHECK(offsets.first == 0 && offsets.last == 0);
		NSSize size = NSMakeSize(5, 5);
		NSEdgeInsets a = {1, 1, 1, 1}, b = a, c = a;
		BOOL ok = ((BOOL (*)(id, SEL, NSSize *, NSEdgeInsets *, NSEdgeInsets *, NSEdgeInsets *)) objc_msgSend)(view, artwork, &size, &a, &b, &c);
		CHECK(ok && size.width == 0 && a.top == 0 && b.left == 0 && c.bottom == 0);
		NSView *other = [[[NSView alloc] initWithFrame: NSZeroRect] autorelease];
		((void (*)(id, SEL, id)) objc_msgSend)(view, sel_registerName("_primitiveSetNextKeyView:"), other);
		CHECK([view nextKeyView] == other);

		CALayer *layer = [CALayer layer];
		SEL set = sel_registerName("setContentsEDRStrength:"), get = sel_registerName("contentsEDRStrength");
		CHECK([layer respondsToSelector: set] && [layer respondsToSelector: get]);
		if ([layer respondsToSelector: set] && [layer respondsToSelector: get]) {
			((void (*)(id, SEL, CGFloat)) objc_msgSend)(layer, set, 1.5);
			CHECK(((CGFloat (*)(id, SEL)) objc_msgSend)(layer, get) == 1.5);
		}
		CHECK([layer respondsToSelector: sel_registerName("setContentsScaling:")]);
	}
	if (failures)
		return 1;
	printf("PASS\n");
	return 0;
}
