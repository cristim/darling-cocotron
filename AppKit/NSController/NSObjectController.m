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
- (void) _performFetch;
@end

@implementation NSObjectController
+ (void) initialize {
    [self setKeys: [NSArray arrayWithObjects: @"editable", nil]
            triggerChangeNotificationsForDependentKey: @"canAdd"];
    [self setKeys: [NSArray arrayWithObjects: @"editable", nil]
            triggerChangeNotificationsForDependentKey: @"canInsert"];
    [self setKeys: [NSArray arrayWithObjects: @"editable", @"selection", nil]
            triggerChangeNotificationsForDependentKey: @"canRemove"];
    [self setKeys: [NSArray arrayWithObjects: @"content", nil]
            triggerChangeNotificationsForDependentKey: @"contentObject"];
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

        _editable = [coder decodeBoolForKey: @"NSEditable"];
        _automaticallyPreparesContent =
                [coder decodeBoolForKey: @"NSAutomaticallyPreparesContent"];
        // GUESS: nothing public documents the archive keys of an object controller. These two are the keys that
        // _NSManagedProxy (the entity mode proxy of this tree) reads, and a missing key decodes to nil.
        _entityName = [[coder decodeObjectForKey: @"NSEntityName"] copy];
        _fetchPredicate = [[coder decodeObjectForKey: @"NSFetchPredicate"] copy];
        NSLog(@"DIAG %@ initWithCoder: decoded entityName %@ fetchPredicate %@", [self class], _entityName, _fetchPredicate ? @"set" : @"nil");

        _observedKeys = [[NSCountedSet alloc] init];
        _selection =
                [[NSControllerSelectionProxy alloc] initWithController: self];
    }
    return self;
}

- (void) prepareContent {
}

// Documented: with automaticallyPreparesContent and a managed object context the initial content is fetched
// from the context with the fetch predicate; without a context prepareContent creates it.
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
    NSLog(@"DIAG %@ setManagedObjectContext: %@", [self class], context ? NSStringFromClass([context class]) : @"nil");
    if (context != _managedObjectContext) {
        [_managedObjectContext release];
        _managedObjectContext = [context retain];
    }
}

- (NSString *) entityName {
    return _entityName;
}

- (void) setEntityName: (NSString *) name {
    NSLog(@"DIAG %@ setEntityName: %@ (called, entityName was %@)", [self class], name, _entityName);
    if (name != _entityName) {
        [_entityName release];
        _entityName = [name copy];
    }
}

- (NSPredicate *) fetchPredicate {
    return _fetchPredicate;
}

- (void) setFetchPredicate: (NSPredicate *) predicate {
    NSLog(@"DIAG %@ setFetchPredicate: %@ (called)", [self class], predicate ? @"set" : @"nil");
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
- (NSFetchRequest *) defaultFetchRequest {
    if (_entityName == nil || _managedObjectContext == nil)
        [NSException raise: NSInternalInconsistencyException
                    format: @"%@: the default fetch request needs an entity name and a managed object context (entityName %@, managedObjectContext %@)",
                            [self class], _entityName, _managedObjectContext];
    NSEntityDescription *entity = [NSEntityDescription entityForName: _entityName
                                              inManagedObjectContext: _managedObjectContext];
    if (entity == nil)
        [NSException raise: NSInternalInconsistencyException
                    format: @"%@: the managed object context has no entity named %@", [self class], _entityName];
    NSFetchRequest *request = [[[NSFetchRequest alloc] init] autorelease];
    [request setEntity: entity];
    [request setPredicate: _fetchPredicate];
    return request;
}

// GUESS: nothing public documents the single-object case. A controller whose content is an array (array and tree
// controllers) takes the fetched objects as its content; one with a single content object takes the one object, and
// more than one object raises. merge: adds the objects the content does not hold yet, and is ignored by a single
// content object controller (a fetched object replaces its content).
- (BOOL) _holdsMultipleObjects {
    return NO;
}

- (void) _setFetchedObjects: (NSArray *) objects merge: (BOOL) merge {
    if ([self _holdsMultipleObjects]) {
        NSMutableArray *content = [NSMutableArray array];
        if (merge && [_content isKindOfClass: [NSArray class]])
            [content addObjectsFromArray: _content];
        for (id object in objects)
            if (![content containsObject: object])
                [content addObject: object];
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
// execution on the context and the content update. GUESS: a nil request is the default fetch request.
- (BOOL) fetchWithRequest: (NSFetchRequest *) request
                    merge: (BOOL) merge
                    error: (NSError **) error
{
    NSLog(@"DIAG %@ fetchWithRequest: request %@ entityName %@ context %@", [self class], request ? @"given" : @"nil", _entityName, _managedObjectContext ? @"set" : @"nil");
    if (_managedObjectContext == nil)
        [NSException raise: NSInternalInconsistencyException
                    format: @"%@: fetchWithRequest:merge:error: needs a managed object context", [self class]];
    if (request == nil)
        request = [self defaultFetchRequest];
    NSArray *objects = [_managedObjectContext executeFetchRequest: request error: error];
    if (objects == nil)
        return NO;
    [self _setFetchedObjects: objects merge: merge];
    return YES;
}

// Documented: the fetch happens in the next iteration of the run loop. GUESS: a failed fetch raises there
// (the documentation says the error is presented as a sheet), and a missing context or entity name raises at once.
- (void) fetch: (id) sender {
    (void) [self defaultFetchRequest];
    [self performSelector: @selector(_performFetch) withObject: nil afterDelay: 0.0];
}

- (void) _performFetch {
    NSError *error = nil;
    if (![self fetchWithRequest: nil merge: NO error: &error])
        [NSException raise: NSInternalInconsistencyException
                    format: @"%@: fetch: failed: %@", [self class], error];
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
