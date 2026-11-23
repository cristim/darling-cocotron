#import <AppKit/AppKit.h>
#import <Foundation/NSLayoutAnchor.h>
#include <math.h>
#include <stdio.h>
#include <stdint.h>
@interface SizedView : NSView
@end
@implementation SizedView
- (NSSize)intrinsicContentSize { return NSMakeSize(80, 20); }
@end
@interface OffsetView : NSView
@end
@implementation OffsetView
- (CGFloat)firstBaselineOffsetFromTop { return 4; }
- (CGFloat)lastBaselineOffsetFromBottom { return 6; }
@end
@interface FlippedView : NSView
@end
@implementation FlippedView
- (BOOL)isFlipped { return YES; }
@end
static int failures;
static void layoutAssert(BOOL pass, const char *name) {
    fprintf(stderr, "%s %s\n", pass ? "PASS" : "FAIL", name);
    if (!pass) failures++;
}
static BOOL near(CGFloat a, CGFloat b) { return fabs(a-b) < .01; }
int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    NSView *root = [[[NSView alloc] initWithFrame:NSMakeRect(0,0,400,300)] autorelease];
    SizedView *child = [[[SizedView alloc] initWithFrame:NSZeroRect] autorelease];
    [child setTranslatesAutoresizingMaskIntoConstraints:NO]; [root addSubview:child];
    NSLayoutConstraint *left = [[child leftAnchor] constraintEqualToAnchor:[root leftAnchor] constant:10];
    NSLayoutConstraint *top = [[child topAnchor] constraintEqualToAnchor:[root topAnchor] constant:15];
    [NSLayoutConstraint activateConstraints:@[left,top]];
    [root layoutSubtreeIfNeeded];
    NSRect r=[child frame];
    layoutAssert(near(r.origin.x,10) && near(r.origin.y,265) && near(r.size.width,80) && near(r.size.height,20), "anchors and intrinsic dimensions");
    layoutAssert([[root constraints] count]==2 && [left isActive], "common ancestor registration");
    [left setConstant:25]; [root layoutSubtreeIfNeeded];
    layoutAssert(near([child frame].origin.x,25), "constant mutation");
    // A second change and a priority change invalidate the owner again; a constraint that is not active has no owner to invalidate.
    [left setConstant:40]; [root layoutSubtreeIfNeeded];
    layoutAssert(near([child frame].origin.x,40), "repeated constant mutation");
    NSLayoutConstraint *idle=[[child widthAnchor] constraintEqualToConstant:30];
    [idle setConstant:35]; [idle setPriority:500]; [root layoutSubtreeIfNeeded];
    layoutAssert(near([child frame].size.width,80) && ![idle isActive], "inactive constraint changes nothing");
    [idle setActive:YES]; [root layoutSubtreeIfNeeded];
    layoutAssert(near([child frame].size.width,80), "weak constraint yields to the intrinsic size");
    [idle setPriority:1000]; [root layoutSubtreeIfNeeded];
    layoutAssert(near([child frame].size.width,35), "priority mutation");
    [idle setActive:NO];
    [root setFrameSize:NSMakeSize(500,400)]; [root layoutSubtreeIfNeeded];
    layoutAssert(near([child frame].origin.y,365), "parent resize");
    NSLayoutConstraint *width=[[child widthAnchor] constraintEqualToAnchor:[root widthAnchor] multiplier:.5];
    [width setActive:YES]; [root layoutSubtreeIfNeeded];
    layoutAssert(near([child frame].size.width,250), "multiplier and required size over intrinsic");
    [width setActive:NO]; [root layoutSubtreeIfNeeded];
    layoutAssert(near([child frame].size.width,80) && [[root constraints] count]==2, "deactivation removes equation");
    NSLayoutConstraint *minimum=[[child widthAnchor] constraintGreaterThanOrEqualToConstant:100];
    [minimum setActive:YES]; [root layoutSubtreeIfNeeded];
    layoutAssert(near([child frame].size.width,100), "inequality");
    [minimum setActive:NO];
    NSView *detached=[[[NSView alloc] initWithFrame:NSZeroRect] autorelease];
    NSLayoutConstraint *invalid=[[child leftAnchor] constraintEqualToAnchor:[detached leftAnchor]];
    BOOL caught=NO;
    @try { [invalid setActive:YES]; } @catch(NSException *e) { caught=YES; }
    layoutAssert(caught && ![invalid isActive], "reject disconnected items");
    FlippedView *flipped=[[[FlippedView alloc] initWithFrame:NSMakeRect(0,0,200,100)] autorelease];
    SizedView *nested=[[[SizedView alloc] initWithFrame:NSZeroRect] autorelease];
    [nested setTranslatesAutoresizingMaskIntoConstraints:NO]; [flipped addSubview:nested];
    [NSLayoutConstraint activateConstraints:@[
        [[nested topAnchor] constraintEqualToAnchor:[flipped topAnchor] constant:12],
        [[nested leftAnchor] constraintEqualToAnchor:[flipped leftAnchor] constant:7]]];
    [flipped layoutSubtreeIfNeeded];
    layoutAssert(near([nested frame].origin.y,12) && near([nested frame].origin.x,7), "flipped root coordinates");
    NSView *pane=[[[NSView alloc] initWithFrame:NSMakeRect(0,0,240,372)] autorelease];
    SizedView *popup=[[[SizedView alloc] initWithFrame:NSZeroRect] autorelease];
    NSView *list=[[[NSView alloc] initWithFrame:NSZeroRect] autorelease];
    [popup setTranslatesAutoresizingMaskIntoConstraints:NO]; [list setTranslatesAutoresizingMaskIntoConstraints:NO];
    [pane addSubview:popup]; [pane addSubview:list];
    [NSLayoutConstraint activateConstraints:@[
        [[popup topAnchor] constraintEqualToAnchor:[pane topAnchor] constant:10],
        [[popup leadingAnchor] constraintEqualToAnchor:[pane leadingAnchor] constant:10],
        [[list topAnchor] constraintEqualToAnchor:[popup bottomAnchor] constant:8],
        [[list leadingAnchor] constraintEqualToAnchor:[pane leadingAnchor]],
        [[list trailingAnchor] constraintEqualToAnchor:[pane trailingAnchor]],
        [[list bottomAnchor] constraintEqualToAnchor:[pane bottomAnchor]]]];
    [pane layoutSubtreeIfNeeded];
    layoutAssert(near(NSMaxY([popup frame]),362) && near(NSMaxY([list frame]),NSMinY([popup frame])-8) &&
                 near(NSMinY([list frame]),0), "positive vertical constants move down in an unflipped view");
    SizedView *badge=[[[SizedView alloc] initWithFrame:NSZeroRect] autorelease];
    [badge setTranslatesAutoresizingMaskIntoConstraints:NO]; [pane addSubview:badge];
    [NSLayoutConstraint activateConstraints:@[
        [[badge centerYAnchor] constraintEqualToAnchor:[pane centerYAnchor] constant:30],
        [[badge leftAnchor] constraintEqualToAnchor:[pane leftAnchor]]]];
    [pane layoutSubtreeIfNeeded];
    layoutAssert(near(NSMidY([badge frame]),186-30), "positive centerY constant moves down in an unflipped view");
    NSLayoutConstraint *strong = [[child widthAnchor] constraintEqualToConstant:100];
    [strong setPriority:900]; [strong setActive:YES];
    NSMutableArray *weak = [NSMutableArray array];
    for (int i=0;i<4;i++) {
        NSLayoutConstraint *c=[[child widthAnchor] constraintEqualToConstant:10+i];
        [c setPriority:800]; [c setActive:YES]; [weak addObject:c];
    }
    [root layoutSubtreeIfNeeded];
    layoutAssert(near([child frame].size.width,100), "higher priority survives multiple weaker constraints");
    [NSLayoutConstraint deactivateConstraints:weak]; [strong setActive:NO];
    NSView *a=[[[NSView alloc] initWithFrame:NSMakeRect(0,0,20,20)] autorelease];
    NSView *b=[[[NSView alloc] initWithFrame:NSMakeRect(0,0,20,20)] autorelease];
    NSView *container=(uintptr_t)a > (uintptr_t)b ? a : b;
    NSView *leaf=container==a ? b : a;
    [container setTranslatesAutoresizingMaskIntoConstraints:NO];
    [leaf setTranslatesAutoresizingMaskIntoConstraints:NO];
    [leaf setAutoresizingMask:NSViewWidthSizable];
    [root addSubview:container]; [container addSubview:leaf];
    NSArray *nestedConstraints=@[
        [[container leftAnchor] constraintEqualToAnchor:[root leftAnchor]],
        [[container bottomAnchor] constraintEqualToAnchor:[root bottomAnchor]],
        [[container widthAnchor] constraintEqualToConstant:100],
        [[container heightAnchor] constraintEqualToConstant:50],
        [[leaf leftAnchor] constraintEqualToAnchor:[container leftAnchor]],
        [[leaf bottomAnchor] constraintEqualToAnchor:[container bottomAnchor]],
        [[leaf widthAnchor] constraintEqualToConstant:40],
        [[leaf heightAnchor] constraintEqualToConstant:10]];
    [NSLayoutConstraint activateConstraints:nestedConstraints];
    [root layoutSubtreeIfNeeded];
    layoutAssert(near([leaf frame].size.width,40) && near([container frame].size.width,100),
                 "parent frame update preserves solved child size");
    [NSLayoutConstraint deactivateConstraints:nestedConstraints];
    [container removeFromSuperview];
    [child removeFromSuperview];
    layoutAssert(![left isActive] && ![top isActive] && [[root constraints] count]==0,
                 "removal deactivates ancestor-owned constraints");
    BOOL removalLayout=YES;
    @try { [root layoutSubtreeIfNeeded]; } @catch(NSException *e) { removalLayout=NO; }
    layoutAssert(removalLayout, "layout after subtree removal");
    NSView *temporary=[[NSView alloc] initWithFrame:NSZeroRect];
    NSLayoutConstraint *owned=[[[temporary widthAnchor] constraintEqualToConstant:10] retain];
    [owned setActive:YES]; [temporary release];
    layoutAssert(![owned isActive], "destroying the owner deactivates its constraints");
    [owned release];
    // A layout guide takes part in constraints like a view and is given the frame they solve to, in its owner's coordinates.
    NSView *guided=[[[NSView alloc] initWithFrame:NSMakeRect(0,0,500,400)] autorelease];
    NSLayoutGuide *guide=[[[NSLayoutGuide alloc] init] autorelease];
    [guided addLayoutGuide:guide];
    SizedView *pinned=[[[SizedView alloc] initWithFrame:NSZeroRect] autorelease];
    [pinned setTranslatesAutoresizingMaskIntoConstraints:NO]; [guided addSubview:pinned];
    [NSLayoutConstraint activateConstraints:@[
        [[guide leftAnchor] constraintEqualToAnchor:[guided leftAnchor] constant:20],
        [[guide rightAnchor] constraintEqualToAnchor:[guided rightAnchor] constant:-30],
        [[guide topAnchor] constraintEqualToAnchor:[guided topAnchor] constant:10],
        [[guide bottomAnchor] constraintEqualToAnchor:[guided bottomAnchor] constant:-40],
        [[pinned leftAnchor] constraintEqualToAnchor:[guide leftAnchor] constant:5],
        [[pinned topAnchor] constraintEqualToAnchor:[guide topAnchor]]]];
    BOOL guideLayout=YES;
    @try { [guided layoutSubtreeIfNeeded]; } @catch(NSException *e) { guideLayout=NO; }
    layoutAssert(guideLayout, "layout with a layout guide in a constraint");
    NSRect gf=[guide frame];
    layoutAssert(near(gf.origin.x,20) && near(gf.origin.y,40) && near(gf.size.width,450) && near(gf.size.height,350),
                 "guide frame is solved in the owner's coordinates");
    layoutAssert(near([pinned frame].origin.x,25) && near([pinned frame].origin.y,370),
                 "a view constrained to a guide follows it");
    // A baseline attribute is solved too: a view without text has its baselines at its edges.
    SizedView *based=[[[SizedView alloc] initWithFrame:NSZeroRect] autorelease];
    [based setTranslatesAutoresizingMaskIntoConstraints:NO]; [guided addSubview:based];
    [NSLayoutConstraint activateConstraints:@[
        [[based leftAnchor] constraintEqualToAnchor:[guided leftAnchor]],
        [[based lastBaselineAnchor] constraintEqualToAnchor:[guided bottomAnchor] constant:-7],
        [[based firstBaselineAnchor] constraintEqualToAnchor:[guide topAnchor] constant:0]]];
    BOOL baselineLayout=YES;
    @try { [guided layoutSubtreeIfNeeded]; } @catch(NSException *e) { baselineLayout=NO; }
    layoutAssert(baselineLayout, "layout with baseline attributes");
    NSRect bf=[based frame];
    layoutAssert(near(bf.origin.x,0) && near(bf.origin.y,7) && near(bf.size.height,383),
                 "baselines of a view without text are its edges");
    // The baseline offsets move the aligned edge: first baseline = top + 4, last baseline = bottom - 6.
    OffsetView *offset=[[[OffsetView alloc] initWithFrame:NSZeroRect] autorelease];
    [offset setTranslatesAutoresizingMaskIntoConstraints:NO]; [guided addSubview:offset];
    [NSLayoutConstraint activateConstraints:@[
        [[offset leftAnchor] constraintEqualToAnchor:[guided leftAnchor]],
        [[offset widthAnchor] constraintEqualToConstant:30],
        [[offset firstBaselineAnchor] constraintEqualToAnchor:[guided topAnchor] constant:50],
        [[offset lastBaselineAnchor] constraintEqualToAnchor:[guided topAnchor] constant:100]]];
    [guided layoutSubtreeIfNeeded];
    // top edge = 50-4 = 46 from the top, bottom edge = 100+6 = 106: height 60, unflipped y = 400-106.
    layoutAssert(near([offset frame].origin.y,294) && near([offset frame].size.height,60),
                 "baseline offsets move the aligned edges");
    // A guide of a flipped view under an unflipped root: its frame is in the owner's (flipped) coordinates.
    FlippedView *owner=[[[FlippedView alloc] initWithFrame:NSMakeRect(0,0,300,200)] autorelease];
    [guided addSubview:owner];
    NSLayoutGuide *flippedGuide=[[[NSLayoutGuide alloc] init] autorelease];
    [owner addLayoutGuide:flippedGuide];
    NSLayoutConstraint *guideWidth=[[flippedGuide widthAnchor] constraintEqualToConstant:50];
    [NSLayoutConstraint activateConstraints:@[
        [[flippedGuide leftAnchor] constraintEqualToAnchor:[owner leftAnchor] constant:10],
        [[flippedGuide topAnchor] constraintEqualToAnchor:[owner topAnchor] constant:20],
        guideWidth,
        [[flippedGuide heightAnchor] constraintEqualToConstant:30]]];
    [guided layoutSubtreeIfNeeded];
    NSRect fgf=[flippedGuide frame];
    layoutAssert(near(fgf.origin.x,10) && near(fgf.origin.y,20) && near(fgf.size.width,50) && near(fgf.size.height,30),
                 "guide frame under a flipped owner");
    // A constraint on the guide alone is installed on the guide's owner, and changing it invalidates that owner's layout.
    layoutAssert([[owner constraints] containsObject:guideWidth], "a single-item guide constraint is installed on the owning view");
    [guideWidth setConstant:70]; [guided layoutSubtreeIfNeeded];
    layoutAssert(near([flippedGuide frame].size.width,70), "constant mutation of a single-item guide constraint");
    NSLayoutGuide *unowned=[[[NSLayoutGuide alloc] init] autorelease];
    BOOL unownedCaught=NO;
    @try { [[[unowned widthAnchor] constraintEqualToConstant:5] setActive:YES]; } @catch(NSException *e) { unownedCaught=YES; }
    layoutAssert(unownedCaught, "a guide without an owning view rejects a constraint");
    // Removing a guide deactivates the constraints that name it, so a later layout pass is clean.
    [owner removeLayoutGuide:flippedGuide];
    BOOL afterRemoval=YES;
    @try { [guided layoutSubtreeIfNeeded]; } @catch(NSException *e) { afterRemoval=NO; }
    layoutAssert(afterRemoval && [[owner constraints] count]==0, "removing a guide deactivates its constraints");
    fprintf(stderr,"RESULT failures=%d\n",failures);
    [pool drain]; return failures ? 1 : 0;
}
