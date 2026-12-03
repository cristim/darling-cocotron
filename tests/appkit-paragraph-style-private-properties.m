#import <AppKit/AppKit.h>
#include <stdio.h>

// QUIRK test (inference tier): the private paragraph style properties SwiftUI sets are stored, survive copy and
// mutableCopy, take part in isEqual: and in keyed archiving.
#define CHECK(c) do { if (!(c)) { printf("FAIL line %d: %s\n", __LINE__, #c); failures++; } } while (0)

@interface NSMutableParagraphStyle (Private)
@property NSInteger compositionLanguage;
@property BOOL fullyJustified, spansAllLines;
@property NSLineBreakMode secondaryLineBreakMode;
@end
@interface NSParagraphStyle (PrivateRead)
@property (readonly) NSInteger compositionLanguage;
@property (readonly) BOOL fullyJustified, spansAllLines;
@property (readonly) NSLineBreakMode secondaryLineBreakMode;
@end

int main(void) {
    int failures = 0;
    @autoreleasepool {
        NSMutableParagraphStyle *style = [[NSMutableParagraphStyle new] autorelease];
        CHECK(style.compositionLanguage == 0 && !style.fullyJustified && !style.spansAllLines && style.secondaryLineBreakMode == 0);
        NSParagraphStyle *plain = [[style copy] autorelease];
        style.compositionLanguage = 7; style.fullyJustified = YES; style.spansAllLines = YES; style.secondaryLineBreakMode = NSLineBreakByTruncatingTail;
        CHECK(style.compositionLanguage == 7 && style.fullyJustified && style.spansAllLines && style.secondaryLineBreakMode == NSLineBreakByTruncatingTail);
        NSParagraphStyle *frozen = [[style copy] autorelease];
        CHECK(frozen.compositionLanguage == 7 && frozen.fullyJustified && frozen.spansAllLines && frozen.secondaryLineBreakMode == NSLineBreakByTruncatingTail);
        CHECK(![frozen isEqual:plain] && [frozen isEqual:style]);
        NSMutableParagraphStyle *again = [[frozen mutableCopy] autorelease];
        CHECK(again.compositionLanguage == 7 && again.spansAllLines);
        NSData *data = [NSKeyedArchiver archivedDataWithRootObject:frozen requiringSecureCoding:NO error:NULL];
        NSParagraphStyle *back = [NSKeyedUnarchiver unarchivedObjectOfClass:[NSParagraphStyle class] fromData:data error:NULL];
        CHECK(back != nil && back.compositionLanguage == 7 && back.fullyJustified && back.spansAllLines && back.secondaryLineBreakMode == NSLineBreakByTruncatingTail);
    }
    if (failures == 0) printf("PASS: paragraph style private properties\n");
    return failures ? 1 : 0;
}
