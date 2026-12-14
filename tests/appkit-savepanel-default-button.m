// Copyright (C) 2026 Lubos Dolezel
//
// The action button of an open or save panel is the panel's default button (documented AppKit behaviour: the panel's
// button titled with the prompt is the default button, drawn as such), so Return activates it when it is enabled.
// Cases: the default button cell is the action button's cell with the key equivalent Return, also after -setPrompt:;
// Return in a running open panel with a file selected returns NSModalResponseOK with that file; the same for a save
// panel with a name typed.
#import <Cocoa/Cocoa.h>
#include <stdio.h>
#include <stdlib.h>

static int gFailures;
#define CHECK(cond, ...) \
	do { \
		if (!(cond)) { \
			gFailures++; \
			printf("FAIL %s:%d %s: ", __FILE__, __LINE__, #cond); \
			printf(__VA_ARGS__); \
			printf("\n"); \
		} \
	} while (0)

static void collect(NSView* v, Class c, NSMutableArray* out)
{
	if ([v isKindOfClass:c])
		[out addObject:v];
	for (NSView* s in [v subviews])
		collect(s, c, out);
}

static NSButton* buttonWithTitle(NSWindow* w, NSString* title)
{
	NSMutableArray* all = [NSMutableArray array];
	collect([[w contentView] superview] ?: [w contentView], [NSButton class], all);
	for (NSButton* b in all)
		if ([[b title] isEqualToString:title])
			return b;
	return nil;
}

static NSOutlineView* listOf(NSWindow* w)
{
	NSMutableArray* all = [NSMutableArray array];
	collect([w contentView], [NSOutlineView class], all);
	return [all firstObject];
}

static NSEvent* returnKey(NSWindow* w)
{
	return [NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint modifierFlags:0 timestamp:0 windowNumber:[w windowNumber] context:nil characters:@"\r" charactersIgnoringModifiers:@"\r" isARepeat:NO keyCode:36];
}

@interface H : NSObject
{
@public
	NSSavePanel* panel;
	BOOL selectFirstRow;
}
- (void)select:(id)s;
- (void)press:(id)s;
- (void)abort:(id)s;
@end
@implementation H
- (void)select:(id)s
{
	if (selectFirstRow) {
		NSOutlineView* list = listOf(panel);
		[list selectRowIndexes:[NSIndexSet indexSetWithIndex:0] byExtendingSelection:NO];
		[panel makeFirstResponder:list];
	}
}
- (void)press:(id)s { [NSApp postEvent:returnKey(panel) atStart:NO]; }
- (void)abort:(id)s { [NSApp abortModal]; }
@end

static NSString* realPath(NSString* p)
{
	char buf[4096];
	return realpath([p fileSystemRepresentation], buf) ? [NSString stringWithUTF8String:buf] : p;
}

// Runs the panel modally, selects the first row (open) and posts Return.
static NSModalResponse runWithReturn(NSSavePanel* panel, BOOL select)
{
	H* h = [H new];
	h->panel = panel;
	h->selectFirstRow = select;
	NSArray* modes = @[ NSModalPanelRunLoopMode, NSDefaultRunLoopMode ];
	[h performSelector:@selector(select:) withObject:nil afterDelay:0.4 inModes:modes];
	[h performSelector:@selector(press:) withObject:nil afterDelay:0.8 inModes:modes];
	[h performSelector:@selector(abort:) withObject:nil afterDelay:3.0 inModes:modes];
	NSModalResponse r = [panel runModal];
	[NSObject cancelPreviousPerformRequestsWithTarget:h];
	[h release];
	return r;
}

int main(void)
{
	@autoreleasepool {
		[NSApplication sharedApplication];
		[NSApp setActivationPolicy:NSApplicationActivationPolicyRegular];
		NSFileManager* fm = [NSFileManager defaultManager];
		NSString* dir = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"savepanel-default-%d", getpid()]];
		[fm createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:NULL];
		NSString* file = [dir stringByAppendingPathComponent:@"alpha.txt"];
		[@"x" writeToFile:file atomically:NO encoding:NSUTF8StringEncoding error:NULL];

		// 1. The default button cell is the action button's cell, with the key equivalent Return, for both panels and
		// after the prompt changes.
		NSOpenPanel* open = [NSOpenPanel openPanel];
		NSButton* ok = buttonWithTitle(open, @"Open");
		CHECK(ok != nil, "open panel has an Open button");
		CHECK([open defaultButtonCell] != nil && [open defaultButtonCell] == [ok cell], "open panel default button cell is the Open button's");
		CHECK([[ok keyEquivalent] isEqualToString:@"\r"], "Open key equivalent %s", [[ok keyEquivalent] UTF8String]);

		NSSavePanel* save = [NSSavePanel savePanel];
		NSButton* saveOk = buttonWithTitle(save, @"Save");
		CHECK(saveOk != nil, "save panel has a Save button");
		CHECK([save defaultButtonCell] != nil && [save defaultButtonCell] == [saveOk cell], "save panel default button cell is the Save button's");
		CHECK([[saveOk keyEquivalent] isEqualToString:@"\r"], "Save key equivalent");

		// The title follows the prompt when the panel is shown; the button stays the default.
		NSOpenPanel* chooser = [NSOpenPanel openPanel];
		[chooser setPrompt:@"Choose"];
		[chooser setDirectoryURL:[NSURL fileURLWithPath:dir]];
		H* h = [H new];
		h->panel = chooser;
		[h performSelector:@selector(abort:) withObject:nil afterDelay:0.5 inModes:@[ NSModalPanelRunLoopMode, NSDefaultRunLoopMode ]];
		[chooser runModal];
		NSButton* choose = buttonWithTitle(chooser, @"Choose");
		CHECK(choose != nil && [chooser defaultButtonCell] == [choose cell], "default button follows the prompt");
		[h release];

		// 2. Return in a running open panel with the file selected.
		NSOpenPanel* p = [NSOpenPanel openPanel];
		[p setDirectoryURL:[NSURL fileURLWithPath:dir]];
		NSModalResponse r = runWithReturn(p, YES);
		CHECK(r == NSModalResponseOK, "open panel Return returned %ld", (long)r);
		CHECK([[p URLs] count] == 1 && [realPath([[[p URLs] firstObject] path]) isEqualToString:realPath(file)], "open panel URLs %s", [[[p URLs] description] UTF8String]);

		// 3. Return in a save panel with a name typed.
		NSSavePanel* s = [NSSavePanel savePanel];
		[s setDirectoryURL:[NSURL fileURLWithPath:dir]];
		[s setNameFieldStringValue:@"new.txt"];
		r = runWithReturn(s, NO);
		CHECK(r == NSModalResponseOK, "save panel Return returned %ld", (long)r);
		CHECK([[[s URL] lastPathComponent] isEqualToString:@"new.txt"] && [realPath([[[s URL] path] stringByDeletingLastPathComponent]) isEqualToString:realPath(dir)], "save panel URL %s", [[[s URL] description] UTF8String]);

		[fm removeItemAtPath:dir error:NULL];
	}
	printf("%s\n", gFailures ? "FAIL" : "PASS");
	fflush(stdout);
	return gFailures ? 1 : 0;
}
