/*
Guest test:
1. NSTextContainer -size and -setSize: mirror containerSize and notify layoutManager.
2. Layer-backed NSView renders layer.backgroundColor, layer.borderColor/borderWidth,
   and standalone CALayer sublayers during CPU displayRectIgnoringOpacity:.
*/
#import <AppKit/AppKit.h>
#include <stdio.h>

static int failures;
static void expect(BOOL pass, const char *name) {
    fprintf(stderr, "%s %s\n", pass ? "PASS" : "FAIL", name);
    if (!pass) failures++;
}

@interface CATransaction : NSObject
+ (void)begin;
+ (void)commit;
+ (void (^)(void))completionBlock;
+ (void)setCompletionBlock:(void (^)(void))value;
@end

// NSPopoverFrame is private to AppKit; this declares only what the test calls (contentInset's and anchorEdge's types are GUESSes).
@interface NSPopoverFrame : NSView
@property BOOL usesLayerMasking;
@property NSEdgeInsets contentInset;
@property NSRectEdge anchorEdge;
@end

@interface RecordingLayoutManager : NSLayoutManager
@property BOOL sawGeometryChange;
@property BOOL sawSoftInvalidate;
@end
@implementation RecordingLayoutManager
- (void)textContainerChangedGeometry:(NSTextContainer *)container {
    self.sawGeometryChange = YES;
    [super textContainerChangedGeometry:container];
}
- (void)invalidateLayoutForCharacterRange:(NSRange)charRange isSoft:(BOOL)isSoft actualCharacterRange:(NSRangePointer)actualCharRange {
    self.sawSoftInvalidate = !isSoft;
    [super invalidateLayoutForCharacterRange:charRange isSoft:isSoft actualCharacterRange:actualCharRange];
}
@end

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];

        NSTextContainer *tc = [[[NSTextContainer alloc] initWithSize:NSMakeSize(120, 40)] autorelease];
        expect(NSEqualSizes([tc size], NSMakeSize(120, 40)), "NSTextContainer size returns initial size");
        RecordingLayoutManager *lm = [[[RecordingLayoutManager alloc] init] autorelease];
        [lm addTextContainer:tc];
        [tc setSize:NSMakeSize(200, 80)];
        expect(NSEqualSizes([tc size], NSMakeSize(200, 80)) && NSEqualSizes([tc containerSize], NSMakeSize(200, 80)) && lm.sawGeometryChange,
               "NSTextContainer setSize: updates size and notifies layoutManager");
        NSRange actual = NSMakeRange(NSNotFound, 0);
        [lm invalidateLayoutForCharacterRange:NSMakeRange(1, 3) actualCharacterRange:&actual];
        [lm invalidateLayoutForCharacterRange:NSMakeRange(0, 1) actualCharacterRange:NULL];
        expect(lm.sawSoftInvalidate && NSEqualRanges(actual, NSMakeRange(1, 3)),
               "NSLayoutManager invalidateLayoutForCharacterRange:actualCharacterRange: delegates to isSoft:NO and sets actualCharacterRange");

        NSView *host = [[[NSView alloc] initWithFrame:NSMakeRect(0, 0, 40, 40)] autorelease];
        [host setWantsLayer:YES];
        [[host layer] setBackgroundColor:[[NSColor colorWithDeviceRed:1 green:0 blue:0 alpha:1] CGColor]];
        [[host layer] setBorderColor:[[NSColor colorWithDeviceRed:0 green:0 blue:1 alpha:1] CGColor]];
        [[host layer] setBorderWidth:2.0];
        CALayer *sub = [NSClassFromString(@"CALayer") layer];
        [sub setFrame:CGRectMake(10, 10, 20, 20)];
        [sub setBackgroundColor:[[NSColor colorWithDeviceRed:0 green:1 blue:0 alpha:1] CGColor]];
        [[host layer] addSublayer:sub];

        NSView *child = [[[NSView alloc] initWithFrame:NSMakeRect(24, 24, 10, 10)] autorelease];
        [child setWantsLayer:YES];
        [[child layer] setBackgroundColor:[[NSColor colorWithDeviceRed:1 green:1 blue:0 alpha:1] CGColor]];
        [host addSubview:child];

        NSBitmapImageRep *rep = [host bitmapImageRepForCachingDisplayInRect:[host bounds]];
        [host cacheDisplayInRect:[host bounds] toBitmapImageRep:rep];

        unsigned char *px = [rep bitmapData];
        NSInteger bpr = [rep bytesPerRow];
        unsigned char *border = px + 0 * bpr + 0 * 4;
        unsigned char *corner = px + 5 * bpr + 5 * 4;
        unsigned char *center = px + 20 * bpr + 20 * 4;
        unsigned char *childPx = px + (40 - 29) * bpr + 29 * 4;
        expect(px != NULL && border[2] > 200 && border[0] < 20,
               "layer-backed NSView draws layer.borderColor/borderWidth in CPU context");
        expect(px != NULL && corner[0] > 200 && corner[1] < 20,
               "layer-backed NSView draws layer.backgroundColor in CPU context");
        expect(px != NULL && center[1] > 200 && center[0] < 20,
               "layer-backed NSView draws standalone CALayer sublayer in CPU context");
        expect(px != NULL && childPx[0] > 200 && childPx[1] > 200 && childPx[2] < 20,
               "cacheDisplayInRect: positions layer-backed subview at its frame origin");

        NSBitmapImageRep *subRep = [host bitmapImageRepForCachingDisplayInRect:NSMakeRect(24, 24, 10, 10)];
        [host cacheDisplayInRect:NSMakeRect(24, 24, 10, 10) toBitmapImageRep:subRep];
        unsigned char *spx = [subRep bitmapData] + 5 * [subRep bytesPerRow] + 5 * 4;
        expect(spx != NULL && spx[0] > 200 && spx[1] > 200 && spx[2] < 20,
               "cacheDisplayInRect: translates non-zero rect.origin into bitmap");

        __block BOOL ranCompletion = NO;
        [NSClassFromString(@"CATransaction") begin];
        [NSClassFromString(@"CATransaction") setCompletionBlock:^{ ranCompletion = YES; }];
        expect([NSClassFromString(@"CATransaction") completionBlock] != nil && !ranCompletion,
               "CATransaction completionBlock stored before commit");
        [NSClassFromString(@"CATransaction") commit];
        expect(ranCompletion, "CATransaction commit invokes completionBlock");
        expect([[NSRunningApplication currentApplication] activationPolicy] == NSApplicationActivationPolicyRegular,
               "NSRunningApplication currentApplication returns NSApp activationPolicy");
        Class pf = NSClassFromString(@"NSPopoverFrame");
        NSPopoverFrame *pfView = pf != Nil ? [[[pf alloc] initWithFrame:NSMakeRect(0, 0, 20, 20)] autorelease] : nil;
        expect(pfView != nil && [pfView isKindOfClass:[NSView class]],
               "NSPopoverFrame is an NSView subclass supporting initWithFrame:");
        BOOL maskingOk = NO;
        if ([pfView respondsToSelector:@selector(setUsesLayerMasking:)]) {
            [pfView setUsesLayerMasking:YES];
            maskingOk = [pfView usesLayerMasking];
            [pfView setUsesLayerMasking:NO];
            maskingOk = maskingOk && ![pfView usesLayerMasking];
        }
        expect(maskingOk, "NSPopoverFrame stores usesLayerMasking");
        BOOL insetOk = NO;
        if ([pfView respondsToSelector:@selector(setContentInset:)]) {
            [pfView setContentInset:NSEdgeInsetsMake(1, 2, 3, 4)];
            NSEdgeInsets got = [pfView contentInset];
            insetOk = got.top == 1 && got.left == 2 && got.bottom == 3 && got.right == 4;
        }
        expect(insetOk, "NSPopoverFrame stores contentInset");
        BOOL edgeOk = NO;
        if ([pfView respondsToSelector:@selector(setAnchorEdge:)]) {
            [pfView setAnchorEdge:NSMaxYEdge];
            edgeOk = [pfView anchorEdge] == NSMaxYEdge;
            [pfView setAnchorEdge:NSMinXEdge];
            edgeOk = edgeOk && [pfView anchorEdge] == NSMinXEdge;
        }
        expect(edgeOk, "NSPopoverFrame stores anchorEdge");

        NSTextStorage *ts = [[[NSTextStorage alloc] initWithString:@"Hello"] autorelease];
        NSLayoutManager *clm = [[[NSLayoutManager alloc] init] autorelease];
        NSTextContainer *ctc = [[[NSTextContainer alloc] initWithSize:NSMakeSize(200, 100)] autorelease];
        [ts addLayoutManager:clm];
        [clm addTextContainer:ctc];
        [clm ensureLayoutForTextContainer:ctc];
        CGFloat frac = -1.0;
        NSUInteger ci = [clm characterIndexForPoint:NSMakePoint(2, 5)
                                    inTextContainer:ctc
           fractionOfDistanceBetweenInsertionPoints:&frac];
        NSUInteger ciNull = [clm characterIndexForPoint:NSMakePoint(500, 5)
                                        inTextContainer:ctc
               fractionOfDistanceBetweenInsertionPoints:NULL];
        expect(ci == 0 && frac >= 0.0 && frac <= 1.0 && ciNull <= [ts length],
               "NSLayoutManager characterIndexForPoint:inTextContainer:fractionOfDistanceBetweenInsertionPoints: maps point and handles NULL");

        fprintf(stderr, "RESULT failures=%d\n", failures);
    }
    return failures ? 1 : 0;
}
