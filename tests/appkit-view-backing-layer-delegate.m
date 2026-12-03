// Copyright (C) 2026 Cristian Magherusan-Stanciu
//
// Licensed under the MIT license, the same as the rest of this project.
//
// LOCAL EXPERIMENT (QUIRK, inference, nothing here was observed on macOS). The backing layer a view makes has the view
// as its delegate. Needs no window server. Prints PASS, or FAIL lines on stderr and exit status 1. No ARC.
// Build: clang -framework AppKit -framework QuartzCore appkit-view-backing-layer-delegate.m
#import <AppKit/AppKit.h>
#import <QuartzCore/QuartzCore.h>
#include <stdio.h>

int main(void)
{
	@autoreleasepool {
		NSView *view = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 10, 10)] autorelease];
		CALayer *layer = [view makeBackingLayer];
		if (layer == nil || [layer delegate] != view) {
			fprintf(stderr, "FAIL: the backing layer's delegate is not the view\n");
			return 1;
		}
	}
	printf("PASS\n");
	return 0;
}
