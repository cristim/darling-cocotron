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

@interface NSTextList (MarkerTextAttachment)
- (id) markerTextAttachment;
@end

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

static NSString *letterMarker(NSInteger number, BOOL upper) {
    NSMutableString *result = [NSMutableString string];
    while (number > 0) {
        number--;
        [result insertString: [NSString stringWithFormat: @"%c", (char) ((upper ? 'A' : 'a') + number % 26)] atIndex: 0];
        number /= 26;
    }
    return result;
}

static NSString *romanMarker(NSInteger number, BOOL upper) {
    static const int values[] = {1000, 900, 500, 400, 100, 90, 50, 40, 10, 9, 5, 4, 1};
    static const char *const symbols[] = {"M", "CM", "D", "CD", "C", "XC", "L", "XL", "X", "IX", "V", "IV", "I"};
    NSMutableString *result = [NSMutableString string];
    for (int i = 0; i < 13; i++)
        while (number >= values[i]) {
            [result appendString: [NSString stringWithUTF8String: symbols[i]]];
            number -= values[i];
        }
    return upper ? result : [result lowercaseString];
}

// The marker a format token stands for. The bullet glyphs are a GUESS (rung 6): the documentation names the markers
// ({disc}, {circle}, ...) but not their glyphs.
static NSString *markerForToken(NSString *token, NSInteger number) {
    if ([token isEqualToString: @"decimal"])
        return [NSString stringWithFormat: @"%ld", (long) number];
    if ([token isEqualToString: @"lower-alpha"] || [token isEqualToString: @"lower-latin"])
        return letterMarker(number, NO);
    if ([token isEqualToString: @"upper-alpha"] || [token isEqualToString: @"upper-latin"])
        return letterMarker(number, YES);
    if ([token isEqualToString: @"lower-roman"])
        return romanMarker(number, NO);
    if ([token isEqualToString: @"upper-roman"])
        return romanMarker(number, YES);
    if ([token isEqualToString: @"lower-hexadecimal"])
        return [NSString stringWithFormat: @"%lx", (long) number];
    if ([token isEqualToString: @"upper-hexadecimal"])
        return [NSString stringWithFormat: @"%lX", (long) number];
    if ([token isEqualToString: @"octal"])
        return [NSString stringWithFormat: @"%lo", (long) number];
    if ([token isEqualToString: @"disc"])
        return @"\u2022";
    if ([token isEqualToString: @"circle"])
        return @"\u25E6";
    if ([token isEqualToString: @"square"])
        return @"\u25AA";
    if ([token isEqualToString: @"hyphen"])
        return @"\u2043";
    if ([token isEqualToString: @"diamond"])
        return @"\u25C6";
    if ([token isEqualToString: @"box"])
        return @"\u25AB";
    if ([token isEqualToString: @"check"])
        return @"\u2713";
    return nil;
}

// The format with its {token} replaced by the marker for the item number; a format without a known token is returned as is.
- (NSString *) markerForItemNumber: (int) number {
    NSRange open = [_markerFormat rangeOfString: @"{"];
    if (open.location == NSNotFound)
        return _markerFormat;
    NSRange close = [_markerFormat rangeOfString: @"}" options: 0
                                           range: NSMakeRange(NSMaxRange(open), [_markerFormat length] - NSMaxRange(open))];
    if (close.location == NSNotFound)
        return _markerFormat;
    NSRange tokenRange = NSMakeRange(NSMaxRange(open), close.location - NSMaxRange(open));
    NSString *marker = markerForToken([_markerFormat substringWithRange: tokenRange], number);
    if (marker == nil)
        return _markerFormat;
    return [_markerFormat stringByReplacingCharactersInRange: NSMakeRange(open.location, NSMaxRange(close) - open.location)
                                                  withString: marker];
}

// GUESS (rung 6): lists are equal when their format and options are, so the paragraphs of one list are counted together even
// when an app gave each paragraph its own list object (as RTF reading does).
- (BOOL) isEqual: (id) other {
    if (other == self)
        return YES;
    if (![other isKindOfClass: [NSTextList class]])
        return NO;
    // NSParagraphStyle compares its lists with isEqual:, so lists with different marker attachments (two checklist items) must differ.
    return [_markerFormat isEqualToString: [other markerFormat]] && _options == [other listOptions] &&
           [self markerTextAttachment] == [other markerTextAttachment];
}

- (NSUInteger) hash {
    // Not the marker attachment: it is set after the list is in the paragraph styles and sets, and would change the hash then.
    return [_markerFormat hash] ^ _options;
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
