/*
Guest test: a list whose marker is a view-backed attachment gets that view hosted in the text view's gutter.
Notes' bulleted lists and checklists carry an NSTextList whose marker attachment (file type of the app) has an
NSTextAttachmentViewProvider; the checkbox or bullet is a view the provider makes. Cocotron's text drawing draws glyphs only, so
the marker never appeared. NSTextView now hosts one provider view per list paragraph, left of the paragraph's first line, and
drops it when the paragraph is no longer a list item. Placement in the gutter is a GUESS (rung 6).
Deletion probe: remove the -_darlingCheckListMarkerViews call in drawRect: and the subview checks report FAIL.
*/
#import <AppKit/AppKit.h>
#include <stdio.h>

static int failures;
static void expect(BOOL pass, const char *name) {
    fprintf(stderr, "%s %s\n", pass ? "PASS" : "FAIL", name);
    if (!pass) failures++;
}

@interface MarkerProvider : NSTextAttachmentViewProvider
@end
@implementation MarkerProvider
- (void)loadView { [self setView:[[[NSView alloc] initWithFrame:NSMakeRect(0, 0, 12, 12)] autorelease]]; }
@end

static NSButton *sharedMarkerView;

@interface SharedMarkerProvider : NSTextAttachmentViewProvider
@end
@implementation SharedMarkerProvider
- (void)loadView {
    if (sharedMarkerView == nil) {
        sharedMarkerView = [[NSButton alloc] initWithFrame:NSMakeRect(0, 0, 12, 12)];
        [sharedMarkerView setTarget:self];
    }
    [self setView:sharedMarkerView];
}
@end

// An attachment that says it uses a view although no provider is registered for it (Notes' bullet attachment does).
@interface ViewlessAttachment : NSTextAttachment
@end
@implementation ViewlessAttachment
- (BOOL)usesTextAttachmentView { return YES; }
@end

@interface NSTextView (TestHooks)
- (BOOL)_darlingListMarkerHasNoViewForAttachment:(id)attachment;
@end

@interface NSTextList (TestMarker)
- (void)setMarkerTextAttachment:(id)attachment;
@end

static NSAttributedString *listParagraph(NSString *text, NSTextAttachment *markerAttachment) {
    NSMutableParagraphStyle *style = [[[NSMutableParagraphStyle alloc] init] autorelease];
    if (markerAttachment != nil) {
        NSTextList *list = [[[NSTextList alloc] initWithMarkerFormat:@"￼" options:0] autorelease];
        [list setMarkerTextAttachment:markerAttachment];
        [style setTextLists:@[list]];
    }
    return [[[NSAttributedString alloc] initWithString:text
        attributes:@{NSFontAttributeName: [NSFont systemFontOfSize:13], NSParagraphStyleAttributeName: style}] autorelease];
}

// Drawing schedules the marker views for the next run loop turn, so the helper spins the loop once.
static void draw(NSTextView *view, NSBitmapImageRep *rep) {
    [NSGraphicsContext saveGraphicsState];
    [NSGraphicsContext setCurrentContext:[NSGraphicsContext graphicsContextWithBitmapImageRep:rep]];
    [view drawRect:[view bounds]];
    [NSGraphicsContext restoreGraphicsState];
    [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.1]];
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        [NSTextAttachment registerTextAttachmentViewProviderClass:[MarkerProvider class] forFileType:@"com.example.marker"];
        NSTextAttachment *marker = [[[NSTextAttachment alloc] initWithData:nil ofType:@"com.example.marker"] autorelease];
        [marker setAllowsTextAttachmentView:YES];

        NSTextView *view = [[NSTextView alloc] initWithFrame:NSMakeRect(0, 0, 300, 100)];
        NSMutableAttributedString *text = [[[NSMutableAttributedString alloc] init] autorelease];
        [text appendAttributedString:listParagraph(@"plain\n", nil)];
        [text appendAttributedString:listParagraph(@"item one\n", marker)];
        [text appendAttributedString:listParagraph(@"item two\n", marker)];
        [[view textStorage] setAttributedString:text];

        NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:300 pixelsHigh:100 bitsPerSample:8
            samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
        draw(view, rep);
        NSArray *subviews = [view subviews];
        expect([subviews count] == 2, "each list paragraph gets one marker view, the plain paragraph none");
        NSView *first = [subviews count] > 0 ? [subviews objectAtIndex:0] : nil;
        expect(first != nil && NSMaxX([first frame]) <= 27 && NSWidth([first frame]) == 12, "the marker view keeps its size and sits in the gutter, left of the text (text starts 5 + 22 points in)");
        NSView *second = [subviews count] > 1 ? [subviews objectAtIndex:1] : nil;
        expect(first != nil && second != nil && NSMinY([second frame]) > NSMinY([first frame]), "the second item's marker is lower than the first's");

        draw(view, rep);
        expect([[view subviews] count] == 2 && [[view subviews] objectAtIndex:0] == first, "drawing again keeps the same views");

        // An edit above the lists moves the views, it does not remake them (they are keyed by their attachment, not by a position).
        CGFloat firstY = NSMinY([first frame]);
        [[view textStorage] replaceCharactersInRange:NSMakeRange(0, 0) withString:@"new line above\n"];
        draw(view, rep);
        expect([[view subviews] count] == 2 && [[view subviews] containsObject:first] && [[view subviews] containsObject:second],
               "an edit above the lists keeps the same two views");
        expect(NSMinY([first frame]) > firstY, "and moves them down with their paragraphs");

        [[view textStorage] setAttributedString:listParagraph(@"plain only\n", nil)];
        draw(view, rep);
        expect([[view subviews] count] == 0, "markers are removed when the paragraphs stop being list items");

        // No provider for the marker's type: no view, and the layout draws a bullet in the gutter instead.
        NSTextAttachment *viewless = [[[ViewlessAttachment alloc] init] autorelease];
        [[view textStorage] setAttributedString:listParagraph(@"item\n", viewless)];
        draw(view, rep);
        expect([[view subviews] count] == 0 && [view _darlingListMarkerHasNoViewForAttachment:viewless], "a marker with no view is recorded as viewless");
        NSBitmapImageRep *fresh = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:300 pixelsHigh:100 bitsPerSample:8
            samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
        draw(view, fresh);
        int ink = 0;
        for (int y = 0; y < 100; y++)
            for (int x = 0; x < 27; x++) // the text starts at 5 + 22
                if ([fresh bitmapData][y * [fresh bytesPerRow] + x * 4 + 3] > 64) ink++;
        expect(ink > 0, "the viewless marker is drawn as a bullet in the gutter");

        // Replacing the marker attachment with a new instance whose provider reuses the same NSView keeps it hosted.
        [NSTextAttachment registerTextAttachmentViewProviderClass:[SharedMarkerProvider class] forFileType:@"com.example.shared"];
        NSTextAttachment *sharedA = [[[NSTextAttachment alloc] initWithData:nil ofType:@"com.example.shared"] autorelease];
        [sharedA setAllowsTextAttachmentView:YES];
        NSTextAttachment *sharedB = [[[NSTextAttachment alloc] initWithData:nil ofType:@"com.example.shared"] autorelease];
        [sharedB setAllowsTextAttachmentView:YES];
        [[view textStorage] setAttributedString:listParagraph(@"shared\n", sharedA)];
        draw(view, rep);
        id initialTarget = [sharedMarkerView target];
        expect([[view subviews] count] == 1 && [[view subviews] objectAtIndex:0] == sharedMarkerView && initialTarget != nil,
               "initial shared marker attachment hosts shared view with provider target");
        [[view textStorage] setAttributedString:listParagraph(@"shared\n", sharedB)];
        draw(view, rep);
        expect([[view subviews] count] == 1 && [[view subviews] objectAtIndex:0] == sharedMarkerView &&
               [sharedMarkerView target] != initialTarget && [(id)[sharedMarkerView target] textAttachment] == sharedB,
               "replacing marker attachment keeps reused view hosted and updates target to live provider");

        fprintf(stderr, "RESULT failures=%d\n", failures);
    }
    return failures ? 1 : 0;
}
