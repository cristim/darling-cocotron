#import <AppKit/AppKit.h>
#include <stdio.h>

static int failures = 0;

#define CHECK(cond, ...) do { \
    if (!(cond)) { \
        failures++; \
        fprintf(stderr, "FAIL line %d: ", __LINE__); \
        fprintf(stderr, __VA_ARGS__); \
        fputc('\n', stderr); \
    } \
} while (0)

@interface TestPageDelegate : NSObject <NSPageControllerDelegate> {
    int _prepareCount;
    int _transitionCount;
    id _lastTransitionObject;
}
@property (assign) int prepareCount;
@property (assign) int transitionCount;
@property (retain) id lastTransitionObject;
@end

@implementation TestPageDelegate
@synthesize prepareCount = _prepareCount;
@synthesize transitionCount = _transitionCount;
@synthesize lastTransitionObject = _lastTransitionObject;

- (void)dealloc { [_lastTransitionObject release]; [super dealloc]; }
- (NSPageControllerObjectIdentifier)pageController:(NSPageController *)pc identifierForObject:(id)obj {
    (void)pc; return [NSString stringWithFormat: @"id-%@", obj];
}
- (NSViewController *)pageController:(NSPageController *)pc viewControllerForIdentifier:(NSPageControllerObjectIdentifier)ident {
    (void)pc;
    NSViewController *vc = [[[NSViewController alloc] initWithNibName: nil bundle: nil] autorelease];
    [vc setTitle: ident];
    [vc setView: [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 50, 50)] autorelease]];
    return vc;
}
- (void)pageController:(NSPageController *)pc prepareViewController:(NSViewController *)vc withObject:(id)obj {
    (void)pc; (void)vc; (void)obj; self.prepareCount++;
}
- (void)pageController:(NSPageController *)pc didTransitionToObject:(id)obj {
    (void)pc; self.transitionCount++; self.lastTransitionObject = obj;
}
@end

@interface FallbackPageDelegate : NSObject <NSPageControllerDelegate>
@end
@implementation FallbackPageDelegate
- (NSPageControllerObjectIdentifier)pageController:(NSPageController *)pc identifierForObject:(id)obj {
    (void)pc; (void)obj; return @"shared";
}
- (NSViewController *)pageController:(NSPageController *)pc viewControllerForIdentifier:(NSPageControllerObjectIdentifier)ident {
    (void)pc; (void)ident;
    NSViewController *vc = [[[NSViewController alloc] initWithNibName: nil bundle: nil] autorelease];
    [vc setView: [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 50, 50)] autorelease]];
    return vc;
}
@end

@interface DummySegmentSender : NSObject {
    NSInteger _selectedSegment;
}
@property NSInteger selectedSegment;
@end
@implementation DummySegmentSender
@synthesize selectedSegment = _selectedSegment;
@end

@interface DummyPopUpSender : NSObject {
    NSInteger _indexOfSelectedItem;
    NSInteger _integerValue;
}
@property NSInteger indexOfSelectedItem;
@property NSInteger integerValue;
@end
@implementation DummyPopUpSender
@synthesize indexOfSelectedItem = _indexOfSelectedItem;
@synthesize integerValue = _integerValue;
@end

@interface DummyMenuItemSender : NSObject {
    NSInteger _tag;
}
@property NSInteger tag;
@end
@implementation DummyMenuItemSender
@synthesize tag = _tag;
@end

int main(void) {
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];

    NSPageController *pc = [[NSPageController alloc] initWithNibName: nil bundle: nil];
    CHECK(pc != nil, "alloc/initWithNibName");
    CHECK([pc selectedIndex] == -1, "initial selectedIndex == -1");
    CHECK([[pc arrangedObjects] count] == 0, "initial arrangedObjects empty");
    CHECK([pc transitionStyle] == NSPageControllerTransitionStyleStackHistory, "default transitionStyle");

    TestPageDelegate *del = [[TestPageDelegate alloc] init];
    NSUInteger delRCBefore = [del retainCount];
    [pc setDelegate: del];
    CHECK([pc delegate] == del, "delegate set");
    CHECK([del retainCount] == delRCBefore, "delegate is non-retained");

    [pc setArrangedObjects: [NSArray arrayWithObjects: @"one", @"two", @"three", nil]];
    CHECK([pc selectedIndex] == 0, "arrangedObjects sets selectedIndex to 0");
    CHECK([pc selectedViewController] != nil, "selectedViewController created");
    CHECK([[[pc selectedViewController] title] isEqualToString: @"id-one"], "selectedViewController title == id-one");
    CHECK(del.prepareCount == 1, "prepareViewController called once");

    // No-op setSelectedIndex: must not re-prepare or fire didTransitionToObject:
    [pc setSelectedIndex: 0];
    CHECK(del.prepareCount == 1 && del.transitionCount == 0, "no-op setSelectedIndex skips prepare/transition");

    [pc navigateForward: nil];
    CHECK([pc selectedIndex] == 1, "navigateForward -> 1");
    CHECK([[[pc selectedViewController] title] isEqualToString: @"id-two"], "selectedViewController -> id-two");
    CHECK(del.transitionCount == 1 && [del.lastTransitionObject isEqualToString: @"two"], "didTransitionToObject two");

    [pc setSelectedIndex: 99];
    CHECK([pc selectedIndex] == 2, "selectedIndex clamped to upper bound");
    [pc setSelectedIndex: -5];
    CHECK([pc selectedIndex] == 0, "selectedIndex clamped to lower bound");

    DummySegmentSender *seg = [[[DummySegmentSender alloc] init] autorelease];
    seg.selectedSegment = 2;
    [pc takeSelectedIndexFrom: seg];
    CHECK([pc selectedIndex] == 2, "takeSelectedIndexFrom: segmented -> 2");

    DummyPopUpSender *popup = [[[DummyPopUpSender alloc] init] autorelease];
    popup.indexOfSelectedItem = 0;
    popup.integerValue = 1;
    [pc takeSelectedIndexFrom: popup];
    CHECK([pc selectedIndex] == 0, "takeSelectedIndexFrom: popup indexOfSelectedItem -> 0");

    DummyMenuItemSender *menuItem = [[[DummyMenuItemSender alloc] init] autorelease];
    menuItem.tag = 2;
    [pc takeSelectedIndexFrom: menuItem];
    CHECK([pc selectedIndex] == 2, "takeSelectedIndexFrom: menuItem tag -> 2");

    [pc navigateBack: nil];
    CHECK([pc selectedIndex] == 1, "navigateBack -> 1");

    // Animator proxy forwards setSelectedIndex: and view auto-loads container
    CHECK([pc view] != nil, "view loads container");
    [[pc animator] setSelectedIndex: 2];
    CHECK([pc selectedIndex] == 2, "animator setSelectedIndex -> 2");

    // navigateForwardToObject: truncates forward history past selectedIndex
    [pc navigateBack: nil];
    [pc navigateForwardToObject: @"branch"];
    CHECK([pc selectedIndex] == 2 && [[pc arrangedObjects] count] == 3 &&
          [[[pc arrangedObjects] lastObject] isEqualToString: @"branch"],
          "navigateForwardToObject truncates forward history and appends");

    [pc setTransitionStyle: NSPageControllerTransitionStyleHorizontalStrip];
    CHECK([pc transitionStyle] == NSPageControllerTransitionStyleHorizontalStrip, "transitionStyle updated");
    [pc completeTransition];

    // NSCoding round-trip
    NSMutableData *data = [NSMutableData data];
    NSKeyedArchiver *archiver = [[[NSKeyedArchiver alloc] initForWritingWithMutableData: data] autorelease];
    [pc encodeWithCoder: archiver];
    [archiver finishEncoding];
    NSKeyedUnarchiver *unarchiver = [[[NSKeyedUnarchiver alloc] initForReadingWithData: data] autorelease];
    NSPageController *decoded = [[[NSPageController alloc] initWithCoder: unarchiver] autorelease];
    [unarchiver finishDecoding];
    CHECK(decoded != nil && [decoded transitionStyle] == NSPageControllerTransitionStyleHorizontalStrip, "NSCoding preserves transitionStyle");

    // Zeroing weak delegate clears when deallocated
    [del release];
    CHECK([pc delegate] == nil, "weak delegate zeroes on dealloc");

    // Fallback representedObject when delegate does not implement prepareViewController:withObject:
    FallbackPageDelegate *fallbackDel = [[FallbackPageDelegate alloc] init];
    [pc setDelegate: fallbackDel];
    [pc setSelectedIndex: 2];
    CHECK([[[pc selectedViewController] representedObject] isEqualToString: @"branch"], "fallback sets representedObject");

    [pc setArrangedObjects: [NSArray array]];
    CHECK([pc selectedIndex] == -1 && [pc selectedViewController] == nil, "empty arrangedObjects resets selection");

    [pc release];
    [fallbackDel release];
    [pool drain];
    puts(failures ? "FAIL" : "PASS");
    return failures != 0;
}
