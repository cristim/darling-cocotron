/* Copyright (c) 2007 Christopher J. W. Lloyd

 Permission is hereby granted, free of charge, to any person obtaining a copy of
 this software and associated documentation files (the "Software"), to deal in
 the Software without restriction, including without limitation the rights to
 use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies
 of the Software, and to permit persons to whom the Software is furnished to do
 so, subject to the following conditions:

 The above copyright notice and this permission notice shall be included in all
 copies or substantial portions of the Software.

 THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
 IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
 FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
 AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
 LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
 OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
 SOFTWARE. */

#import <AppKit/NSAnimationContext.h>
#import <Foundation/NSThread.h>

// The documented default duration of an animation group.
static const NSTimeInterval NSAnimationContextDefaultDuration = 0.25;

static NSString *const NSAnimationContextKey = @"NSAnimationContext";
static NSString *const NSAnimationContextStackKey = @"NSAnimationContextStack";

@implementation NSAnimationContext

- (void) dealloc {
    [_timingFunction release];
    [_completionHandler release];
    [super dealloc];
}

- (id) init {
    if ((self = [super init]))
        _duration = NSAnimationContextDefaultDuration;
    return self;
}

- (id) copyWithZone: (NSZone *) zone {
    return [self retain];
}

+ (void) runAnimationGroup: (void (^)(NSAnimationContext *context)) changes
         completionHandler: (void (^)(void)) completionHandler
{
    [self beginGrouping];
    @try {
        if (changes)
            changes([self currentContext]);
    } @finally {
        [self endGrouping];
    }
    if (completionHandler)
        completionHandler();
}

+ (void) runAnimationGroup: (void (NS_NOESCAPE ^)(NSAnimationContext *_Nonnull context))
                                   changes
{
    [self runAnimationGroup: changes completionHandler: nil];
}

+ (void) beginGrouping {
    NSMutableDictionary *threadDictionary = [[NSThread currentThread] threadDictionary];
    NSMutableArray *stack = [threadDictionary objectForKey: NSAnimationContextStackKey];
    if (stack == nil) {
        stack = [NSMutableArray array];
        [threadDictionary setObject: stack forKey: NSAnimationContextStackKey];
    }
    NSAnimationContext *context = [[NSAnimationContext alloc] init];
    [stack addObject: context];
    [context release];
}

+ (void) endGrouping {
    NSMutableDictionary *threadDictionary = [[NSThread currentThread] threadDictionary];
    NSMutableArray *stack = [threadDictionary objectForKey: NSAnimationContextStackKey];
    if ([stack count] == 0)
        return;
    NSAnimationContext *context = [[stack lastObject] retain];
    [stack removeLastObject];
    void (^handler)(void) = [[context completionHandler] retain];
    [context release];
    if (handler != nil) {
        handler();
        [handler release];
    }
}

+ (NSAnimationContext *) currentContext {
    NSMutableDictionary *threadDictionary = [[NSThread currentThread] threadDictionary];
    NSMutableArray *stack = [threadDictionary objectForKey: NSAnimationContextStackKey];
    if ([stack count] > 0)
        return [stack lastObject];
    NSAnimationContext *context = [threadDictionary objectForKey: NSAnimationContextKey];
    if (context == nil) {
        context = [[[NSAnimationContext alloc] init] autorelease];
        [threadDictionary setObject: context forKey: NSAnimationContextKey];
    }
    return context;
}

- (void) setDuration: (NSTimeInterval) duration {
    _duration = duration;
}

- (NSTimeInterval) duration {
    return _duration;
}

- (void) setAllowsImplicitAnimation: (BOOL) flag {
    _allowsImplicitAnimation = flag;
}

- (BOOL) allowsImplicitAnimation {
    return _allowsImplicitAnimation;
}

- (CAMediaTimingFunction *) timingFunction {
    return _timingFunction;
}

- (void) setTimingFunction: (CAMediaTimingFunction *) function {
    if (_timingFunction != function) {
        [_timingFunction release];
        _timingFunction = [function retain];
    }
}

- (void (^)(void)) completionHandler {
    return _completionHandler;
}

- (void) setCompletionHandler: (void (^)(void)) completionHandler {
    if (_completionHandler != completionHandler) {
        [_completionHandler release];
        _completionHandler = [completionHandler copy];
    }
}

@end
