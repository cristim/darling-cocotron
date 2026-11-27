/*
 * Guest test: NSCollectionView item/supplementary class & nib registration,
 * nil guards, key separation, class/nib replacement, and draggingSourceOperationMaskForLocal:.
 */
#import <AppKit/AppKit.h>
#include <stdio.h>
#include <unistd.h>

static int failures;
static void expect(BOOL pass, const char *name) {
    fprintf(stderr, "%s %s\n", pass ? "PASS" : "FAIL", name);
    if (!pass) failures++;
}

@interface CustomCollectionItem : NSCollectionViewItem
@end
@implementation CustomCollectionItem
@end

@interface NibCollectionItem : NSCollectionViewItem
@end
@implementation NibCollectionItem
@end

@interface CustomSupplementaryView : NSView
@end
@implementation CustomSupplementaryView
@end

@interface NibSupplementaryView : NSView
@end
@implementation NibSupplementaryView
@end

@interface MockCollectionNib : NSNib {
    Class _objectClass;
}
- (instancetype) initWithObjectClass: (Class) cls;
@end
@implementation MockCollectionNib
- (instancetype) initWithObjectClass: (Class) cls {
    if ((self = [super init]))
        _objectClass = cls;
    return self;
}
- (BOOL) instantiateWithOwner: (id) owner topLevelObjects: (NSArray **) topLevelObjects {
    (void)owner;
    if (topLevelObjects != NULL)
        *topLevelObjects = @[ [[[_objectClass alloc] init] autorelease] ];
    return YES;
}
@end

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    [NSApplication sharedApplication];

    NSCollectionView *cv = [[[NSCollectionView alloc] initWithFrame: NSMakeRect(0, 0, 200, 200)] autorelease];
    NSIndexPath *ip = [NSIndexPath indexPathForItem: 0 inSection: 0];

    // Nil guards
    [cv registerClass: [CustomCollectionItem class] forItemWithIdentifier: nil];
    [cv registerNib: nil forItemWithIdentifier: nil];
    [cv registerClass: [CustomSupplementaryView class] forSupplementaryViewOfKind: nil withIdentifier: @"hdr"];
    [cv registerClass: [CustomSupplementaryView class] forSupplementaryViewOfKind: @"Header" withIdentifier: nil];
    [cv registerNib: nil forSupplementaryViewOfKind: nil withIdentifier: @"hdr"];
    [cv registerNib: nil forSupplementaryViewOfKind: @"Header" withIdentifier: nil];
    expect([[cv makeSupplementaryViewOfKind: nil withIdentifier: @"hdr" forIndexPath: ip] isKindOfClass: [NSView class]],
           "nil guards do not crash and fall back cleanly");

    // Item class -> nib replacement -> class replacement
    [cv registerClass: [CustomCollectionItem class] forItemWithIdentifier: @"item"];
    NSCollectionViewItem *item = [cv makeItemWithIdentifier: @"item" forIndexPath: ip];
    expect(item != nil && [item isKindOfClass: [CustomCollectionItem class]],
           "makeItemWithIdentifier: returns registered item class");

    MockCollectionNib *itemNib = [[[MockCollectionNib alloc] initWithObjectClass: [NibCollectionItem class]] autorelease];
    [cv registerNib: itemNib forItemWithIdentifier: @"item"];
    NSCollectionViewItem *fromNib = [cv makeItemWithIdentifier: @"item" forIndexPath: ip];
    expect([fromNib isKindOfClass: [NibCollectionItem class]],
           "registerNib: replaces prior item class registration");

    [cv registerClass: [CustomCollectionItem class] forItemWithIdentifier: @"item"];
    NSCollectionViewItem *replacedByClass = [cv makeItemWithIdentifier: @"item" forIndexPath: ip];
    expect([replacedByClass isKindOfClass: [CustomCollectionItem class]],
           "registerClass: replaces prior item nib registration");

    [cv registerClass: Nil forItemWithIdentifier: @"item"];
    BOOL threw = NO;
    @try {
        [cv makeItemWithIdentifier: @"item" forIndexPath: ip];
    } @catch (NSException *ex) {
        threw = [[ex name] isEqualToString: NSInternalInconsistencyException];
    }
    expect(threw, "makeItemWithIdentifier: raises NSInternalInconsistencyException when unregistered");

    // Supplementary class -> nib replacement -> class replacement & "::" key separation
    [cv registerClass: [CustomSupplementaryView class]
        forSupplementaryViewOfKind: @"a::b"
                    withIdentifier: @"c"];
    expect([[cv makeSupplementaryViewOfKind: @"a" withIdentifier: @"b::c" forIndexPath: ip] class] == [NSView class],
           "supplementary keys containing '::' do not collide");

    [cv registerClass: [CustomSupplementaryView class]
        forSupplementaryViewOfKind: @"Header"
                    withIdentifier: @"hdr"];
    expect([[cv makeSupplementaryViewOfKind: @"Header" withIdentifier: @"hdr" forIndexPath: ip]
               isKindOfClass: [CustomSupplementaryView class]],
           "makeSupplementaryViewOfKind: returns registered supplementary view class");

    MockCollectionNib *suppNib = [[[MockCollectionNib alloc] initWithObjectClass: [NibSupplementaryView class]] autorelease];
    [cv registerNib: suppNib forSupplementaryViewOfKind: @"Header" withIdentifier: @"hdr"];
    expect([[cv makeSupplementaryViewOfKind: @"Header" withIdentifier: @"hdr" forIndexPath: ip]
               isKindOfClass: [NibSupplementaryView class]],
           "registerNib: replaces prior supplementary class registration");

    [cv registerClass: [CustomSupplementaryView class]
        forSupplementaryViewOfKind: @"Header"
                    withIdentifier: @"hdr"];
    expect([[cv makeSupplementaryViewOfKind: @"Header" withIdentifier: @"hdr" forIndexPath: ip]
               isKindOfClass: [CustomSupplementaryView class]],
           "registerClass: replaces prior supplementary nib registration");

    [cv registerClass: Nil forSupplementaryViewOfKind: @"Header" withIdentifier: @"hdr"];
    expect([[cv makeSupplementaryViewOfKind: @"Header" withIdentifier: @"hdr" forIndexPath: ip] class] == [NSView class],
           "makeSupplementaryViewOfKind: falls back to NSView when unregistered");

    [cv setDraggingSourceOperationMask: NSDragOperationCopy forLocal: YES];
    [cv setDraggingSourceOperationMask: NSDragOperationMove forLocal: NO];
    expect([cv draggingSourceOperationMaskForLocal: YES] == NSDragOperationCopy,
           "draggingSourceOperationMaskForLocal:YES round-trips");
    expect([cv draggingSourceOperationMaskForLocal: NO] == NSDragOperationMove,
           "draggingSourceOperationMaskForLocal:NO round-trips");

    // NSCollectionViewItem imageView/textField outlets
    NSImageView *iv = [[[NSImageView alloc] initWithFrame: NSZeroRect] autorelease];
    NSTextField *tf = [[[NSTextField alloc] initWithFrame: NSZeroRect] autorelease];
    [item setImageView: iv];
    [item setTextField: tf];
    expect([item imageView] == iv && [item textField] == tf,
           "NSCollectionViewItem imageView and textField outlets round-trip");

    // Non-flow layout (NSCollectionViewCompositionalLayout) reloadData does not throw
    NSCollectionLayoutSize *itemSz = [NSCollectionLayoutSize
        sizeWithWidthDimension: [NSCollectionLayoutDimension fractionalWidthDimension: 1.0]
               heightDimension: [NSCollectionLayoutDimension absoluteDimension: 24.0]];
    NSCollectionLayoutItem *lItem = [NSCollectionLayoutItem itemWithLayoutSize: itemSz];
    NSCollectionLayoutGroup *lGroup = [NSCollectionLayoutGroup horizontalGroupWithLayoutSize: itemSz subitems: @[ lItem ]];
    NSCollectionLayoutSection *lSection = [NSCollectionLayoutSection sectionWithGroup: lGroup];
    NSCollectionViewCompositionalLayout *compLayout = [[[NSCollectionViewCompositionalLayout alloc] initWithSection: lSection] autorelease];
    [cv setCollectionViewLayout: compLayout];
    BOOL threwReload = NO;
    @try {
        [cv reloadData];
    } @catch (NSException *ex) {
        threwReload = YES;
        fprintf(stderr, "unexpected compositional reloadData exception: %s\n", [[ex description] UTF8String]);
    }
    expect(!threwReload, "reloadData with NSCollectionViewCompositionalLayout does not throw");

    [pool drain];
    fprintf(stderr, "RESULT failures=%d\n", failures);
    _exit(failures ? 1 : 0);
}
