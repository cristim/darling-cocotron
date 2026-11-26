/*
 * Guest test: NSTypesetter_concrete invokes NSTextContainer's macOS 10.11+
 * lineFragmentRectForProposedRect:atIndex:writingDirection:remainingRect:,
 * enabling table column containers (ICTableColumnTextContainer) to shift row Y positions,
 * while remaining compatible with subclasses overriding the legacy sweepDirection: method.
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

@interface RowShiftingContainer : NSTextContainer
@property (nonatomic, retain) NSMutableArray *seenIndexes;
@end

@implementation RowShiftingContainer
- (id)initWithContainerSize:(NSSize)size {
    if ((self = [super initWithContainerSize:size])) {
        _seenIndexes = [[NSMutableArray alloc] init];
    }
    return self;
}
- (void)dealloc {
    [_seenIndexes release];
    [super dealloc];
}
- (NSRect)lineFragmentRectForProposedRect:(NSRect)proposedRect
                                  atIndex:(NSUInteger)characterIndex
                         writingDirection:(NSWritingDirection)baseWritingDirection
                            remainingRect:(NSRect *)remainingRect {
    [_seenIndexes addObject:[NSNumber numberWithUnsignedInteger:characterIndex]];
    NSRect r = [super lineFragmentRectForProposedRect:proposedRect
                                              atIndex:characterIndex
                                     writingDirection:baseWritingDirection
                                        remainingRect:remainingRect];
    if (characterIndex >= 5 && r.origin.y < 24.0) {
        r.origin.y = 24.0;
    }
    return r;
}
@end

@interface LegacyContainer : NSTextContainer
@property (nonatomic, assign) int legacyCalls;
@end

@implementation LegacyContainer
- (NSRect)lineFragmentRectForProposedRect:(NSRect)proposed
                            sweepDirection:(NSLineSweepDirection)sweep
                         movementDirection:(NSLineMovementDirection)movement
                             remainingRect:(NSRectPointer)remaining {
    _legacyCalls++;
    return [super lineFragmentRectForProposedRect:proposed
                                   sweepDirection:sweep
                                movementDirection:movement
                                    remainingRect:remaining];
}
@end

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];

    // 1. Subclass overriding atIndex:writingDirection:remainingRect: + multi-fragment height change
    NSMutableAttributedString *attr = [[[NSMutableAttributedString alloc] initWithString:@"row0\nrow1big"] autorelease];
    [attr addAttribute:NSFontAttributeName value:[NSFont systemFontOfSize:24.0] range:NSMakeRange(9, 3)];
    NSTextStorage *storage = [[[NSTextStorage alloc] initWithAttributedString:attr] autorelease];
    NSLayoutManager *lm = [[[NSLayoutManager alloc] init] autorelease];
    RowShiftingContainer *tc = [[[RowShiftingContainer alloc] initWithContainerSize:NSMakeSize(180, 200)] autorelease];
    [lm addTextContainer:tc];
    [storage addLayoutManager:lm];
    [lm ensureLayoutForTextContainer:tc];

    NSUInteger row1Glyph = [lm glyphIndexForCharacterAtIndex:5];
    NSRect row1Frag = [lm lineFragmentRectForGlyphAtIndex:row1Glyph effectiveRange:NULL];
    NSPoint row1Loc = [lm locationForGlyphAtIndex:row1Glyph];

    expect([tc.seenIndexes containsObject:[NSNumber numberWithUnsignedInteger:0]] &&
           [tc.seenIndexes containsObject:[NSNumber numberWithUnsignedInteger:5]],
           "atIndex: called with exact character indices 0 and 5");
    expect(fabs(row1Frag.origin.y - 24.0) < 0.1,
           "subclass row1 fragment rect moves to y=24");
    expect(row1Loc.y > 24.0,
           "row1 glyph baseline shifts down into row 1 (>= y=24)");

    // 2. Extra line fragment ("row0\n") invokes atIndex: with length == 5
    NSTextStorage *sExtra = [[[NSTextStorage alloc] initWithString:@"row0\n"] autorelease];
    NSLayoutManager *lmExtra = [[[NSLayoutManager alloc] init] autorelease];
    RowShiftingContainer *tcExtra = [[[RowShiftingContainer alloc] initWithContainerSize:NSMakeSize(180, 200)] autorelease];
    [lmExtra addTextContainer:tcExtra];
    [sExtra addLayoutManager:lmExtra];
    [lmExtra ensureLayoutForTextContainer:tcExtra];
    NSRect extraRect = [lmExtra extraLineFragmentRect];
    expect([tcExtra.seenIndexes containsObject:[NSNumber numberWithUnsignedInteger:5]] &&
           fabs(extraRect.origin.y - 24.0) < 0.1,
           "extra line fragment invokes atIndex:5 and shifts to y=24");

    // 3. Legacy subclass overriding only sweepDirection:movementDirection:remainingRect: still works
    NSTextStorage *sLegacy = [[[NSTextStorage alloc] initWithString:@"abc"] autorelease];
    NSLayoutManager *lmLegacy = [[[NSLayoutManager alloc] init] autorelease];
    LegacyContainer *tcLegacy = [[[LegacyContainer alloc] initWithContainerSize:NSMakeSize(180, 200)] autorelease];
    [lmLegacy addTextContainer:tcLegacy];
    [sLegacy addLayoutManager:lmLegacy];
    [lmLegacy ensureLayoutForTextContainer:tcLegacy];
    expect(tcLegacy.legacyCalls >= 1,
           "legacy sweepDirection: subclass is still invoked via default atIndex: bridge");

    // 4. Default NSTextContainer handles NULL remainingRect safely
    NSTextContainer *plain = [[[NSTextContainer alloc] initWithContainerSize:NSMakeSize(100, 100)] autorelease];
    NSRect res = [plain lineFragmentRectForProposedRect:NSMakeRect(0, 0, 80, 20)
                                                atIndex:0
                                       writingDirection:NSWritingDirectionLeftToRight
                                          remainingRect:NULL];
    expect(fabs(res.size.width - 80.0) < 0.1 && fabs(res.size.height - 20.0) < 0.1,
           "default NSTextContainer handles NULL remainingRect");

    [pool drain];
    fprintf(stderr, "RESULT failures=%d\n", failures);
    _exit(failures ? 1 : 0);
}
