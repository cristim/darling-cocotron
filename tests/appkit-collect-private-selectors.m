// Copyright (C) 2026 Cristian Magherusan-Stanciu
//
// Licensed under the MIT license, the same as the rest of this project.
//
// Diagnostic aid, off by default (QUIRK, local use): with DARLING_COLLECT_PRIVATE_SELECTORS=<file> an NSResponder
// or NSAppearance answers any unimplemented selector with the NSInteger 0 and lists
// "class<TAB>selector<TAB>count" in the file. Checked, by running this program as a child in each mode:
// - on: a made-up private selector returns 0 twice, a made-up public selector returns 0 once, and an NSAppearance
//   answers a made-up selector with 0; the file holds one line each, "class selector kind chain contentView count";
// - off (variable unset): the made-up private and public selectors, and the NSAppearance one, raise
//   NSInvalidArgumentException.
// Needs no window server. Prints PASS, or FAIL lines on stderr and exit status 1. No ARC.
// Build: clang -framework AppKit appkit-collect-private-selectors.m
#import <AppKit/AppKit.h>
#import <objc/message.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static int failures;
#define CHECK(c) do { if (!(c)) { fprintf(stderr, "FAIL line %d: %s\n", __LINE__, #c); failures++; } } while (0)

static BOOL raises(id object, const char *selector) {
	@try {
		((NSInteger (*)(id, SEL)) objc_msgSend)(object, sel_registerName(selector));
	} @catch (NSException *e) {
		return [[e name] isEqualToString: NSInvalidArgumentException];
	}
	return NO;
}

int main(int argc, char **argv)
{
	if (argc >= 2) {
		@autoreleasepool {
			NSResponder *responder = [[NSResponder new] autorelease];
			BOOL on = strcmp(argv[1], "on") == 0;
			if (on) {
				SEL sel = sel_registerName("_darlingMadeUpPrivateSelector");
				CHECK(((NSInteger (*)(id, SEL)) objc_msgSend)(responder, sel) == 0);
				CHECK(((NSInteger (*)(id, SEL)) objc_msgSend)(responder, sel) == 0);
				CHECK(((NSInteger (*)(id, SEL)) objc_msgSend)(responder, sel_registerName("darlingMadeUpPublicSelector")) == 0);
				id appearance = [NSAppearance appearanceNamed: NSAppearanceNameAqua];
				CHECK(((NSInteger (*)(id, SEL)) objc_msgSend)(appearance, sel_registerName("darlingMadeUpAppearanceSelector")) == 0);
				// an image instance, a class method of NSImage, and a name that looks typed (a size)
				CHECK(((NSInteger (*)(id, SEL)) objc_msgSend)([[[NSImage alloc] init] autorelease], sel_registerName("_darlingMadeUpImageSelector")) == 0);
				CHECK(((NSInteger (*)(id, SEL)) objc_msgSend)([NSImage class], sel_registerName("_darlingMadeUpImageClassSelector")) == 0);
				CHECK(((NSInteger (*)(id, SEL)) objc_msgSend)(responder, sel_registerName("_darlingMadeUpSize")) == 0);
			} else {
				CHECK(raises(responder, "_darlingMadeUpPrivateSelector"));
				CHECK(raises(responder, "darlingMadeUpPublicSelector"));
				CHECK(raises([NSAppearance appearanceNamed: NSAppearanceNameAqua], "darlingMadeUpAppearanceSelector"));
			}
		}
		return failures ? 1 : 0;
	}
	char command[1024];
	const char *file = "/tmp/darling-collect-private-selectors-test.txt";
	remove(file);
	snprintf(command, sizeof command, "DARLING_COLLECT_PRIVATE_SELECTORS=%s %s on 2>&1", file, argv[0]);
	CHECK(system(command) == 0);
	snprintf(command, sizeof command, "env -u DARLING_COLLECT_PRIVATE_SELECTORS %s off 2>&1", argv[0]);
	CHECK(system(command) == 0);
	@autoreleasepool {
		NSString *text = [NSString stringWithContentsOfFile: [NSString stringWithUTF8String: file] encoding: NSUTF8StringEncoding error: NULL];
		NSString *none = @"contentView=N,setContentView:=N";
		NSString *expected = [NSString stringWithFormat:
				@"+NSImage\t_darlingMadeUpImageClassSelector\tprivate\tNSImage>NSObject\t%@\t1\n"
				@"NSAppearance\tdarlingMadeUpAppearanceSelector\tpublic\tNSAppearance>NSObject\t%@\t1\n"
				@"NSImage\t_darlingMadeUpImageSelector\tprivate\tNSImage>NSObject\t%@\t1\n"
				@"NSResponder\t_darlingMadeUpPrivateSelector\tprivate\tNSResponder>NSObject\t%@\t2\n"
				@"NSResponder\t_darlingMadeUpSize\tprivate NEEDS-TYPED\tNSResponder>NSObject\t%@\t1\n"
				@"NSResponder\tdarlingMadeUpPublicSelector\tpublic\tNSResponder>NSObject\t%@\t1\n",
				none, none, none, none, none, none];
		CHECK([text isEqualToString: expected]);
	}
	remove(file);
	if (failures)
		return 1;
	printf("PASS\n");
	return 0;
}
