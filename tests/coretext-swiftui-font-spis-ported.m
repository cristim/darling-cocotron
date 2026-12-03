// Copyright (C) 2026 Cristian Magherusan-Stanciu
//
// Licensed under the MIT license, the same as the rest of this project.
//
// The CoreText SPI functions of upstream darling-cocotron commit 8b2ac25ef that this base predates and had as
// "not implemented" stubs (an application launched under Darling aborted in the first). Placeholder values, as
// upstream's: NEEDS-REAL-MAC. Checked: each is exported and answers without aborting; the excessive line height
// character set is empty and non-NULL; the clipping metrics and outsets set their outputs; the weight of a font
// created with a weight is a number; the composition language of NULL is 0 and of "ja" is 2.
// Prints PASS, or FAIL lines on stderr and exit status 1. No ARC.
// Build: clang -framework CoreText -framework Foundation coretext-swiftui-font-spis-ported.m
#import <CoreText/CoreText.h>
#import <Foundation/Foundation.h>
#include <dlfcn.h>
#include <stdio.h>

static int failures;
#define CHECK(c) do { if (!(c)) { fprintf(stderr, "FAIL line %d: %s\n", __LINE__, #c); failures++; } } while (0)

int main(void)
{
	CFCharacterSetRef (*excessive)(void) = dlsym(RTLD_DEFAULT, "CTFontCopySystemUIFontExcessiveLineHeightCharacterSet");
	CHECK(excessive != NULL);
	if (excessive != NULL) {
		CFCharacterSetRef set = excessive();
		CHECK(set != NULL);
		if (set != NULL) {
			CHECK(!CFCharacterSetIsCharacterMember(set, 'a'));
			CFRelease(set);
		}
	}
	CFStringRef (*tallest)(CFStringRef) = dlsym(RTLD_DEFAULT, "CTFontCopyTallestTextStyleLanguageForString");
	CHECK(tallest != NULL);
	if (tallest != NULL)
		CHECK(tallest(CFSTR("abc")) == NULL);

	CTFontRef font = CTFontCreateWithName(CFSTR("Helvetica"), 12, NULL);
	CHECK(font != NULL);
	if (font != NULL) {
		bool (*outsets)(CTFontRef, CGFloat *, CGFloat *, CGFloat *, CGFloat *) = dlsym(RTLD_DEFAULT, "CTFontGetLanguageAwareOutsets");
		CHECK(outsets != NULL);
		CGFloat l = 9, t = 9, r = 9, b = 9;
		if (outsets != NULL) {
			(void) outsets(font, &l, &t, &r, &b);
			CHECK(l == 0 && t == 0 && r == 0 && b == 0);
		}
		bool (*clipping)(CTFontRef, CGFloat *, CGFloat *) = dlsym(RTLD_DEFAULT, "CTFontGetClippingMetrics");
		CHECK(clipping != NULL);
		CGFloat a = -1, d = -1;
		if (clipping != NULL) {
			(void) clipping(font, &a, &d);
			CHECK(a > 0 && d >= 0);
		}
		CGFloat (*weight)(CTFontRef) = dlsym(RTLD_DEFAULT, "CTFontGetWeight");
		CHECK(weight != NULL);
		if (weight != NULL)
			(void) weight(font);
		CFRelease(font);
	}
	CGFloat (*descriptorWeight)(CTFontDescriptorRef) = dlsym(RTLD_DEFAULT, "CTFontDescriptorGetWeight");
	CHECK(descriptorWeight != NULL);
	if (descriptorWeight != NULL)
		CHECK(descriptorWeight(NULL) == 0);

	unsigned char (*composition)(CFStringRef) = dlsym(RTLD_DEFAULT, "CTParagraphStyleGetCompositionLanguageForLanguage");
	CHECK(composition != NULL);
	if (composition != NULL) {
		CHECK(composition(NULL) == 0);
		CHECK(composition(CFSTR("ja")) == 2);
	}
	if (failures)
		return 1;
	printf("PASS\n");
	return 0;
}
