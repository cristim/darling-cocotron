// Copyright (C) 2026 Cristian Magherusan-Stanciu
//
// Licensed under the MIT license, the same as the rest of this project.
//
// +[NSTextField wrappingLabelWithString:] and +[NSTextField textFieldWithString:] (public API, macOS 10.12) were
// missing; Xcode launched under Darling aborted on the first. Ported from upstream darling-cocotron, which this base
// predates. Checked: the wrapping label wraps by words, is selectable and not editable; the text field is editable and
// bezeled; both hold the string and answer a subclass instance for a subclass receiver.
// Needs no window server. Prints PASS, or FAIL lines on stderr and exit status 1. No ARC.
// Build: clang -framework AppKit appkit-text-field-convenience-constructors.m
#import <AppKit/AppKit.h>
#import <objc/message.h>
#include <stdio.h>

static int failures;
#define CHECK(c) do { if (!(c)) { fprintf(stderr, "FAIL line %d: %s\n", __LINE__, #c); failures++; } } while (0)

@interface SubField : NSTextField
@end
@implementation SubField
@end

int main(void)
{
	@autoreleasepool {
		SEL wrapping = sel_registerName("wrappingLabelWithString:"), plain = sel_registerName("textFieldWithString:");
		CHECK([NSTextField respondsToSelector: wrapping] && [NSTextField respondsToSelector: plain]);
		if (failures)
			return 1;
		NSTextField *label = ((id (*)(id, SEL, id)) objc_msgSend)([NSTextField class], wrapping, @"one two three");
		CHECK(label != nil && [[label stringValue] isEqualToString: @"one two three"]);
		CHECK([label lineBreakMode] == NSLineBreakByWordWrapping && [label isSelectable] && ![label isEditable]);
		NSTextField *field = ((id (*)(id, SEL, id)) objc_msgSend)([NSTextField class], plain, @"abc");
		CHECK([[field stringValue] isEqualToString: @"abc"] && [field isEditable] && [field isBezeled]);
		id sub = ((id (*)(id, SEL, id)) objc_msgSend)([SubField class], wrapping, @"x");
		CHECK([sub isKindOfClass: [SubField class]]);
	}
	if (failures)
		return 1;
	printf("PASS\n");
	return 0;
}
