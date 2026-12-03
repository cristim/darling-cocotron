// Copyright (C) 2026 Cristian Magherusan-Stanciu
//
// Licensed under the MIT license, the same as the rest of this project.
//
// LOCAL EXPERIMENT (QUIRK, inference, nothing here was observed on macOS). SwiftUI sends private state setters and
// getters to its views; they are stored values here (0 or NO until set). Checked by round trip on an NSView:
// _semanticContext, glass material context, vibrant blending style, layout direction propagation, autolayout
// hosting, contentStyle (and effectiveContentStyle), ignoreHitTest, plus measureMin:max:ideal: giving a non-negative
// ideal size. Needs no window server. Prints PASS, or FAIL lines on stderr and exit status 1. No ARC.
// Build: clang -framework AppKit appkit-nsview-swiftui-stored-state.m
#import <AppKit/AppKit.h>
#import <objc/message.h>
#include <stdio.h>

static int failures;
#define CHECK(c) do { if (!(c)) { fprintf(stderr, "FAIL line %d: %s\n", __LINE__, #c); failures++; } } while (0)

static void roundTrip(id view, const char *setter, const char *getter, NSInteger value) {
	SEL set = sel_registerName(setter), get = sel_registerName(getter);
	if (![view respondsToSelector: set] || ![view respondsToSelector: get]) {
		fprintf(stderr, "FAIL %s / %s missing\n", setter, getter);
		failures++;
		return;
	}
	if (((NSInteger (*)(id, SEL)) objc_msgSend)(view, get) != 0) {
		fprintf(stderr, "FAIL %s does not start at 0\n", getter);
		failures++;
	}
	((void (*)(id, SEL, NSInteger)) objc_msgSend)(view, set, value);
	if (((NSInteger (*)(id, SEL)) objc_msgSend)(view, get) != value) {
		fprintf(stderr, "FAIL %s does not return what %s stored\n", getter, setter);
		failures++;
	}
}

int main(void)
{
	@autoreleasepool {
		NSView *view = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 10, 10)] autorelease];
		roundTrip(view, "_setSemanticContext:", "_semanticContext", 8);
		CHECK(((NSInteger (*)(id, SEL)) objc_msgSend)(view, sel_registerName("_effectiveSemanticContext")) == 8);
		roundTrip(view, "set_glassMaterialContext:", "_glassMaterialContext", 3);
		roundTrip(view, "_setVibrantBlendingStyleForSubtree:", "_vibrantBlendingStyleForSubtree", 2);
		roundTrip(view, "_setUserInterfaceLayoutDirectionPropagatesToDescendants:", "_userInterfaceLayoutDirectionPropagatesToDescendants", 1);
		roundTrip(view, "_setWantsToHostAutolayoutEngine:", "_wantsToHostAutolayoutEngine", 1);
		roundTrip(view, "setContentStyle:", "contentStyle", 4);
		CHECK(((NSInteger (*)(id, SEL)) objc_msgSend)(view, sel_registerName("effectiveContentStyle")) == 4);
		roundTrip(view, "setIgnoreHitTest:", "ignoreHitTest", 1);
		NSSize min = NSMakeSize(-1, -1), max = min, ideal = min;
		((void (*)(id, SEL, NSSize *, NSSize *, NSSize *)) objc_msgSend)(view, sel_registerName("measureMin:max:ideal:"), &min, &max, &ideal);
		CHECK(ideal.width >= 0 && ideal.height >= 0 && min.width >= 0);
	}
	if (failures)
		return 1;
	printf("PASS\n");
	return 0;
}
