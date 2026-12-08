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
#include <dlfcn.h>
#include <execinfo.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

// STAGE-ONLY DIAGNOSTIC (lane edtabs, never upstream): log NSAnimationContext groups and completion handlers when EDTABS_SYNCLOG is set.
static void edtabsFormatAnimCtxFrames(char *buf, size_t cap) {
    void *frames[10];
    int n = backtrace(frames, 10);
    size_t pos = (size_t) snprintf(buf, cap, " | frames:");
    for (int i = 1; i < n && pos < cap; i++) {
        Dl_info info;
        const char *name = dladdr(frames[i], &info) && info.dli_fname != NULL ? info.dli_fname : "?";
        const char *base = strrchr(name, '/');
        int w = snprintf(buf + pos, cap - pos, " %s", base != NULL ? base + 1 : name);
        if (w <= 0)
            break;
        pos += (size_t) w;
    }
}

// The documented default duration of an animation group.
static const NSTimeInterval NSAnimationContextDefaultDuration = 0.25;

@implementation NSAnimationContext

- (id) init {
    if ((self = [super init]))
        _duration = NSAnimationContextDefaultDuration;
    return self;
}

- (id) copyWithZone: (NSZone *) zone {
    return [self retain];
}

- (void) dealloc {
    [NS_EXTRA(NSAnimationContext, self)->_completionHandler release];
    [NS_EXTRA(NSAnimationContext, self)->_timingFunction release];
    NS_EXTRA_FREE(NSAnimationContext, self);
    [super dealloc];
}

// The contexts of the groups being run on this thread, innermost last; the base context, which exists
// outside any group, is not on it.
static NSMutableArray *NSAnimationContextStack(void) {
    NSMutableDictionary *threadDictionary = [[NSThread currentThread] threadDictionary];
    NSMutableArray *stack = [threadDictionary objectForKey: @"NSAnimationContextStack"];
    if (stack == nil) {
        stack = [NSMutableArray array];
        [threadDictionary setObject: stack forKey: @"NSAnimationContextStack"];
    }
    return stack;
}

+ (void) runAnimationGroup: (void (^)(NSAnimationContext *context)) changes {
    [self runAnimationGroup: changes completionHandler: nil];
}

+ (void) runAnimationGroup: (void (^)(NSAnimationContext *context)) changes
         completionHandler: (void (^)(void)) completionHandler
{
    static unsigned int edtabsRunGrpCap;
    if (getenv("EDTABS_SYNCLOG") != NULL && __atomic_fetch_add(&edtabsRunGrpCap, 1, __ATOMIC_RELAXED) < 2000) {
        char frames[256];
        edtabsFormatAnimCtxFrames(frames, sizeof frames);
        fprintf(stderr, "EDTABS-ANIMCTX runAnimationGroup hasChanges=%d hasCompletion=%d%s\n",
                changes != nil, completionHandler != nil, frames);
    }
    [self beginGrouping];
    NSAnimationContext *context = [self currentContext];
    [context setDuration: NSAnimationContextDefaultDuration];
    if (completionHandler)
        [context setCompletionHandler: completionHandler];
    if (changes)
        changes(context);
    [self endGrouping];
}

+ (void) beginGrouping {
    NSAnimationContext *outer = [self currentContext];
    NSAnimationContext *context = [[NSAnimationContext alloc] init];
    [context setDuration: [outer duration]];
    [context setTimingFunction: [outer timingFunction]];
    [NSAnimationContextStack() addObject: context];
    static unsigned int edtabsBeginGrpCap;
    if (getenv("EDTABS_SYNCLOG") != NULL && __atomic_fetch_add(&edtabsBeginGrpCap, 1, __ATOMIC_RELAXED) < 2000) {
        char frames[256];
        edtabsFormatAnimCtxFrames(frames, sizeof frames);
        fprintf(stderr, "EDTABS-ANIMCTX beginGrouping ctx=%p depth=%lu dur=%g%s\n",
                (void *) context, (unsigned long) [NSAnimationContextStack() count], (double) [context duration], frames);
    }
    [context release];
}

+ (void) endGrouping {
    NSMutableArray *stack = NSAnimationContextStack();
    if ([stack count] == 0)
        return;
    NSAnimationContext *context = [[stack lastObject] retain];
    [stack removeLastObject];
    // The group's changes have been applied by now; nothing runs after them, so it is over.
    void (^handler)(void) = [[context completionHandler] retain];
    [NS_EXTRA(NSAnimationContext, context)->_completionHandler release];
    NS_EXTRA(NSAnimationContext, context)->_completionHandler = nil;
    static unsigned int edtabsEndGrpCap;
    BOOL trace = getenv("EDTABS_SYNCLOG") != NULL && __atomic_fetch_add(&edtabsEndGrpCap, 1, __ATOMIC_RELAXED) < 2000;
    if (trace)
        fprintf(stderr, "EDTABS-ANIMCTX endGrouping ctx=%p dur=%g allowImplicit=%d hasCompletion=%d\n",
                (void *) context, (double) [context duration], (int) [context allowsImplicitAnimation], handler != nil);
    if (handler) {
        handler();
        if (trace)
            fprintf(stderr, "EDTABS-ANIMCTX completionFired ctx=%p\n", (void *) context);
        [handler release];
    }
    [context release];
}

+ (NSAnimationContext *) currentContext {
    NSMutableArray *stack = NSAnimationContextStack();
    if ([stack count] > 0)
        return [stack lastObject];
    NSMutableDictionary *threadDictionary = [[NSThread currentThread] threadDictionary];
    NSAnimationContext *context = [threadDictionary objectForKey: @"NSAnimationContext"];
    if (context == nil) {
        context = [[[NSAnimationContext alloc] init] autorelease];
        [threadDictionary setObject: context forKey: @"NSAnimationContext"];
    }
    return context;
}

- (void) setCompletionHandler: (void (^)(void)) handler {
    static unsigned int edtabsSetCompCap;
    if (getenv("EDTABS_SYNCLOG") != NULL && __atomic_fetch_add(&edtabsSetCompCap, 1, __ATOMIC_RELAXED) < 2000) {
        char frames[256];
        edtabsFormatAnimCtxFrames(frames, sizeof frames);
        fprintf(stderr, "EDTABS-ANIMCTX setCompletionHandler ctx=%p nonNil=%d%s\n", (void *) self, handler != nil, frames);
    }
    void (^copied)(void) = [handler copy];
    [NS_EXTRA(NSAnimationContext, self)->_completionHandler release];
    NS_EXTRA(NSAnimationContext, self)->_completionHandler = copied;
}

- (void (^)(void)) completionHandler {
    return NS_EXTRA(NSAnimationContext, self)->_completionHandler;
}

- (void) setAllowsImplicitAnimation: (BOOL) allows {
    NS_EXTRA(NSAnimationContext, self)->_allowsImplicitAnimation = allows;
}

- (BOOL) allowsImplicitAnimation {
    return NS_EXTRA(NSAnimationContext, self)->_allowsImplicitAnimation;
}

- (void) setTimingFunction: (CAMediaTimingFunction *) timingFunction {
    [timingFunction retain];
    [NS_EXTRA(NSAnimationContext, self)->_timingFunction release];
    NS_EXTRA(NSAnimationContext, self)->_timingFunction = timingFunction;
}

- (CAMediaTimingFunction *) timingFunction {
    return NS_EXTRA(NSAnimationContext, self)->_timingFunction;
}

- (void) setDuration: (NSTimeInterval) duration {
    _duration = duration;
}

- (NSTimeInterval) duration {
    return _duration;
}

@end
