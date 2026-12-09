#import <AppKit/NSPageController.h>
#import <AppKit/NSSegmentedControl.h>
#import <AppKit/NSView.h>
#import "NSAnimatorProxy.h"
#import <objc/runtime.h>

@protocol NSPageControllerIndexSender
- (NSInteger)indexOfSelectedItem;
@end

@implementation NSPageController

- (void)_initPageControllerState
{
    NS_EXTRA(NSPageController, self)->_arrangedObjects = [[NSArray alloc] init];
    NS_EXTRA(NSPageController, self)->_viewControllersByIdentifier = [[NSMutableDictionary alloc] init];
    NS_EXTRA(NSPageController, self)->_selectedIndex = -1;
    NS_EXTRA(NSPageController, self)->_transitionStyle = NSPageControllerTransitionStyleStackHistory;
}

- (instancetype)initWithNibName:(NSString *)nibNameOrNil bundle:(NSBundle *)nibBundleOrNil
{
    self = [super initWithNibName: nibNameOrNil bundle: nibBundleOrNil];
    if (self) {
        [self _initPageControllerState];
    }
    return self;
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    self = [super initWithCoder: coder];
    if (self) {
        [self _initPageControllerState];
        if ([coder allowsKeyedCoding] && [coder containsValueForKey: @"NSTransitionStyle"]) {
            NS_EXTRA(NSPageController, self)->_transitionStyle = [coder decodeIntegerForKey: @"NSTransitionStyle"];
        }
    }
    return self;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [super encodeWithCoder: coder];
    if ([coder allowsKeyedCoding]) {
        [coder encodeInteger: NS_EXTRA(NSPageController, self)->_transitionStyle forKey: @"NSTransitionStyle"];
    }
}

- (void)dealloc
{
    if (NS_EXTRA_ALLOCATED(NSPageController, self)) {
        objc_storeWeak(&NS_EXTRA(NSPageController, self)->_delegate, nil);
        NSViewController *vc = NS_EXTRA(NSPageController, self)->_selectedViewController;
        NS_EXTRA(NSPageController, self)->_selectedViewController = nil;
        if (vc) {
            if ([self isViewLoaded] && [vc isViewLoaded] && [[vc view] superview] == [self view]) {
                [[vc view] removeFromSuperview];
            }
            [vc removeFromParentViewController];
            [vc release];
        }
        [NS_EXTRA(NSPageController, self)->_arrangedObjects release];
        [NS_EXTRA(NSPageController, self)->_viewControllersByIdentifier release];
        [NS_EXTRA(NSPageController, self)->_animations release];
        NS_EXTRA_FREE(NSPageController, self);
    }
    [super dealloc];
}

- (void)loadView
{
    if ([self nibName] != nil) {
        [super loadView];
    }
    if ([self view] == nil) {
        NSView *container = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 100, 100)] autorelease];
        [self setView: container];
    }
    [self _syncSelectedViewToContainer];
}

- (void)_syncSelectedViewToContainer
{
    if (![self isViewLoaded]) {
        return;
    }
    NSView *container = [self view];
    NSViewController *vc = NS_EXTRA(NSPageController, self)->_selectedViewController;
    if (!container || !vc) {
        return;
    }
    NSView *childView = [vc view];
    if (!childView) {
        return;
    }
    NSRect frame = [container bounds];
    id<NSPageControllerDelegate> delegate = objc_loadWeak(&NS_EXTRA(NSPageController, self)->_delegate);
    NSInteger idx = NS_EXTRA(NSPageController, self)->_selectedIndex;
    NSArray *objects = NS_EXTRA(NSPageController, self)->_arrangedObjects;
    if (delegate && idx >= 0 && idx < (NSInteger)[objects count] &&
        [delegate respondsToSelector: @selector(pageController:frameForObject:)]) {
        frame = [delegate pageController: self frameForObject: [objects objectAtIndex: (NSUInteger)idx]];
    } else {
        [childView setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
    }
    [childView setFrame: frame];
    if ([childView superview] != container) {
        [container addSubview: childView];
    }
}

- (void)_detachViewController:(NSViewController *)oldVC
{
    if (!oldVC) {
        return;
    }
    if ([self isViewLoaded] && [oldVC isViewLoaded] && [[oldVC view] superview] == [self view]) {
        [[oldVC view] removeFromSuperview];
    }
    [oldVC removeFromParentViewController];
}

- (void)_updateSelectedViewControllerNotify:(BOOL)notify
{
    NSArray *objects = NS_EXTRA(NSPageController, self)->_arrangedObjects;
    NSInteger idx = NS_EXTRA(NSPageController, self)->_selectedIndex;
    NSViewController *oldVC = NS_EXTRA(NSPageController, self)->_selectedViewController;

    if (idx < 0 || idx >= (NSInteger)[objects count]) {
        if (oldVC) {
            NS_EXTRA(NSPageController, self)->_selectedViewController = nil;
            [self _detachViewController: oldVC];
            [oldVC release];
        }
        return;
    }

    id obj = [objects objectAtIndex: (NSUInteger)idx];
    id<NSPageControllerDelegate> delegate = objc_loadWeak(&NS_EXTRA(NSPageController, self)->_delegate);
    NSViewController *nextVC = nil;

    if (delegate &&
        [delegate respondsToSelector: @selector(pageController:identifierForObject:)] &&
        [delegate respondsToSelector: @selector(pageController:viewControllerForIdentifier:)]) {
        NSPageControllerObjectIdentifier ident = [delegate pageController: self identifierForObject: obj];
        if (ident) {
            nextVC = [NS_EXTRA(NSPageController, self)->_viewControllersByIdentifier objectForKey: ident];
            if (!nextVC) {
                nextVC = [delegate pageController: self viewControllerForIdentifier: ident];
                if (nextVC) {
                    [NS_EXTRA(NSPageController, self)->_viewControllersByIdentifier setObject: nextVC forKey: ident];
                }
            }
        }
    }

    if (nextVC != oldVC) {
        NS_EXTRA(NSPageController, self)->_selectedViewController = [nextVC retain];
        if (oldVC) {
            [self _detachViewController: oldVC];
            [oldVC release];
        }
        if (nextVC && [nextVC parentViewController] != self) {
            [self addChildViewController: nextVC];
        }
    }

    if (nextVC) {
        if (delegate && [delegate respondsToSelector: @selector(pageController:prepareViewController:withObject:)]) {
            [delegate pageController: self prepareViewController: nextVC withObject: obj];
        } else {
            [nextVC setRepresentedObject: obj];
        }
    }

    [self _syncSelectedViewToContainer];

    if (notify && delegate &&
        [delegate respondsToSelector: @selector(pageController:didTransitionToObject:)]) {
        [delegate pageController: self didTransitionToObject: obj];
    }
}

- (id<NSPageControllerDelegate>)delegate
{
    return objc_loadWeak(&NS_EXTRA(NSPageController, self)->_delegate);
}

- (void)setDelegate:(id<NSPageControllerDelegate>)delegate
{
    id<NSPageControllerDelegate> oldDelegate = objc_loadWeak(&NS_EXTRA(NSPageController, self)->_delegate);
    [NS_EXTRA(NSPageController, self)->_viewControllersByIdentifier removeAllObjects];
    if (oldDelegate == delegate) {
        return;
    }
    objc_storeWeak(&NS_EXTRA(NSPageController, self)->_delegate, delegate);
    if ([NS_EXTRA(NSPageController, self)->_arrangedObjects count] > 0) {
        NSViewController *oldVC = NS_EXTRA(NSPageController, self)->_selectedViewController;
        NS_EXTRA(NSPageController, self)->_selectedViewController = nil;
        if (oldVC) {
            [self _detachViewController: oldVC];
            [oldVC release];
        }
        [self _updateSelectedViewControllerNotify: NO];
    }
}

- (NSViewController *)selectedViewController
{
    return NS_EXTRA(NSPageController, self)->_selectedViewController;
}

- (NSArray *)arrangedObjects
{
    return [[NS_EXTRA(NSPageController, self)->_arrangedObjects copy] autorelease];
}

- (void)setArrangedObjects:(NSArray *)arrangedObjects
{
    NSArray *copy = arrangedObjects ? [arrangedObjects copy] : [[NSArray alloc] init];
    [NS_EXTRA(NSPageController, self)->_arrangedObjects release];
    NS_EXTRA(NSPageController, self)->_arrangedObjects = copy;

    NSInteger count = (NSInteger)[copy count];
    NSInteger idx = NS_EXTRA(NSPageController, self)->_selectedIndex;
    if (count == 0) {
        idx = -1;
    } else if (idx < 0) {
        idx = 0;
    } else if (idx >= count) {
        idx = count - 1;
    }
    NS_EXTRA(NSPageController, self)->_selectedIndex = idx;
    [self _updateSelectedViewControllerNotify: NO];
}

- (NSInteger)selectedIndex
{
    return NS_EXTRA(NSPageController, self)->_selectedIndex;
}

- (void)setSelectedIndex:(NSInteger)selectedIndex
{
    NSInteger count = (NSInteger)[NS_EXTRA(NSPageController, self)->_arrangedObjects count];
    NSInteger clamped = selectedIndex;
    if (count == 0) {
        clamped = -1;
    } else if (clamped < 0) {
        clamped = 0;
    } else if (clamped >= count) {
        clamped = count - 1;
    }
    NSInteger oldIndex = NS_EXTRA(NSPageController, self)->_selectedIndex;
    if (clamped == oldIndex && NS_EXTRA(NSPageController, self)->_selectedViewController != nil) {
        return;
    }
    NS_EXTRA(NSPageController, self)->_selectedIndex = clamped;
    [self _updateSelectedViewControllerNotify: YES];
}

- (NSPageControllerTransitionStyle)transitionStyle
{
    return NS_EXTRA(NSPageController, self)->_transitionStyle;
}

- (void)setTransitionStyle:(NSPageControllerTransitionStyle)transitionStyle
{
    NS_EXTRA(NSPageController, self)->_transitionStyle = transitionStyle;
}

- (void)navigateForwardToObject:(id)object
{
    if (!object) {
        return;
    }
    NSArray *existing = NS_EXTRA(NSPageController, self)->_arrangedObjects;
    NSInteger idx = NS_EXTRA(NSPageController, self)->_selectedIndex;
    NSMutableArray *updated = idx >= 0 && idx < (NSInteger)[existing count]
        ? [NSMutableArray arrayWithArray: [existing subarrayWithRange: NSMakeRange(0, (NSUInteger)idx + 1)]]
        : [NSMutableArray array];
    [updated addObject: object];
    NSArray *copy = [updated copy];
    [existing release];
    NS_EXTRA(NSPageController, self)->_arrangedObjects = copy;
    NS_EXTRA(NSPageController, self)->_selectedIndex = (NSInteger)[copy count] - 1;
    [self _updateSelectedViewControllerNotify: YES];
}

- (IBAction)navigateForward:(id)sender
{
    NSInteger count = (NSInteger)[NS_EXTRA(NSPageController, self)->_arrangedObjects count];
    NSInteger idx = NS_EXTRA(NSPageController, self)->_selectedIndex;
    if (idx + 1 < count) {
        [self setSelectedIndex: idx + 1];
    }
}

- (IBAction)navigateBack:(id)sender
{
    NSInteger idx = NS_EXTRA(NSPageController, self)->_selectedIndex;
    if (idx > 0) {
        [self setSelectedIndex: idx - 1];
    }
}

- (IBAction)takeSelectedIndexFrom:(id)sender
{
    if ([sender respondsToSelector: @selector(selectedIndex)]) {
        [self setSelectedIndex: [sender selectedIndex]];
    } else if ([sender respondsToSelector: @selector(selectedSegment)]) {
        [self setSelectedIndex: [(NSSegmentedControl *)sender selectedSegment]];
    } else if ([sender respondsToSelector: @selector(indexOfSelectedItem)]) {
        [self setSelectedIndex: [(id<NSPageControllerIndexSender>)sender indexOfSelectedItem]];
    } else if ([sender respondsToSelector: @selector(integerValue)]) {
        [self setSelectedIndex: [sender integerValue]];
    } else if ([sender respondsToSelector: @selector(tag)]) {
        [self setSelectedIndex: [sender tag]];
    }
}

- (void)completeTransition
{
    [self _syncSelectedViewToContainer];
}

- (instancetype)animator { return (id)[NSAnimatorProxy animatorProxyForTarget: self]; }
- (NSDictionary *)animations { return NS_EXTRA(NSPageController, self)->_animations; }

- (void)setAnimations:(NSDictionary *)animations {
    NSDictionary *copy = [animations copy];
    [NS_EXTRA(NSPageController, self)->_animations release];
    NS_EXTRA(NSPageController, self)->_animations = copy;
}

- (id)animationForKey:(NSString *)key { return [NS_EXTRA(NSPageController, self)->_animations objectForKey: key]; }
+ (id)defaultAnimationForKey:(NSString *)key { (void)key; return nil; }

- (NSMethodSignature *)methodSignatureForSelector:(SEL)aSelector {
    NSMethodSignature *signature = [super methodSignatureForSelector: aSelector];
    return signature != nil ? signature : [NSMethodSignature signatureWithObjCTypes: "v@:"];
}

- (void)forwardInvocation:(NSInvocation *)anInvocation {
    NSLog(@"Stub called: %@ in %@", NSStringFromSelector([anInvocation selector]), [self class]);
}

@end
