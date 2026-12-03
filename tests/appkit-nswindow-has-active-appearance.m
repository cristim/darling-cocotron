// Copyright (C) 2026 Cristian Magherusan-Stanciu
//
// Licensed under the MIT license, the same as the rest of this project.
//
// QUIRK test (inference, nothing here was observed on macOS). SwiftUI sent the private -_hasActiveAppearanceIgnoringKeyFocus to a window of Xcode launched under Darling; it was missing.
// Checked: NSWindow responds to the private -_hasActiveAppearanceIgnoringKeyFocus and answers YES (chosen from the selector name; no macOS observation).
// The method reads no state, so it is called on a nil receiver and needs no window server.
// Prints PASS, or FAIL lines on stderr and exit status 1. No ARC.
// Build: clang -framework AppKit appkit-nswindow-has-active-appearance.m
#import <AppKit/AppKit.h>
#import <objc/runtime.h>
#include <stdio.h>

int main(void)
{
	SEL sel = sel_registerName("_hasActiveAppearanceIgnoringKeyFocus");
	Method method = class_getInstanceMethod([NSWindow class], sel);
	if (method == NULL) {
		fprintf(stderr, "FAIL: NSWindow has no -_hasActiveAppearanceIgnoringKeyFocus\n", "NSWindow", "_hasActiveAppearanceIgnoringKeyFocus");
		return 1;
	}
	BOOL (*imp)(id, SEL) = (BOOL (*)(id, SEL)) method_getImplementation(method);
	if (imp(nil, sel) != YES) {
		fprintf(stderr, "FAIL: it does not answer YES\n");
		return 1;
	}
	printf("PASS\n");
	return 0;
}
