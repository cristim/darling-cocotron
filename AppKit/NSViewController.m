#import <AppKit/NSNib.h>
#import <AppKit/NSNibLoading.h>
#import <AppKit/NSRaise.h>
#import <AppKit/NSStoryboard-Private.h>
#import <AppKit/NSView.h>
#import <AppKit/NSViewController.h>

@interface NSView (NSViewControllerResponderChain) // defined in NSView.m
- (void) _darlingSetViewController: (NSResponder *) controller;
- (void) _darlingClearViewController: (NSResponder *) controller;
@end

@implementation NSViewController

@synthesize identifier = _identifier;

- (instancetype) init {
    return [self initWithNibName: nil bundle: nil];
}

- initWithNibName: (NSString *) name bundle: (NSBundle *) bundle {
    _nibName = [name copy];
    _nibBundle = [bundle retain];
    return self;
}

- initWithCoder: (NSCoder *) coder {
    if ([coder allowsKeyedCoding]) {
        _nibName = [[coder decodeObjectForKey: @"NSNibName"] copy];
        _title = [[coder decodeObjectForKey: @"NSTitle"] copy];
        NSString *bundleIdentifier =
                [coder decodeObjectForKey: @"NSNibBundleIdentifier"];
        if (bundleIdentifier != nil)
            _nibBundle = [NSBundle bundleWithIdentifier: bundleIdentifier];
        _storyboard = [[NSStoryboard _instantiatingStoryboard] retain];

        // The objects the view's nib asks its loader for. The controller itself is usually one of them;
        // it is stored as NSNull so the table does not retain its owner.
        NSDictionary *external = [coder decodeObjectForKey: @"NSExternalObjectsTableForViewLoading"];
        if ([external isKindOfClass: [NSDictionary class]]) {
            NSMutableDictionary *table = [NSMutableDictionary dictionaryWithCapacity: [external count]];

            for (id key in external) {
                id object = [external objectForKey: key];
                [table setObject: object == self ? (id) [NSNull null] : object forKey: key];
            }
            _externalObjectsTableForViewLoading = [table retain];
        }
    }

    return self;
}

- (void) dealloc {
    [_view _darlingClearViewController: self];
    [_identifier release];
    [_storyboard release];
    [_externalObjectsTableForViewLoading release];
    for (NSViewController *child in _childViewControllers)
        child->_parentViewController = nil;
    [_childViewControllers release];

    [super dealloc];
}

- (NSSize) preferredContentSize {
    return _preferredContentSize;
}

- (void) setPreferredContentSize: (NSSize) size {
    _preferredContentSize = size;
}

- (NSString *) nibName {
    return _nibName;
}

- (NSBundle *) nibBundle {
    return _nibBundle;
}

- (NSStoryboard *) storyboard {
    return _storyboard;
}

- (NSView *) view {
    if (_view == nil) {
        [self loadView];
        if (_view != nil)
            [self viewDidLoad];
    }

    return _view;
}

- (void) viewDidLoad {
}

- (void) viewWillAppear {
}

- (void) viewDidAppear {
}

- (void) viewWillDisappear {
}

- (void) viewDidDisappear {
}

- (BOOL) isViewLoaded {
    return _view != nil;
}

- (void) loadViewIfNeeded {
    (void)[self view];
}

- (NSString *) title {
    return _title;
}

- representedObject {
    return _representedObject;
}

- (void) setRepresentedObject: object {
    object = [object retain];
    [_representedObject release];
    _representedObject = object;
}

- (void) setTitle: (NSString *) value {
    value = [value retain];
    [_title release];
    _title = value;
}

- (void) setView: (NSView *) value {
    value = [value retain];
    [_view _darlingClearViewController: self];
    [_view release];
    _view = value;
    [_view _darlingSetViewController: self];
}

// The responder chain stays acyclic. Apps written before view controllers joined the chain wire it themselves
// (self.nextResponder = self.view.nextResponder; self.view.nextResponder = self); the view's next responder is now the controller,
// so the first assignment would make the controller its own next responder and every action search would loop.
- (void) setNextResponder: (NSResponder *) responder {
    NSUInteger hops = 0;
    for (NSResponder *candidate = responder; candidate != nil && hops < 10000; candidate = [candidate nextResponder], hops++)
        if (candidate == self)
            return;
    [super setNextResponder: responder];
}

- (NSArray *) childViewControllers {
    return _childViewControllers ? [[_childViewControllers copy] autorelease]
                                 : [NSArray array];
}

- (void) setChildViewControllers: (NSArray *) children {
    while ([_childViewControllers count] > 0)
        [self removeChildViewControllerAtIndex:
                      [_childViewControllers count] - 1];
    for (NSViewController *child in children)
        [self addChildViewController: child];
}

- (NSViewController *) parentViewController {
    return _parentViewController;
}

- (void) addChildViewController: (NSViewController *) child {
    [self insertChildViewController: child
                            atIndex: [_childViewControllers count]];
}

- (void) insertChildViewController: (NSViewController *) child
                           atIndex: (NSInteger) index
{
    if (child == nil || index < 0 ||
        index > (NSInteger) [_childViewControllers count])
        [NSException raise: NSInvalidArgumentException
                    format: @"-[%@ %@] invalid child %@ or index %ld",
                            [self class], NSStringFromSelector(_cmd), child,
                            (long) index];

    [child retain];
    if ([child parentViewController] != nil)
        [child removeFromParentViewController];
    if (_childViewControllers == nil)
        _childViewControllers = [[NSMutableArray alloc] init];
    [_childViewControllers insertObject: child atIndex: index];
    child->_parentViewController = self;
    [child release];
}

- (void) removeChildViewControllerAtIndex: (NSInteger) index {
    if (index < 0 || index >= (NSInteger) [_childViewControllers count])
        [NSException raise: NSRangeException
                    format: @"-[%@ %@] index %ld out of bounds", [self class],
                            NSStringFromSelector(_cmd), (long) index];

    NSViewController *child = [_childViewControllers objectAtIndex: index];
    child->_parentViewController = nil;
    [_childViewControllers removeObjectAtIndex: index];
}

- (void) removeFromParentViewController {
    NSViewController *parent = _parentViewController;
    if (parent == nil)
        return;
    NSUInteger index = [parent->_childViewControllers indexOfObjectIdenticalTo: self];
    if (index != NSNotFound)
        [parent removeChildViewControllerAtIndex: index];
}

- (void) loadView {
    NSString *name = [self nibName];
    NSBundle *bundle = [self nibBundle];

    if (bundle == nil)
        bundle = [NSBundle bundleForClass: [self class]];
    if (bundle == nil)
        bundle = [NSBundle mainBundle];

    // Since OS X 10.10 a nil nibName means the nib named after the class.
    BOOL named = name != nil;
    if (!named)
        name = NSStringFromClass([self class]);

    // A storyboard scene's view is archived in its own nib inside the storyboard.
    NSString *path = [_storyboard _pathForNibNamed: name];
    if (path == nil)
        path = [bundle pathForResource: name ofType: @"nib"];
    if (path == nil && bundle != [NSBundle mainBundle])
        path = [[NSBundle mainBundle] pathForResource: name ofType: @"nib"];
    if (path == nil && !named) {
        // macOS 14+: a nib-less NSViewController defaults to an empty NSView.
        [self setView: [[[NSView alloc] initWithFrame: NSZeroRect] autorelease]];
        return;
    }

    NSMutableDictionary *nameTable = [NSMutableDictionary dictionaryWithObject: self forKey: NSNibOwner];

    for (id key in _externalObjectsTableForViewLoading) {
        id object = [_externalObjectsTableForViewLoading objectForKey: key];
        [nameTable setObject: object == [NSNull null] ? self : object forKey: key];
    }

    if (path == nil)
        NSLog(@"NSViewController unable to find nib named %@, bundle=%@", name,
              bundle);

    [bundle loadNibFile: path externalNameTable: nameTable withZone: NULL];
}

- (void) discardEditing {
    NSUnimplementedMethod();
}

- (BOOL) commitEditing {
    NSUnimplementedMethod();
    return NO;
}

- (void) commitEditingWithDelegate: delegate
                 didCommitSelector: (SEL) didCommitSelector
                       contextInfo: (void *) contextInfo
{
    NSUnimplementedMethod();
}

@end
