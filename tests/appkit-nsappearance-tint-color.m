// Copyright (C) 2026 Cristian Magherusan-Stanciu
//
// Licensed under the MIT license, the same as the rest of this project.
//
// QUIRK test (inference, nothing here was observed on macOS). SwiftUI sent the private -tintColor to an
// appearance of Xcode launched under Darling; it was missing. Checked: NSAppearance responds to it and returns an
// object (the default accent color, chosen from the name; no macOS observation). The value is not checked: it
// comes from +[NSColor controlAccentColor], which needs a window server.
// Needs no window server. Prints PASS, or FAIL lines on stderr and exit status 1. No ARC.
// Build: clang -framework AppKit appkit-nsappearance-tint-color.m
#import <AppKit/AppKit.h>
#import <objc/message.h>
#import <objc/runtime.h>
#include <stdio.h>

int main(void)
{
	SEL sel = sel_registerName("tintColor");
	Method method = class_getInstanceMethod([NSAppearance class], sel);
	if (method == NULL) {
		fprintf(stderr, "FAIL: NSAppearance has no -tintColor\n");
		return 1;
	}
	// The color itself is not called for: +[NSColor controlAccentColor] needs a window server.
	const char *type = method_getTypeEncoding(method);
	if (type == NULL || type[0] != '@') {
		fprintf(stderr, "FAIL: -tintColor does not return an object\n");
		return 1;
	}
	printf("PASS\n");
	return 0;
}
