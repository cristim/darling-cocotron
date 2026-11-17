/* Copyright (c) 2006-2007 Christopher J. W. Lloyd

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

#import <Foundation/NSObject.h>
#import <Foundation/NSRange.h>

// an ordered, nonoverlapping set of NSRanges and related value
typedef struct NSRangeEntries NSRangeEntries;

typedef struct {
    NSRangeEntries *self;
    NSUInteger index;
} NSRangeEnumerator;

__attribute__((visibility("hidden"))) NSRangeEntries *
NSCreateRangeToOwnedPointerEntries(NSUInteger capacity);
__attribute__((visibility("hidden"))) NSRangeEntries *
NSCreateRangeToCopiedObjectEntries(NSUInteger capacity);

__attribute__((visibility("hidden"))) void NSFreeRangeEntries(NSRangeEntries *self);
__attribute__((visibility("hidden"))) void NSResetRangeEntries(NSRangeEntries *self);
__attribute__((visibility("hidden"))) NSUInteger NSCountRangeEntries(NSRangeEntries *self);
__attribute__((visibility("hidden"))) void NSRangeEntriesRemoveEntryAtIndex(NSRangeEntries *self,
                                                        NSUInteger index);

__attribute__((visibility("hidden"))) void NSRangeEntryInsert(NSRangeEntries *self, NSRange range,
                                          void *value);
__attribute__((visibility("hidden"))) void *NSRangeEntryAtIndex(NSRangeEntries *self,
                                            NSUInteger index,
                                            NSRange *effectiveRange);
__attribute__((visibility("hidden"))) void *NSRangeEntryAtRange(NSRangeEntries *self,
                                            NSRange range);

__attribute__((visibility("hidden"))) NSRangeEnumerator
NSRangeEntryEnumerator(NSRangeEntries *self);
__attribute__((visibility("hidden"))) BOOL NSNextRangeEnumeratorEntry(NSRangeEnumerator *state,
                                                  NSRange *rangep,
                                                  void **value);

__attribute__((visibility("hidden"))) void NSRangeEntriesExpandAndWipe(NSRangeEntries *self,
                                                   NSRange range,
                                                   NSInteger delta);
__attribute__((visibility("hidden"))) void NSRangeEntriesDivideAndConquer(NSRangeEntries *self,
                                                      NSRange range);
__attribute__((visibility("hidden"))) void NSRangeEntriesDump(NSRangeEntries *self);
__attribute__((visibility("hidden"))) void NSRangeEntriesVerify(NSRangeEntries *self,
                                            NSUInteger length);
