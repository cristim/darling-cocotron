/*
 * Guest test: NSTypesetter_concrete invokes willSetLineFragmentRect:forGlyphRange:usedRect:baselineOffset:
 * and NSLayoutManagerDelegate layoutManager:shouldSetLineFragmentRect:lineFragmentUsedRect:baselineOffset:inTextContainer:forGlyphRange:,
 * updating glyph locations and subsequent line Y positions when the fragment origin/height is shifted,
 * and ignoring delegate mutations when the delegate returns NO.
 */
#import <AppKit/AppKit.h>
#include <math.h>
#include <stdio.h>
#include <unistd.h>

static int failures;
static void expect(BOOL pass, const char *name) {
    fprintf(stderr, "%s %s\n", pass ? "PASS" : "FAIL", name);
    if (!pass) failures++;
}

@interface ShiftingLMDelegate : NSObject <NSLayoutManagerDelegate>
@property (nonatomic, assign) int calls;
@property (nonatomic, assign) BOOL allowShift;
@end

@implementation ShiftingLMDelegate
- (BOOL)layoutManager:(NSLayoutManager *)layoutManager
        shouldSetLineFragmentRect:(NSRect *)lineFragmentRect
             lineFragmentUsedRect:(NSRect *)lineFragmentUsedRect
                   baselineOffset:(CGFloat *)baselineOffset
                  inTextContainer:(NSTextContainer *)textContainer
                    forGlyphRange:(NSRange)glyphRange {
    _calls++;
    if (glyphRange.location == 5) { // row1
        lineFragmentRect->origin.y = 40.0;
        lineFragmentUsedRect->origin.y = 40.0;
        lineFragmentRect->size.height = 30.0;
        *baselineOffset = 22.0;
        return _allowShift;
    }
    return NO;
}
@end

@interface HookedTypesetter : NSTypesetter
@property (nonatomic, assign) int calls;
@end
@implementation HookedTypesetter
- (void)willSetLineFragmentRect:(NSRect *)fragmentRect
                  forGlyphRange:(NSRange)glyphRange
                       usedRect:(NSRect *)usedRect
                 baselineOffset:(CGFloat *)baselineOffset {
    _calls++;
    if (glyphRange.location > 0) {
        fragmentRect->origin.y += 10.0;
        usedRect->origin.y += 10.0;
    }
}
@end

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];

    // 1. Delegate returns YES on row1: shifts row1 to y=40, height=30, baselineOffset=22, and pushes row2 >= 70
    NSTextStorage *storage = [[[NSTextStorage alloc] initWithString:@"row0\nrow1\nrow2"] autorelease];
    NSLayoutManager *lm = [[[NSLayoutManager alloc] init] autorelease];
    ShiftingLMDelegate *del = [[[ShiftingLMDelegate alloc] init] autorelease];
    del.allowShift = YES;
    [lm setDelegate:del];
    NSTextContainer *tc = [[[NSTextContainer alloc] initWithContainerSize:NSMakeSize(200, 300)] autorelease];
    [lm addTextContainer:tc];
    [storage addLayoutManager:lm];

    [lm ensureLayoutForTextContainer:tc];

    NSUInteger row1Glyph = [lm glyphIndexForCharacterAtIndex:5];
    NSUInteger row2Glyph = [lm glyphIndexForCharacterAtIndex:10];
    NSRect row1Frag = [lm lineFragmentRectForGlyphAtIndex:row1Glyph effectiveRange:NULL];
    NSRect row2Frag = [lm lineFragmentRectForGlyphAtIndex:row2Glyph effectiveRange:NULL];
    NSPoint row1Loc = [lm locationForGlyphAtIndex:row1Glyph];

    expect(del.calls == 3, "NSLayoutManagerDelegate shouldSetLineFragmentRect called once per line (3 lines)");
    expect(fabs(row1Frag.origin.y - 40.0) < 0.1 && fabs(row1Frag.size.height - 30.0) < 0.1,
           "delegate-shifted row1 fragment rect moves to y=40 height=30");
    expect(fabs(row1Loc.y - 62.0) < 0.1,
           "row1 glyph baseline uses delegate baselineOffset (40 + 22 = 62)");
    expect(row2Frag.origin.y >= 70.0 - 0.1,
           "row2 advances past shifted row1 bottom (40 + 30 = 70)");

    // 2. Delegate returns NO: mutations to rect/baselineOffset must not take effect
    del.allowShift = NO;
    del.calls = 0;
    [lm invalidateLayoutForCharacterRange:NSMakeRange(0, [storage length]) actualCharacterRange:NULL];
    [lm ensureLayoutForTextContainer:tc];
    NSRect row1Unshifted = [lm lineFragmentRectForGlyphAtIndex:row1Glyph effectiveRange:NULL];
    expect(del.calls == 3 && row1Unshifted.origin.y < 40.0,
           "delegate returning NO discards rect and baselineOffset mutations");

    // 3. Empty/newline middle line + NSTypesetter subclass willSetLineFragmentRect:
    NSTextStorage *s2 = [[[NSTextStorage alloc] initWithString:@"a\n\nb"] autorelease];
    NSLayoutManager *lm2 = [[[NSLayoutManager alloc] init] autorelease];
    HookedTypesetter *ts = [[[HookedTypesetter alloc] init] autorelease];
    [lm2 setTypesetter:ts];
    NSTextContainer *tc2 = [[[NSTextContainer alloc] initWithContainerSize:NSMakeSize(200, 300)] autorelease];
    [lm2 addTextContainer:tc2];
    [s2 addLayoutManager:lm2];
    [lm2 ensureLayoutForTextContainer:tc2];
    NSRect bFrag = [lm2 lineFragmentRectForGlyphAtIndex:[lm2 glyphIndexForCharacterAtIndex:3] effectiveRange:NULL];
    expect(ts.calls >= 3 && bFrag.origin.y > 20.0,
           "NSTypesetter subclass willSetLineFragmentRect: shifts lines including after empty newline");

    [pool drain];
    fprintf(stderr, "RESULT failures=%d\n", failures);
    _exit(failures ? 1 : 0);
}
