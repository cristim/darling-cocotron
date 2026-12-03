// Copyright (C) 2026 Cristian Magherusan-Stanciu
//
// Licensed under the MIT license, the same as the rest of this project.
//
// Adapted from upstream darling-cocotron (which this base predates): -[NSAttributedString
// boundingRectWithSize:options:context:] was missing, and an application launched under Darling aborted on it. Values
// are NEEDS-REAL-MAC placeholders. Checked: the method answers a rect with a positive size at origin zero for a
// non-empty string, the context's totalBounds is that rect, -boundingRectWithSize:options: no longer aborts, and
// NSStringDrawingContext keeps maximumNumberOfLines and wrapsForTruncationMode as upstream declares them.
// Needs no window server. Prints PASS, or FAIL lines on stderr and exit status 1. No ARC.
// Build: clang -framework AppKit appkit-attributed-string-bounding-rect-context.m
#import <AppKit/AppKit.h>
#import <objc/message.h>
#include <stdio.h>

// The stale framework headers of some builds lack the declaration the repo's AppKit headers have.
@interface NSAttributedString (BoundingRectContextProbe)
- (NSRect) boundingRectWithSize: (NSSize) size options: (NSStringDrawingOptions) options context: (NSStringDrawingContext *) context;
@end

static int failures;
#define CHECK(c) do { if (!(c)) { fprintf(stderr, "FAIL line %d: %s\n", __LINE__, #c); failures++; } } while (0)

int main(void)
{
	@autoreleasepool {
		NSAttributedString *text = [[[NSAttributedString alloc] initWithString: @"Hello world"
				attributes: [NSDictionary dictionaryWithObject: [NSFont systemFontOfSize: 13] forKey: NSFontAttributeName]] autorelease];
		NSStringDrawingContext *context = [[NSStringDrawingContext new] autorelease];
		CHECK([text respondsToSelector: @selector(boundingRectWithSize:options:context:)]);
		NSRect rect = [text boundingRectWithSize: NSZeroSize options: 0 context: context];
		CHECK(rect.origin.x == 0 && rect.origin.y == 0);
		CHECK(rect.size.width > 0 && rect.size.height > 0);
		CHECK(NSEqualRects([context totalBounds], rect));
		NSRect plain = [text boundingRectWithSize: NSZeroSize options: 0];
		CHECK(NSEqualRects(plain, rect));

		SEL setLines = sel_registerName("setMaximumNumberOfLines:");
		SEL lines = sel_registerName("maximumNumberOfLines");
		CHECK([context respondsToSelector: setLines]);
		if ([context respondsToSelector: setLines]) {
			((void (*)(id, SEL, NSInteger)) objc_msgSend)(context, setLines, 3);
			CHECK(((NSInteger (*)(id, SEL)) objc_msgSend)(context, lines) == 3);
		}
		SEL setWraps = sel_registerName("setWrapsForTruncationMode:");
		SEL wraps = sel_registerName("wrapsForTruncationMode");
		CHECK([context respondsToSelector: setWraps]);
		if ([context respondsToSelector: setWraps]) {
			((void (*)(id, SEL, BOOL)) objc_msgSend)(context, setWraps, YES);
			CHECK(((BOOL (*)(id, SEL)) objc_msgSend)(context, wraps) == YES);
		}
	}
	if (failures)
		return 1;
	printf("PASS\n");
	return 0;
}
