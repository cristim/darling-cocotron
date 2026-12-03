// Copyright (C) 2026 Cristian Magherusan-Stanciu
//
// Licensed under the MIT license, the same as the rest of this project.
//
// QUIRK test (inference, nothing here was observed on macOS). Xcode launched under Darling was seen to
// need a non-nil image where Darling had none:
// - a vector (SVG) symbol image of an asset catalog that the catalog reader cannot decode (no fixture with
//   such a rendition exists, so that path is exercised only by launching the application);
// - the private -[NSImage initWithISIcon:], which was missing;
// - the private -[NSImage _isSymbolImage], which was missing.
// What is checked here, through the public and private API:
// - a symbol name that no symbol set has still gives a non-nil image of positive size, and that image answers
//   YES to -_isSymbolImage;
// - -initWithISIcon: (any argument) gives a non-nil image of positive size, flagged by -_isPlaceholderImage;
//   an ordinary image is not flagged and answers NO to -_isSymbolImage;
// - an image that really exists (the drawn Add template) still loads: non-nil, not a placeholder.
// Set DARLING_LOG_IMAGE_PLACEHOLDER to see the one-line notices. Prints PASS, or FAIL lines on stderr and
// exit status 1. No ARC.
// Build: clang -framework Cocoa appkit-catalog-placeholder-image.m
#import <Cocoa/Cocoa.h>
#import <objc/message.h>
#import <objc/runtime.h>
#include <stdio.h>

static int failures;
#define CHECK(c) do { if (!(c)) { fprintf(stderr, "FAIL line %d: %s\n", __LINE__, #c); failures++; } } while (0)

static BOOL ask(id object, const char *selector) {
	SEL sel = sel_registerName(selector);
	if (![object respondsToSelector: sel])
		return NO;
	return ((BOOL (*)(id, SEL)) objc_msgSend)(object, sel);
}

int main(void)
{
	@autoreleasepool {
		NSImage *missing = [NSImage imageWithSystemSymbolName: @"no.such.symbol.in-any-set" accessibilityDescription: nil];
		CHECK(missing != nil);
		CHECK([missing size].width > 0 && [missing size].height > 0);
		CHECK([missing respondsToSelector: sel_registerName("_isSymbolImage")]);
		CHECK(ask(missing, "_isSymbolImage"));

		SEL isIcon = sel_registerName("initWithISIcon:");
		CHECK(class_getInstanceMethod([NSImage class], isIcon) != NULL);
		NSImage *icon = ((id (*)(id, SEL, id)) objc_msgSend)([NSImage alloc], isIcon, nil);
		CHECK(icon != nil);
		CHECK([icon size].width > 0 && [icon size].height > 0);
		CHECK(ask(icon, "_isPlaceholderImage"));
		[icon release];

		NSImage *plain = [[[NSImage alloc] initWithSize: NSMakeSize(8, 8)] autorelease];
		CHECK(!ask(plain, "_isPlaceholderImage"));
		CHECK(!ask(plain, "_isSymbolImage"));

		NSImage *real = [NSImage imageNamed: NSImageNameAddTemplate];
		CHECK(real != nil);
		CHECK([real size].width > 0 && [real size].height > 0);
		CHECK(!ask(real, "_isPlaceholderImage"));
		CHECK(!ask(real, "_isSymbolImage"));
	}
	if (failures) {
		return 1;
	}
	printf("PASS\n");
	return 0;
}
