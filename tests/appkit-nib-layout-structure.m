// The constraints a nib decodes are installed before the nib is awakened, and the views they place are
// laid out by them instead of by the autoresizing mask. The structures are the ones Notes' sidebar uses: a pane whose container is
// pinned to it by constraints (the nib's own frames are larger than the pane), and a table cell view whose label is centred in a
// cell that is shorter than the cell the nib was built for. Also: a nib instantiated again handles only the objects it decoded
// itself (constraints the app deactivated stay so, awakeFromNib is sent once), and a view that owns its constraints keeps
// translating its autoresizing mask. Constraints are taken from the nib's object list: Notes' nibs list most of theirs only there.
//
// The nib file is built with NSKeyedArchiver from stand-in classes; the class name of the test's object data is rewritten to the nib's.
// Deletion probes: remove the install loop in -[NSNib _instantiateWithNameTable] and the first check fails; remove
// releaseViewsPlacedBy() and the container keeps the frame the pane's resize gave it; start the loops at 0 instead of first and
// the instantiate-twice checks fail; flip the owning view too and the root view check fails.
#import <AppKit/AppKit.h>
#import <Foundation/NSLayoutAnchor.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>

static int failures;
static void expectTrue(BOOL pass, NSString *name) {
    fprintf(stderr, "%s %s\n", pass ? "PASS" : "FAIL", [name UTF8String]);
    if (!pass) failures++;
}
static BOOL approx(CGFloat a, CGFloat b) { return fabs(a - b) < .01; }

@interface TestView : NSView <NSCoding>
@property (retain) NSArray *archivedSubviews;
@property (retain) NSArray *archivedConstraints;
@property int awakes;
@end
@implementation TestView
- (void)awakeFromNib { self.awakes++; }
- (void)encodeWithCoder:(NSCoder *)coder {
    [coder encodeObject:self.archivedSubviews forKey:@"NSSubviews"];
    [coder encodeObject:self.archivedConstraints forKey:@"NSViewConstraints"];
}
- (id)initWithCoder:(NSCoder *)coder { return [super initWithCoder:coder]; }
@end

@interface TestLabel : TestView
@end
@implementation TestLabel
- (NSSize)intrinsicContentSize { return NSMakeSize(158, 19); }
@end

@interface TestObjectData : NSObject <NSCoding>
@property (retain) id root;
@property (retain) NSArray *objects;
@property (retain) NSIndexSet *topLevel;
@end
@implementation TestObjectData
- (void)encodeWithCoder:(NSCoder *)coder {
    NSMutableArray *parents = [NSMutableArray array];
    for (NSUInteger i = 0; i < self.objects.count; i++)
        [parents addObject:[self.topLevel containsIndex:i] ? self.root : self.objects[0]];
    [coder encodeObject:self.root forKey:@"NSRoot"];
    [coder encodeObject:self.objects forKey:@"NSObjectsKeys"];
    [coder encodeObject:parents forKey:@"NSObjectsValues"];
}
- (id)initWithCoder:(NSCoder *)coder { return [self init]; }
@end

static NSLayoutConstraint *pin(id a, NSLayoutAttribute attrA, id b, NSLayoutAttribute attrB, CGFloat constant) {
    return [NSLayoutConstraint constraintWithItem:a attribute:attrA relatedBy:NSLayoutRelationEqual
        toItem:b attribute:attrB multiplier:1 constant:constant];
}

static TestView *pane, *container, *scroller, *cell, *label;

static NSNib *makeNib(NSArray *objects, NSIndexSet *topLevel) {
    TestObjectData *data = [[TestObjectData new] autorelease];
    data.root = [NSMutableArray array];
    data.objects = objects;
    data.topLevel = topLevel;

    NSMutableData *archive = [NSMutableData data];
    NSKeyedArchiver *archiver = [[[NSKeyedArchiver alloc] initForWritingWithMutableData:archive] autorelease];
    [archiver encodeObject:data forKey:@"IB.objectdata"];
    [archiver finishEncoding];

    NSMutableDictionary *plist = [NSPropertyListSerialization propertyListWithData:archive
        options:NSPropertyListMutableContainersAndLeaves format:NULL error:NULL];
    for (id object in plist[@"$objects"]) {
        if (![object isKindOfClass:[NSMutableDictionary class]] || ![object[@"$classname"] isEqualToString:@"TestObjectData"])
            continue;
        object[@"$classes"] = @[@"NSIBObjectData", @"NSObject"];
        object[@"$classname"] = @"NSIBObjectData";
    }
    NSData *bytes = [NSPropertyListSerialization dataWithPropertyList:plist format:NSPropertyListBinaryFormat_v1_0 options:0 error:NULL];
    NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"nib-layout-structure-%d.nib", getpid()]];
    if (![bytes writeToFile:path atomically:NO]) { fprintf(stderr, "FAIL nib written\n"); exit(1); }
    NSNib *result = [[[NSNib alloc] initWithContentsOfURL:[NSURL fileURLWithPath:path]] autorelease];
    [[NSFileManager defaultManager] removeItemAtPath:path error:NULL];
    return result;
}

static NSNib *sidebarNib(void) {
    pane = [[[TestView alloc] initWithFrame:NSMakeRect(0, 0, 432, 742)] autorelease];
    container = [[[TestView alloc] initWithFrame:NSMakeRect(0, 0, 432, 742)] autorelease];
    scroller = [[[TestView alloc] initWithFrame:NSMakeRect(0, 0, 432, 742)] autorelease];
    cell = [[[TestView alloc] initWithFrame:NSMakeRect(0, 0, 362, 133)] autorelease];
    label = [[[TestLabel alloc] initWithFrame:NSMakeRect(3, 57, 158, 19)] autorelease];
    NSArray *paneConstraints = @[
        pin(container, NSLayoutAttributeLeading, pane, NSLayoutAttributeLeading, 0),
        pin(container, NSLayoutAttributeTrailing, pane, NSLayoutAttributeTrailing, 0),
        pin(container, NSLayoutAttributeBottom, pane, NSLayoutAttributeBottom, 0),
        pin(scroller, NSLayoutAttributeTop, pane, NSLayoutAttributeTop, 0)];
    NSArray *containerConstraints = @[
        pin(container, NSLayoutAttributeTop, scroller, NSLayoutAttributeTop, 0),
        pin(scroller, NSLayoutAttributeLeading, container, NSLayoutAttributeLeading, 0),
        pin(scroller, NSLayoutAttributeTrailing, container, NSLayoutAttributeTrailing, 0),
        pin(scroller, NSLayoutAttributeBottom, container, NSLayoutAttributeBottom, 0)];
    NSArray *cellConstraints = @[
        pin(label, NSLayoutAttributeCenterY, cell, NSLayoutAttributeCenterY, 0),
        pin(label, NSLayoutAttributeLeading, cell, NSLayoutAttributeLeading, 5)];
    pane.archivedSubviews = @[container];
    pane.archivedConstraints = paneConstraints;
    container.archivedSubviews = @[scroller];
    container.archivedConstraints = containerConstraints;
    cell.archivedSubviews = @[label];
    cell.archivedConstraints = cellConstraints;

    NSMutableArray *objects = [NSMutableArray arrayWithObjects:pane, container, scroller, cell, label, nil];
    [objects addObjectsFromArray:paneConstraints];
    [objects addObjectsFromArray:containerConstraints];
    [objects addObjectsFromArray:cellConstraints];
    NSMutableIndexSet *top = [NSMutableIndexSet indexSetWithIndex:0];
    [top addIndex:3];
    return makeNib(objects, top);
}

// A root view that owns a constraint on its own size and one that pins a child, and a constraint no view archived.
static NSNib *rootNib(void) {
    TestView *root = [[[TestView alloc] initWithFrame:NSMakeRect(0, 0, 100, 40)] autorelease];
    TestView *child = [[[TestView alloc] initWithFrame:NSMakeRect(0, 0, 10, 10)] autorelease];
    NSLayoutConstraint *width = [NSLayoutConstraint constraintWithItem:root attribute:NSLayoutAttributeWidth relatedBy:NSLayoutRelationEqual
        toItem:nil attribute:NSLayoutAttributeNotAnAttribute multiplier:1 constant:80];
    NSLayoutConstraint *lead = pin(child, NSLayoutAttributeLeading, root, NSLayoutAttributeLeading, 3);
    NSLayoutConstraint *alt = [NSLayoutConstraint constraintWithItem:child attribute:NSLayoutAttributeWidth relatedBy:NSLayoutRelationEqual
        toItem:nil attribute:NSLayoutAttributeNotAnAttribute multiplier:1 constant:5];
    TestView *solo = [[[TestView alloc] initWithFrame:NSMakeRect(20, 20, 10, 10)] autorelease];
    NSLayoutConstraint *height = [NSLayoutConstraint constraintWithItem:solo attribute:NSLayoutAttributeHeight relatedBy:NSLayoutRelationEqual
        toItem:nil attribute:NSLayoutAttributeNotAnAttribute multiplier:1 constant:7];
    root.archivedSubviews = @[child, solo];
    root.archivedConstraints = @[width, lead];
    NSMutableIndexSet *top = [NSMutableIndexSet indexSetWithIndex:0];
    [top addIndex:5];
    return makeNib(@[root, child, solo, width, lead, alt, height], top);
}

static TestView *instantiateRoot(NSNib *loader, NSLayoutConstraint **alternate) {
    NSMutableArray *topLevel = [NSMutableArray array];
    NSObject *owner = [[NSObject new] autorelease];
    if (![loader instantiateNibWithExternalNameTable:@{NSNibOwner: owner, NSNibTopLevelObjects: topLevel}]) {
        fprintf(stderr, "FAIL the root nib loads\n");
        exit(1);
    }
    TestView *root = nil;
    for (id object in topLevel) {
        if ([object isKindOfClass:[TestView class]]) root = object;
        else if ([object isKindOfClass:[NSLayoutConstraint class]] && alternate) *alternate = object;
    }
    return root;
}

int main(void) {
    @autoreleasepool {
        NSMutableArray *topLevel = [NSMutableArray array];
        NSNib *loader = [sidebarNib() retain];
        NSObject *owner = [[NSObject new] autorelease];
        if (![loader instantiateNibWithExternalNameTable:@{NSNibOwner: owner, NSNibTopLevelObjects: topLevel}]) {
            fprintf(stderr, "FAIL the nib loads\n");
            return 1;
        }
        TestView *p = nil, *k = nil, *c = nil, *s = nil, *l = nil;
        for (id object in topLevel)
            if ([object isKindOfClass:[TestView class]] && [[[object subviews] objectAtIndex:0] isKindOfClass:[TestLabel class]]) k = object;
            else if ([object isKindOfClass:[TestView class]]) p = object;
        if (p == nil || k == nil) { fprintf(stderr, "FAIL the nib has its two top-level views (%lu objects)\n", (unsigned long)[topLevel count]); return 1; }
        c = [[p subviews] objectAtIndex:0]; s = [[c subviews] objectAtIndex:0]; l = [[k subviews] objectAtIndex:0];
        expectTrue([[p constraints] count] == 4 && [[c constraints] count] == 4 && [[k constraints] count] == 2,
              @"each nib constraint is installed on the view that owns it");
        expectTrue(![c translatesAutoresizingMaskIntoConstraints] && ![s translatesAutoresizingMaskIntoConstraints] && ![l translatesAutoresizingMaskIntoConstraints],
              @"views the constraints place stop translating their autoresizing mask");
        expectTrue([p translatesAutoresizingMaskIntoConstraints] && [k translatesAutoresizingMaskIntoConstraints],
              @"the views that own the constraints are still sized from outside");

        // The sidebar: the pane is sized by its split view to a size other than the nib's.
        [p setFrame:NSMakeRect(0, 0, 200, 590)];
        [p layoutSubtreeIfNeeded];
        expectTrue(NSEqualRects([c frame], NSMakeRect(0, 0, 200, 590)) && NSEqualRects([s frame], NSMakeRect(0, 0, 200, 590)),
              [NSString stringWithFormat:@"the container and its scroll view fill the pane: %@ %@", NSStringFromRect([c frame]), NSStringFromRect([s frame])]);
        [p setFrame:NSMakeRect(0, 0, 260, 400)];
        [p layoutSubtreeIfNeeded];
        expectTrue(NSEqualRects([s frame], NSMakeRect(0, 0, 260, 400)), @"a resized pane lays the container out again");

        // The table cell: the nib's cell was 133 high; the table's rows are 30.
        [k setFrame:NSMakeRect(0, 0, 362, 30)];
        [k layoutSubtreeIfNeeded];
        NSRect lf = [l frame];
        expectTrue(approx(lf.size.width, 158) && approx(lf.size.height, 19) && approx(lf.origin.x, 5) && approx(NSMidY(lf), 15),
              [NSString stringWithFormat:@"the label is centred in the shorter cell: %@", NSStringFromRect(lf)]);
        [loader release];

        // A root view that owns a constraint on its own size keeps its frame in the superview that places it.
        NSNib *rootLoader = [rootNib() retain];
        NSLayoutConstraint *alternate = nil;
        TestView *first = instantiateRoot(rootLoader, &alternate);
        NSView *holder = [[[NSView alloc] initWithFrame:NSMakeRect(0, 0, 300, 300)] autorelease];
        [first setFrame:NSMakeRect(50, 60, 100, 40)];
        [holder addSubview:first];
        TestView *firstChild = [[first subviews] objectAtIndex:0];
        [holder layoutSubtreeIfNeeded];
        expectTrue([first translatesAutoresizingMaskIntoConstraints] && NSEqualRects([first frame], NSMakeRect(50, 60, 100, 40)),
                   [NSString stringWithFormat:@"a root view with a constraint on its own size keeps translating its mask and its frame: %@", NSStringFromRect([first frame])]);
        expectTrue(![firstChild translatesAutoresizingMaskIntoConstraints], @"the child the root pins stops translating");
        expectTrue([[[first subviews] objectAtIndex:1] translatesAutoresizingMaskIntoConstraints],
                   @"a view with only a constraint on its own size keeps translating its mask (it owns the constraint)");
        expectTrue(alternate != nil && [[first constraints] count] == 2 && [[firstChild constraints] count] == 1 &&
                   [[firstChild constraints] indexOfObjectIdenticalTo:alternate] != NSNotFound,
                   @"a constraint listed only in the nib's objects is installed too, on the view that owns it");
        expectTrue(first.awakes == 1, @"awakeFromNib is sent once");

        // The app deactivates a constraint; a later instantiation of the same nib (a table makes one per cell view) leaves it so.
        NSLayoutConstraint *pinned = nil;
        for (NSLayoutConstraint *constraint in [first constraints])
            if ([constraint firstItem] == firstChild) pinned = constraint;
        fprintf(stderr, "INFO installed constraint isActive=%d\n", (int)[pinned isActive]);
        [pinned setActive:NO];
        TestView *second = instantiateRoot(rootLoader, NULL);
        expectTrue([[first constraints] count] == 1 && ![[first constraints] containsObject:pinned], @"a constraint deactivated since is not installed again by the next instantiation");
        expectTrue(first.awakes == 1 && second.awakes == 1, @"nor is the first instance sent awakeFromNib again");
        expectTrue([[second constraints] count] == 2, @"the second instance has its own constraints");
        [rootLoader release];
    }
    fprintf(stderr, "RESULT failures=%d\n", failures);
    return failures ? 1 : 0;
}
