// Copyright (C) 2026 Cristian Magherusan-Stanciu
//
// Licensed under the MIT license, the same as the rest of this project.
//
// QUIRK test (inference, nothing here was observed on macOS). SwiftUI sent the private -_effectiveSemanticContext to its hosting view of Xcode launched under Darling; it was missing. The return type is unknown; 0 reads the same as an integer default, NO or nil.
// Checked: NSView responds to the private -_effectiveSemanticContext and answers 0 (chosen from the selector name; no macOS observation).
// The method reads no state, so it is called on a nil receiver and needs no window server.
// Prints PASS, or FAIL lines on stderr and exit status 1. No ARC.
// Build: clang -framework AppKit appkit-nsview-effective-semantic-context.m
#import <AppKit/AppKit.h>
#import <objc/runtime.h>
#include <stdio.h>

int main(void)
{
	SEL sel = sel_registerName("_effectiveSemanticContext");
	Method method = class_getInstanceMethod([NSView class], sel);
	if (method == NULL) {
		fprintf(stderr, "FAIL: NSView has no -_effectiveSemanticContext\n", "NSView", "_effectiveSemanticContext");
		return 1;
	}
	NSInteger (*imp)(id, SEL) = (NSInteger (*)(id, SEL)) method_getImplementation(method);
	if (imp(nil, sel) != 0) {
		fprintf(stderr, "FAIL: it does not answer 0\n");
		return 1;
	}
	printf("PASS\n");
	return 0;
}
