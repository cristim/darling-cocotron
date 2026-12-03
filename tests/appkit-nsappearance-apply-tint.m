// Copyright (C) 2026 Cristian Magherusan-Stanciu
//
// Licensed under the MIT license, the same as the rest of this project.
//
// LOCAL EXPERIMENT (QUIRK, inference, nothing here was observed on macOS). -[NSAppearance appearanceByApplyingTintColor:]
// was sent by SwiftUI under Darling; it answers the receiver. -[CALayer contentsCDRStrength] is a CGFloat that
// round-trips (0 until set). Needs no window server. Prints PASS, or FAIL lines on stderr and exit status 1. No ARC.
// Build: clang -framework AppKit -framework QuartzCore appkit-nsappearance-apply-tint.m
#import <AppKit/AppKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/message.h>
#include <stdio.h>

int main(void)
{
	@autoreleasepool {
		NSAppearance *appearance = [NSAppearance appearanceNamed: NSAppearanceNameAqua];
		SEL sel = sel_registerName("appearanceByApplyingTintColor:");
		if (appearance == nil || ![appearance respondsToSelector: sel]) {
			fprintf(stderr, "FAIL: no appearanceByApplyingTintColor:\n");
			return 1;
		}
		if (((id (*)(id, SEL, id)) objc_msgSend)(appearance, sel, nil) != appearance) {
			fprintf(stderr, "FAIL: does not answer the receiver\n");
			return 1;
		}
		CALayer *layer = [CALayer layer];
		SEL set = sel_registerName("setContentsCDRStrength:"), get = sel_registerName("contentsCDRStrength");
		if (![layer respondsToSelector: set] || ![layer respondsToSelector: get]) {
			fprintf(stderr, "FAIL: no contentsCDRStrength\n");
			return 1;
		}
		((void (*)(id, SEL, CGFloat)) objc_msgSend)(layer, set, 2.5);
		if (((CGFloat (*)(id, SEL)) objc_msgSend)(layer, get) != 2.5) {
			fprintf(stderr, "FAIL: CDR strength not stored\n");
			return 1;
		}
	}
	printf("PASS\n");
	return 0;
}
