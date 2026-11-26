/*
Guest test:
1. NSTextView hosts inline NSAttachmentAttributeName views with usesTextAttachmentView == YES
   at the attachment glyph origin, falling back to non-hidden subviews' bounds when
   attachmentBoundsForAttributes: and view.frame are empty.
2. NSWorkspace openURL:nil returns NO without throwing an exception.
*/
#import <AppKit/AppKit.h>
#include <stdio.h>

static int failures;
static void expect(BOOL pass, const char *name) {
    fprintf(stderr, "%s %s\n", pass ? "PASS" : "FAIL", name);
    if (!pass) failures++;
}

@interface InlineContainerProvider : NSTextAttachmentViewProvider
@end
@implementation InlineContainerProvider
- (void)loadView {
    NSView *container = [[[NSView alloc] initWithFrame:NSZeroRect] autorelease];
    NSView *child = [[[NSView alloc] initWithFrame:NSMakeRect(10, 5, 110, 39)] autorelease];
    [container addSubview:child];
    [self setView:container];
}
@end

static BOOL gViewLoaded;
static int gBoundsCalls;
static BOOL gFirstBoundsSawLoadedView;

@interface LoadFirstProvider : NSTextAttachmentViewProvider
@end
@implementation LoadFirstProvider
- (void)loadView {
    gViewLoaded = YES;
    [self setView:[[[NSView alloc] initWithFrame:NSMakeRect(0, 0, 50, 20)] autorelease]];
}
@end

// Like Notes' table attachment, sizes itself from state its provider's loadView creates.
@interface LoadFirstAttachment : NSTextAttachment
@end
@implementation LoadFirstAttachment
- (CGRect)attachmentBoundsForAttributes:(NSDictionary *)attributes
                               location:(id<NSTextLocation>)location
                          textContainer:(NSTextContainer *)textContainer
                   proposedLineFragment:(CGRect)proposedLineFragment
                               position:(CGPoint)position {
    if (gBoundsCalls++ == 0)
        gFirstBoundsSawLoadedView = gViewLoaded;
    return CGRectMake(0, 0, 50, 20);
}
@end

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

        BOOL threw = NO;
        BOOL openedNil = YES;
        @try {
            openedNil = [[NSWorkspace sharedWorkspace] openURL:nil];
        } @catch (NSException *ex) {
            threw = YES;
        }
        expect(!threw && !openedNil, "NSWorkspace openURL:nil returns NO without throwing");

        [NSTextAttachment registerTextAttachmentViewProviderClass:[InlineContainerProvider class]
                                                      forFileType:@"com.example.inline-table"];
        NSTextAttachment *att = [[[NSTextAttachment alloc] initWithData:nil ofType:@"com.example.inline-table"] autorelease];
        [att setAllowsTextAttachmentView:YES];

        NSTextView *tv = [[[NSTextView alloc] initWithFrame:NSMakeRect(0, 0, 300, 150)] autorelease];
        NSMutableAttributedString *s = [[[NSMutableAttributedString alloc] initWithString:@"Title\n"] autorelease];
        NSUInteger attIndex = [s length];
        [s appendAttributedString:[NSAttributedString attributedStringWithAttachment:att]];
        [s appendAttributedString:[[[NSAttributedString alloc] initWithString:@"\nAfter"] autorelease]];
        [[tv textStorage] setAttributedString:s];

        NSBitmapImageRep *rep = [[[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:300 pixelsHigh:150
            bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace
            bytesPerRow:0 bitsPerPixel:0] autorelease];
        draw(tv, rep);

        NSArray *subs = [tv subviews];
        NSView *hosted = [subs count] == 1 ? [subs objectAtIndex:0] : nil;
        expect(hosted != nil && NSWidth([hosted frame]) == 120 && NSHeight([hosted frame]) == 44,
               "inline attachment view is hosted with subview-union size 120x44");
        expect(NSMinY([hosted frame]) > 10,
               "inline attachment view is positioned below the first line");
        NSLayoutManager *lm = [tv layoutManager];
        NSUInteger attGlyph = [lm glyphIndexForCharacterAtIndex:attIndex];
        NSUInteger afterGlyph = [lm glyphIndexForCharacterAtIndex:attIndex + 2];
        NSRect attLine = [lm lineFragmentRectForGlyphAtIndex:attGlyph effectiveRange:NULL];
        NSRect afterLine = [lm lineFragmentRectForGlyphAtIndex:afterGlyph effectiveRange:NULL];
        expect(NSHeight(attLine) >= 44 && NSMinY(afterLine) >= NSMinY(attLine) + 44,
                "typesetter reserves 44pt line height before following text");

        [NSTextAttachment registerTextAttachmentViewProviderClass:[LoadFirstProvider class]
                                                      forFileType:@"com.example.load-first"];
        LoadFirstAttachment *lfa = [[[LoadFirstAttachment alloc] initWithData:nil ofType:@"com.example.load-first"] autorelease];
        [lfa setAllowsTextAttachmentView:YES];
        NSTextView *tv2 = [[[NSTextView alloc] initWithFrame:NSMakeRect(0, 0, 300, 150)] autorelease];
        [[tv2 textStorage] setAttributedString:[NSAttributedString attributedStringWithAttachment:lfa]];
        draw(tv2, rep);
        expect(gBoundsCalls > 0 && gFirstBoundsSawLoadedView,
               "the provider's view is loaded before the attachment's bounds are first asked for");

        fprintf(stderr, "RESULT failures=%d\n", failures);
    }
    return failures ? 1 : 0;
}
