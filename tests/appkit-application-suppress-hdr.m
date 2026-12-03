// Copyright (C) 2026 Cristian Magherusan-Stanciu
//
// Licensed under the MIT license, the same as the rest of this project.
//
// QUIRK test (inference, nothing here was observed on macOS). SwiftUI sent the private
// -applicationShouldSuppressHDRContent to the application object of Xcode launched under Darling; it was missing and
// the unrecognized-selector exception ended the launch. Checked: NSApplication responds to it and answers NO (a choice
// from the name, not observed). Needs no window server: the class is queried, not an instance.
// Prints PASS, or FAIL lines on stderr and exit status 1. No ARC.
// Build: clang -framework AppKit appkit-application-suppress-hdr.m
#import <AppKit/AppKit.h>
#import <objc/message.h>
#import <objc/runtime.h>
#include <stdio.h>

int main(void)
{
	SEL sel = sel_registerName("applicationShouldSuppressHDRContent");
	Method method = class_getInstanceMethod([NSApplication class], sel);
	if (method == NULL) {
		fprintf(stderr, "FAIL: NSApplication has no -applicationShouldSuppressHDRContent\n");
		return 1;
	}
	BOOL (*imp)(id, SEL) = (BOOL (*)(id, SEL)) method_getImplementation(method);
	if (imp(nil, sel) != NO) {
		fprintf(stderr, "FAIL: it does not answer NO\n");
		return 1;
	}
	printf("PASS\n");
	return 0;
}
