// Copyright (C) 2026 Cristian Magherusan-Stanciu
//
// Licensed under the MIT license, the same as the rest of this project.
//
// QUIRK test (inference, nothing here was observed on macOS). An application launched under Darling called
// CTFontManagerRegisterFontsForURL for each bundled font with process scope and released *error afterwards; the
// stub answered false without setting *error and the application trapped. What is checked:
// - a supported font file answers true and leaves *error NULL;
// - a missing file answers false and sets *error (domain and code 101 FileNotFound);
// - the public neighbours the same registration code uses answer: CTFontManagerCreateFontDescriptorsFromURL gives
//   a non-NULL array with one descriptor for the font file, +[NSFont systemFontOfSize:weight:] is non-nil.
// Usage: coretext-font-manager-register-url <path of a .ttf file>
// Prints PASS, or FAIL lines on stderr and exit status 1. No ARC.
// Build: clang -framework AppKit -framework CoreText coretext-font-manager-register-url.m
#import <AppKit/AppKit.h>
#import <CoreText/CoreText.h>
#include <stdio.h>

static int failures;
#define CHECK(c) do { if (!(c)) { fprintf(stderr, "FAIL line %d: %s\n", __LINE__, #c); failures++; } } while (0)

int main(int argc, char **argv)
{
	if (argc < 2) {
		fprintf(stderr, "usage: %s <path of a .ttf file>\n", argv[0]);
		return 2;
	}
	@autoreleasepool {
		NSURL *font = [NSURL fileURLWithPath: [NSString stringWithUTF8String: argv[1]]];
		CFErrorRef error = NULL;
		CHECK(CTFontManagerRegisterFontsForURL((CFURLRef) font, kCTFontManagerScopeProcess, &error));
		CHECK(error == NULL);

		NSURL *missing = [NSURL fileURLWithPath: @"/nonexistent/no-such-font.ttf"];
		error = NULL;
		CHECK(!CTFontManagerRegisterFontsForURL((CFURLRef) missing, kCTFontManagerScopeProcess, &error));
		CHECK(error != NULL);
		if (error != NULL) {
			CHECK(CFErrorGetCode(error) == 101);
			CFRelease(error);
		}

		CFArrayRef descriptors = CTFontManagerCreateFontDescriptorsFromURL((CFURLRef) font);
		CHECK(descriptors != NULL);
		if (descriptors != NULL) {
			CHECK(CFArrayGetCount(descriptors) == 1);
			CFRelease(descriptors);
		}

		CHECK([NSFont systemFontOfSize: 13 weight: NSFontWeightRegular] != nil);
	}
	if (failures) {
		return 1;
	}
	printf("PASS\n");
	return 0;
}
