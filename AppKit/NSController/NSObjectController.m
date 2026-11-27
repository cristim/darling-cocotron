/* Copyright (c) 2006-2007 Christopher J. W. Lloyd, 2007-2008 Johannes Fortmann

Permission is hereby granted, free of charge, to any person obtaining a copy of
this software and associated documentation files (the "Software"), to deal in
the Software without restriction, including without limitation the rights to
use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of
the Software, and to permit persons to whom the Software is furnished to do so,
subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS
FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR
COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER
IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN
CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */
#import "NSControllerSelectionProxy.h"
#import "NSObservationProxy.h"
#import <AppKit/NSObjectController.h>
#import <Foundation/NSKeyValueObserving.h>
#import <Foundation/NSKeyedArchiver.h>
#import <Foundation/NSSet.h>
#import <Foundation/NSString.h>
#import <CoreData/NSEntityDescription.h>
#import <CoreData/NSFetchRequest.h>
#import <CoreData/NSManagedObjectContext.h>
#import <CoreData/NSManagedObjectModel.h>
#import <CoreData/NSPersistentStoreCoordinator.h>
#import <Foundation/NSPredicate.h>
#import <Foundation/NSComparisonPredicate.h>
#import <Foundation/NSCompoundPredicate.h>
#import <Foundation/NSExpression.h>

@interface NSObjectController (forward)
- (void) _selectionWillChange;
- (void) _selectionDidChange;

@end

// The entity mode state is declared here and not in the public header: the header's other classes
// (NSArrayController, NSTreeController) subclass this one in the same image, and the runtime slides their
// instance variables behind these.
@interface NSObjectController () {
    NSManagedObjectContext *_managedObjectContext;
    NSString *_entityName;
    NSPredicate *_fetchPredicate;
    BOOL _usesLazyFetching;
}
// YES for the controllers whose content is an array of objects (NSArrayController, NSTreeController).
- (BOOL) _holdsMultipleObjects;
- (void) _setFetchedObjects: (NSArray *) objects merge: (BOOL) merge;
- (void) _performFetch: (NSFetchRequest *) request;
@end

@implementation NSObjectController
// Class methods, not +setKeys:triggerChangeNotificationsForDependentKey:, because the guest's Foundation keeps that table per class: a
// subclass with its own +initialize (as an application's may) was never registered.
+ (NSSet *) keyPathsForValuesAffectingCanAdd {
    return [NSSet setWithObject: @"editable"];
}

+ (NSSet *) keyPathsForValuesAffectingCanInsert {
    return [NSSet setWithObject: @"editable"];
}

+ (NSSet *) keyPathsForValuesAffectingCanRemove {
    return [NSSet setWithObjects: @"editable", @"selection", nil];
}

+ (NSSet *) keyPathsForValuesAffectingContentObject {
    return [NSSet setWithObject: @"content"];
}

- (id) init {
    if ((self = [super init])) {
        _selection =
                [[NSControllerSelectionProxy alloc] initWithController: self];
    }
    return self;
}

- (id) initWithContent: (id) content {
    if ((self = [super init])) {
        _objectClassName = @"NSMutableDictionary";

        _editable = YES;
        _automaticallyPreparesContent = NO;

        _observedKeys = [[NSCountedSet alloc] init];
        _selection =
                [[NSControllerSelectionProxy alloc] initWithController: self];
    }

    return self;
}

- initWithCoder: (NSCoder *) coder {
    if ((self = [super init])) {

        _objectClassName =
                [[coder decodeObjectForKey: @"NSObjectClassName"] copy];
        if (_objectClassName == nil)
            _objectClassName = @"NSMutableDictionary";

        if ([coder containsValueForKey: @"NSEditable"])
            _editable = [coder decodeBoolForKey: @"NSEditable"];
        else
            _editable = YES;
        _automaticallyPreparesContent =
                [coder decodeBoolForKey: @"NSAutomaticallyPreparesContent"];
        // The entity name set in Interface Builder; key name as in GNUstep's NSObjectController (libs-gui, LGPL-2.1+).
        if ([coder containsValueForKey: @"NSEntityName"])
            _entityName = [[coder decodeObjectForKey: @"NSEntityName"] copy];
        _observedKeys = [[NSCountedSet alloc] init];
        _selection =
                [[NSControllerSelectionProxy alloc] initWithController: self];
    }
    return self;
}

- (void) prepareContent {
}

// Documented (automaticallyPreparesContent): with a managed object context the initial content is fetched from the context
// with the current fetch predicate; without one prepareContent creates it. GUESS (inference, needs maintainer approval): a
// failed initial fetch raises, which the nib loader reports as an exception in awakeFromNib.
- (void) awakeFromNib {
    if (![self automaticallyPreparesContent])
        return;
    if (_managedObjectContext != nil) {
        NSError *error = nil;
        if (![self fetchWithRequest: nil merge: NO error: &error])
            [NSException raise: NSInternalInconsistencyException
                        format: @"%@: the initial fetch failed: %@", [self class], error];
    } else {
        [self prepareContent];
    }
}

- (id) content {
    return [[_content retain] autorelease];
}

- (void) setContent: (id) value {
    if (value != _content) {
        [self _selectionWillChange];

        [_content release];
        _content = [value retain];

        [self _selectionDidChange];
    }
}

- (void) _setContentWithoutKVO: (id) value {
    if (_content != value) {
        [_content release];
        _content = [value retain];
    }
}

- (NSArray *) selectedObjects {
    // No content means no selected objects; arrayWithObject:nil is not portable.
    if (_content == nil)
        return [NSArray array];
    return [NSArray arrayWithObject: _content];
}

- (id) selection {
    return _selection;
}

- (Class) objectClass {
    return NSClassFromString(_objectClassName);
}

// GUESS (inference, needs maintainer approval): the documentation gives only the initial default, NSMutableDictionary; nil restores it.
- (void) setObjectClass: (Class) objectClass {
    NSString *name = objectClass != Nil ? NSStringFromClass(objectClass) : @"NSMutableDictionary";
    if (![name isEqualToString: _objectClassName]) {
        [_objectClassName release];
        _objectClassName = [name copy];
    }
}

- (id) _defaultNewObject {
    return [[NSClassFromString(_objectClassName) alloc] init];
}

- (id) newObject {
    return [self _defaultNewObject];
}

- (void) _selectionWillChange {
    [self willChangeValueForKey: @"selection"];
    [_selection controllerWillChange];
}

- (void) _selectionDidChange {
    [_selection controllerDidChange];
    [self didChangeValueForKey: @"selection"];
}

- (void) dealloc {
    [_managedObjectContext release];
    [_entityName release];
    [_fetchPredicate release];
    [_selection release];
    [_objectClassName release];
    [_content release];
    [_observedKeys release];
    [super dealloc];
}

- (BOOL) canAdd; {
    return [self isEditable];
}

- (BOOL) canRemove; {
    return [self isEditable] && [[self selectedObjects] count];
}

- (BOOL) isEditable {
    return _editable;
}

- (void) setEditable: (BOOL) value {
    _editable = value;
}

- (BOOL) automaticallyPreparesContent {
    return _automaticallyPreparesContent;
}

- (void) setAutomaticallyPreparesContent: (BOOL) value {
    _automaticallyPreparesContent = value;
}

- (void) addObserver: (NSObject *) observer
          forKeyPath: (NSString *) keyPath
             options: (NSKeyValueObservingOptions) options
             context: (void *) context
{
    [_observedKeys addObject: keyPath];
    [super addObserver: observer
            forKeyPath: keyPath
               options: options
               context: context];
}

- (void) removeObserver: (NSObject *) observer
             forKeyPath: (NSString *) keyPath
{
    [_observedKeys removeObject: keyPath];
    [super removeObserver: observer forKeyPath: keyPath];
}

#pragma mark Core Data support

- (NSManagedObjectContext *) managedObjectContext {
    return _managedObjectContext;
}

- (void) setManagedObjectContext: (NSManagedObjectContext *) context {
    if (context != _managedObjectContext) {
        [_managedObjectContext release];
        _managedObjectContext = [context retain];
    }
}

- (NSString *) entityName {
    return _entityName;
}

- (void) setEntityName: (NSString *) name {
    if (name != _entityName) {
        [_entityName release];
        _entityName = [name copy];
    }
}

- (NSPredicate *) fetchPredicate {
    return _fetchPredicate;
}

- (void) setFetchPredicate: (NSPredicate *) predicate {
    if (predicate != _fetchPredicate) {
        [_fetchPredicate release];
        _fetchPredicate = [predicate copy];
    }
}

// Documented as an efficiency setting only. GUESS: the flag is kept and fetches still read everything in one request;
// the batching it enables (and the batch size default com.apple.CocoaBindings.LazyFetchBatchSize) is not implemented.
- (BOOL) usesLazyFetching {
    return _usesLazyFetching;
}

- (void) setUsesLazyFetching: (BOOL) flag {
    _usesLazyFetching = flag;
}

// GUESS (the documentation does not say): no entity name, no context or an entity the context's model does not
// have raises; the default request is not made up.
// The entity the default fetch request fetches: the entity name, else (GUESS) the entity of the model that uses the
// controller's object class when that is an NSManagedObject subclass; nil when there is none.
static void collectPredicateKeyPaths(NSPredicate *predicate, NSMutableSet *keyPaths);

static void collectExpressionKeyPaths(NSExpression *expression, NSMutableSet *keyPaths) {
    switch ([expression expressionType]) {
    case NSKeyPathExpressionType:
        [keyPaths addObject: [expression keyPath]];
        break;
    case NSFunctionExpressionType:
        collectExpressionKeyPaths([expression operand], keyPaths);
        for (NSExpression *argument in [expression arguments])
            collectExpressionKeyPaths(argument, keyPaths);
        break;
    default:
        break;
    }
}

static void collectPredicateKeyPaths(NSPredicate *predicate, NSMutableSet *keyPaths) {
    if ([predicate isKindOfClass: [NSCompoundPredicate class]]) {
        for (NSPredicate *subpredicate in [(NSCompoundPredicate *) predicate subpredicates])
            collectPredicateKeyPaths(subpredicate, keyPaths);
    } else if ([predicate isKindOfClass: [NSComparisonPredicate class]]) {
        collectExpressionKeyPaths([(NSComparisonPredicate *) predicate leftExpression], keyPaths);
        collectExpressionKeyPaths([(NSComparisonPredicate *) predicate rightExpression], keyPaths);
    }
}

// GUESS (not documented): with neither an entity name nor an object class, the entity is the one concrete entity of the
// model that has every property the fetch predicate starts a key path with; nil when none or several do.
- (NSString *) _entityNameInferredFromFetchPredicate {
    NSManagedObjectContext *context = [self managedObjectContext];
    NSPredicate *predicate = [self fetchPredicate];
    if (context == nil || predicate == nil)
        return nil;
    NSMutableSet *keyPaths = [NSMutableSet set];
    collectPredicateKeyPaths(predicate, keyPaths);
    NSMutableSet *heads = [NSMutableSet set];
    for (NSString *keyPath in keyPaths)
        [heads addObject: [[keyPath componentsSeparatedByString: @"."] objectAtIndex: 0]];
    if ([heads count] == 0)
        return nil;
    NSString *found = nil;
    for (NSEntityDescription *candidate in [[[context persistentStoreCoordinator] managedObjectModel] entities]) {
        if ([candidate isAbstract])
            continue;
        BOOL hasAll = YES;
        for (NSString *head in heads)
            if ([[candidate propertiesByName] objectForKey: head] == nil)
                hasAll = NO;
        if (!hasAll)
            continue;
        if (found != nil)
            return nil;
        found = [candidate name];
    }
    return found;
}

- (NSString *) _defaultEntityName {
    // Through the accessors: a subclass may answer them itself (an application whose list controller returns its
    // entity name) rather than have them set.
    NSString *name = [self entityName];
    NSManagedObjectContext *context = [self managedObjectContext];
    if (name != nil || context == nil)
        return name;
    NSManagedObjectModel *model = [[context persistentStoreCoordinator] managedObjectModel];
    for (NSEntityDescription *candidate in [model entities]) {
        if (_objectClassName != nil && [[candidate managedObjectClassName] isEqualToString: _objectClassName])
            return [candidate name];
    }
    return [self _entityNameInferredFromFetchPredicate];
}

- (NSFetchRequest *) defaultFetchRequest {
    NSString *entityName = [self _defaultEntityName];
    NSManagedObjectContext *context = [self managedObjectContext];
    if (entityName == nil || context == nil)
        [NSException raise: NSInternalInconsistencyException
                    format: @"%@: the default fetch request needs an entity name and a managed object context (entityName %@, object class %@, managedObjectContext %@)",
                            [self class], [self entityName], _objectClassName, context];
    NSEntityDescription *entity = [NSEntityDescription entityForName: entityName
                                              inManagedObjectContext: context];
    if (entity == nil)
        [NSException raise: NSInternalInconsistencyException
                    format: @"%@: the managed object context has no entity named %@", [self class], entityName];
    NSFetchRequest *request = [[[NSFetchRequest alloc] init] autorelease];
    [request setEntity: entity];
    [request setPredicate: [self fetchPredicate]];
    return request;
}

// Documented (fetch(with:merge:)): merge:YES merges the existing content with the fetch result, merge:NO replaces the whole
// content, and a nil request is the default fetch request. GUESS (not in the public documentation, inference only, needs
// maintainer approval): the content shape and the merge rule. A controller whose content is an array (array and tree
// controllers) takes the fetched objects as its content; a merge keeps the existing content (an array, an NSSet or a single
// object) and adds the fetched objects it does not hold yet. An NSSet can only be held by an NSTreeController:
// NSArrayController's setContent: (existing behaviour) wraps any non-array into a one-element array, so there the set is one
// element. A controller with one content object takes the one fetched object (merge does not apply) and raises for more than
// one.
- (BOOL) _holdsMultipleObjects {
    return NO;
}

- (void) _setFetchedObjects: (NSArray *) objects merge: (BOOL) merge {
    if ([self _holdsMultipleObjects]) {
        NSMutableArray *content = [NSMutableArray array];
        if (merge && _content != nil) {
            if ([_content isKindOfClass: [NSArray class]])
                [content addObjectsFromArray: _content];
            else if ([_content isKindOfClass: [NSSet class]])
                [content addObjectsFromArray: [_content allObjects]];
            else
                [content addObject: _content];
            NSMutableSet *held = [NSMutableSet setWithArray: content];
            for (id object in objects)
                if (![held containsObject: object]) {
                    [held addObject: object];
                    [content addObject: object];
                }
        } else {
            [content addObjectsFromArray: objects];
        }
        [self setContent: content];
        return;
    }
    if ([objects count] > 1)
        [NSException raise: NSInternalInconsistencyException
                    format: @"%@ holds one content object and the fetch returned %lu", [self class],
                            (unsigned long) [objects count]];
    [self setContent: [objects count] ? [objects objectAtIndex: 0] : nil];
}

// Documented: "performs a number of actions that you cannot reproduce"; the ones here are the request, the
// execution on the context and the content update.
- (BOOL) fetchWithRequest: (NSFetchRequest *) request
                    merge: (BOOL) merge
                    error: (NSError **) error
{
    if ([self managedObjectContext] == nil)
        [NSException raise: NSInternalInconsistencyException
                    format: @"%@: fetchWithRequest:merge:error: needs a managed object context", [self class]];
    if (request == nil) {
        // GUESS: with no entity to derive the default request from there is nothing to fetch, as for an application that
        // sets only the context and supplies its content another way (Notes' note lists): empty content, not a failure.
        if ([self _defaultEntityName] == nil) {
            [self _setFetchedObjects: [NSArray array] merge: merge];
            return YES;
        }
        request = [self defaultFetchRequest];
    }
    NSArray *objects = [[self managedObjectContext] executeFetchRequest: request error: error];
    if (objects == nil)
        return NO;
    [self _setFetchedObjects: objects merge: merge];
    return YES;
}

// Documented: the fetch happens in the next iteration of the run loop, and its error is presented as a sheet. GUESS (inference,
// needs maintainer approval): fetch: replaces the content (merge:NO), and a missing context or entity name raises at once.
// NOT implemented: presenting the error (this tree has presentError: only on NSDocument). A failed fetch is logged with the
// controller and the NSError and the content is left as it was; it does not raise, because an exception out of the run loop
// timer callout would leave the one-shot timer scheduled and marked firing, so it would never be invalidated. Any exception
// the deferred fetch raises (the context cleared before the turn, several objects for a single content object controller) is
// logged by name and reason for the same reason. The request is built at the call: a context or entity name changed before the
// turn still runs the old request.
- (void) fetch: (id) sender {
    NSFetchRequest *request = [self defaultFetchRequest];
    [self performSelector: @selector(_performFetch:) withObject: request afterDelay: 0.0];
}

- (void) _performFetch: (NSFetchRequest *) request {
    @try {
        NSError *error = nil;
        if (![self fetchWithRequest: request merge: NO error: &error])
            NSLog(@"%@: fetch: failed, the error is not presented and the content is left as it was: %@", [self class], error);
    } @catch (NSException *exception) {
        NSLog(@"%@: fetch: raised %@, the content is left as it was: %@", [self class], [exception name], [exception reason]);
    }
}

- (id) _observedKeys {
    return _observedKeys;
}

- (id) _contentObject {
    return [self content];
}

- (void) _setContentObject: (id) val {
    [self setContent: val];
}
@end
