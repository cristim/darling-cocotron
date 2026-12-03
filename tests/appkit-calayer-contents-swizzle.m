// Copyright (C) 2026 Cristian Magherusan-Stanciu
//
// Licensed under the MIT license, the same as the rest of this project.
//
// LOCAL EXPERIMENT (QUIRK, inference, nothing here was observed on macOS). SwiftUI's ImageLayer was sent
// -setContentsSwizzle: while Xcode launched under Darling. Checked: a CALayer answers "RGBA" until it is set, then
// the value set; the same for contentsMultiplyColor (NULL until set). Needs no window server. Prints PASS, or FAIL lines on stderr and exit status 1. No ARC.
// Build: clang -framework AppKit -framework QuartzCore appkit-calayer-contents-swizzle.m
#import <AppKit/AppKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/message.h>
#include <stdio.h>

int main(void)
{
	@autoreleasepool {
		CALayer *layer = [CALayer layer];
		SEL set = sel_registerName("setContentsSwizzle:"), get = sel_registerName("contentsSwizzle");
		if (![layer respondsToSelector: set] || ![layer respondsToSelector: get]) {
			fprintf(stderr, "FAIL: CALayer lacks contentsSwizzle\n");
			return 1;
		}
		if (![((id (*)(id, SEL)) objc_msgSend)(layer, get) isEqual: @"RGBA"]) {
			fprintf(stderr, "FAIL: default is not RGBA\n");
			return 1;
		}
		((void (*)(id, SEL, id)) objc_msgSend)(layer, set, @"AAAA");
		if (![((id (*)(id, SEL)) objc_msgSend)(layer, get) isEqual: @"AAAA"]) {
			fprintf(stderr, "FAIL: value not stored\n");
			return 1;
		}
		SEL setColor = sel_registerName("setContentsMultiplyColor:"), color = sel_registerName("contentsMultiplyColor");
		if (![layer respondsToSelector: setColor] || ![layer respondsToSelector: color]) {
			fprintf(stderr, "FAIL: CALayer lacks contentsMultiplyColor\n");
			return 1;
		}
		if (((void *(*)(id, SEL)) objc_msgSend)(layer, color) != NULL) {
			fprintf(stderr, "FAIL: multiply color does not start NULL\n");
			return 1;
		}
		CGColorRef red = CGColorCreateGenericRGB(1, 0, 0, 1);
		((void (*)(id, SEL, CGColorRef)) objc_msgSend)(layer, setColor, red);
		if (((void *(*)(id, SEL)) objc_msgSend)(layer, color) != (void *) red) {
			fprintf(stderr, "FAIL: multiply color not stored\n");
			return 1;
		}
		CGColorRelease(red);
	}
	printf("PASS\n");
	return 0;
}
