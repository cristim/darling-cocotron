// Copyright (C) 2026 Cristian Magherusan-Stanciu
//
// Licensed under the MIT license, the same as the rest of this project.
//
// QUIRK test (inference, nothing here was observed on macOS). An application launched under Darling aborted
// because +[NSColor colorNamed:bundle:] answered nil for a name that its asset catalog lists but of which the
// reader finds no readable color. Darling now answers a flagged neutral grey for such a name. The fixture
// catalog has no color, so its image set "Halves" stands in for a listed name without a readable color.
// What is checked:
// - a name the catalog does not list still gives nil;
// - a listed name without a readable color gives a non-nil color, flagged by -_isPlaceholderColor;
// The branch for an image rendition that the reader cannot decode is not tested: that needs a catalog with
// such a rendition, which only Apple's actool writes and none is available here.
// Usage: appkit-catalog-placeholder-color <path of Assets.car>
// Prints PASS, or FAIL lines on stderr and exit status 1. No ARC.
// Build: clang -framework AppKit appkit-catalog-placeholder-color.m
#import <AppKit/AppKit.h>
#import <objc/message.h>
#import <objc/runtime.h>
#include <stdio.h>
#include <unistd.h>

static int failures;
#define CHECK(c) do { if (!(c)) { fprintf(stderr, "FAIL line %d: %s\n", __LINE__, #c); failures++; } } while (0)

int main(int argc, char **argv)
{
	if (argc < 2) {
		fprintf(stderr, "usage: %s <path of Assets.car>\n", argv[0]);
		return 2;
	}
	@autoreleasepool {
		NSString *dir = [NSTemporaryDirectory() stringByAppendingPathComponent:
				[NSString stringWithFormat: @"placeholder-color-%d.bundle", getpid()]];
		NSFileManager *fm = [NSFileManager defaultManager];
		[fm createDirectoryAtPath: [dir stringByAppendingPathComponent: @"Contents/Resources"]
		    withIntermediateDirectories: YES attributes: nil error: NULL];
		[fm copyItemAtPath: [NSString stringWithUTF8String: argv[1]]
		            toPath: [dir stringByAppendingPathComponent: @"Contents/Resources/Assets.car"] error: NULL];
		[[NSDictionary dictionaryWithObjectsAndKeys: @"org.darlinghq.test.placeholdercolor", @"CFBundleIdentifier",
				@"BNDL", @"CFBundlePackageType", nil]
				writeToFile: [dir stringByAppendingPathComponent: @"Contents/Info.plist"] atomically: YES];
		NSBundle *bundle = [NSBundle bundleWithPath: dir];
		CHECK(bundle != nil);

		CHECK([NSColor colorNamed: @"NoSuchColorInThisCatalog" bundle: bundle] == nil);

		NSColor *listed = [NSColor colorNamed: @"Halves" bundle: bundle];
		CHECK(listed != nil);
		SEL flag = sel_registerName("_isPlaceholderColor");
		CHECK([listed respondsToSelector: flag]);
		CHECK([listed respondsToSelector: flag] && ((BOOL (*)(id, SEL)) objc_msgSend)(listed, flag));

		[fm removeItemAtPath: dir error: NULL];
	}
	if (failures) {
		return 1;
	}
	printf("PASS\n");
	return 0;
}
