/* Copyright (c) 2007 Christopher J. W. Lloyd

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
#import <AppKit/NSRaise.h>
#import <AppKit/NSTextList.h>
#import <objc/runtime.h>

NSString *const NSTextListMarkerDecimal = @"{decimal}";
NSString *const NSTextListMarkerDisc = @"{disc}";

@implementation NSTextList

- initWithMarkerFormat: (NSString *) format options: (unsigned) options {
    _markerFormat = [format copy];
    _options = options;
    return self;
}

- (void) dealloc {
    [_markerFormat release];
    [super dealloc];
}

- (NSString *) markerFormat {
    return _markerFormat;
}

- (unsigned) listOptions {
    return _options;
}

- (NSString *) markerForItemNumber: (int) index {
    NSUnimplementedMethod();
    return nil;
}

@end

@implementation NSTextList (MarkerTextAttachment)

// Name observed as an unrecognized selector sent to a list by a guest application while it built a note's list formatting (rung 4
// of the escalation ladder). GUESS (rung 6): a text attachment drawn as the list's marker. Cocotron's list layout does not use it;
// the list keeps it (associated object: subclasses from the system's image keep the instance layout they were built against).
static char markerTextAttachmentKey;

- (id) markerTextAttachment {
    return objc_getAssociatedObject(self, &markerTextAttachmentKey);
}

- (void) setMarkerTextAttachment: (id) attachment {
    objc_setAssociatedObject(self, &markerTextAttachmentKey, attachment, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

@end
