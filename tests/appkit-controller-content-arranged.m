// Copyright (C) 2026 Lubos Dolezel
//
// The arranged objects of NSTreeController and NSArrayController inside a key-value observing
// callback for the controller's "content":
//  - they already hold the new content, whether or not they were read before the change, and
//    after a second change they hold the second content;
//  - the callback is called once per change.
// Black-box observation: macOS 26.1 (arm64), probe P32: the tree controller's arrangedObjects
// childNodes count 1 and the array controller's arrangedObjects count 2 inside the callback and
// after it, in all four cases of reading or not reading them first, one callback per change.
#import <AppKit/AppKit.h>
#include <stdio.h>

static int failures;
#define CHECK(...) do { if (!(__VA_ARGS__)) { printf("FAIL %d: %s\n", __LINE__, #__VA_ARGS__); failures++; } } while (0)

// Records the arranged count seen by each "content" callback
@interface ContentObserver : NSObject {
@public
    int calls;
    NSInteger arrangedInside;
}
@end

@implementation ContentObserver
- (void) observeValueForKeyPath: (NSString *) keyPath ofObject: (id) object change: (NSDictionary *) change context: (void *) context {
    calls++;
    if ([object isKindOfClass: [NSTreeController class]])
        arrangedInside = [[[object arrangedObjects] childNodes] count];
    else
        arrangedInside = [[object arrangedObjects] count];
}
@end

static NSMutableDictionary *item(NSString *name) {
    return [NSMutableDictionary dictionaryWithObjectsAndKeys: name, @"name", [NSMutableArray array], @"children", nil];
}

static NSMutableArray *items(NSUInteger count) {
    NSMutableArray *array = [NSMutableArray array];
    for (NSUInteger i = 0; i < count; i++)
        [array addObject: item([NSString stringWithFormat: @"i%lu", (unsigned long) i])];
    return array;
}

static NSInteger arrangedCount(id controller) {
    if ([controller isKindOfClass: [NSTreeController class]])
        return [[[controller arrangedObjects] childNodes] count];
    return [[controller arrangedObjects] count];
}

static id newController(BOOL tree) {
    id controller = tree ? [[NSTreeController alloc] init] : [[NSArrayController alloc] init];
    if (tree)
        [controller setChildrenKeyPath: @"children"];
    [controller setContent: [NSMutableArray array]];
    return controller;
}

// Sets content of newCount items on a controller that held none, observing "content" with new and old values
static void checkFirstChange(BOOL tree, BOOL readFirst, NSUInteger newCount) {
    id controller = newController(tree);
    if (readFirst)
        CHECK(arrangedCount(controller) == 0);
    ContentObserver *observer = [[ContentObserver alloc] init];
    [controller addObserver: observer forKeyPath: @"content"
                    options: NSKeyValueObservingOptionNew | NSKeyValueObservingOptionOld context: NULL];
    [controller setContent: items(newCount)];
    [controller removeObserver: observer forKeyPath: @"content"];

    CHECK(observer->calls == 1);
    CHECK(observer->arrangedInside == (NSInteger) newCount);
    CHECK(arrangedCount(controller) == (NSInteger) newCount);
    [observer release];
    [controller release];
}

// Changes non-empty content to a different non-empty content: the callback sees the second one
static void checkSecondChange(BOOL tree) {
    id controller = newController(tree);
    [controller setContent: items(2)];
    CHECK(arrangedCount(controller) == 2);
    ContentObserver *observer = [[ContentObserver alloc] init];
    [controller addObserver: observer forKeyPath: @"content"
                    options: NSKeyValueObservingOptionNew | NSKeyValueObservingOptionOld context: NULL];
    [controller setContent: items(3)];
    CHECK(observer->calls == 1);
    CHECK(observer->arrangedInside == 3);
    [controller setContent: items(1)];
    CHECK(observer->calls == 2);
    CHECK(observer->arrangedInside == 1);
    [controller removeObserver: observer forKeyPath: @"content"];
    [observer release];
    [controller release];
}

int main(void) {
    setvbuf(stdout, NULL, _IONBF, 0);
    @autoreleasepool {
        // Probe P32 cases 1 and 2: tree, one new item, arranged objects read before or not
        checkFirstChange(YES, YES, 1);
        checkFirstChange(YES, NO, 1);
        // Cases 3 and 4: array, two new items
        checkFirstChange(NO, YES, 2);
        checkFirstChange(NO, NO, 2);
        checkSecondChange(YES);
        checkSecondChange(NO);
    }

    if (failures)
        printf("FAIL: %d check(s) failed\n", failures);
    else
        printf("PASS\n");
    return failures ? 1 : 0;
}
