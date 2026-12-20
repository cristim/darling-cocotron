/*
Guest test: the pieces of the TextKit 2 subset that connect a text view to its text layout manager.
- NSTextContainer -textLayoutManager is set by the layout manager's -setTextContainer: (weak) and cleared when it goes away.
- NSTextView -textLayoutManager / -textContentStorage answer from the container; the view keeps the layout manager alive, also after
  the content storage that owned it is gone (and then shows no dangling text storage).
- the text view shows the storage of its content storage even when the layout manager is attached to the content storage after the
  view is made.
- NSTextLayoutManager answers location arithmetic.
- the delegates of a text layout manager and of a text content manager are kept (weakly).

Deletion probes: remove the container back link and the run stops with an unrecognized selector; remove -_darlingKeepTextLayoutManager
and the "keeps the layout manager alive" check fails (the view answers nil once the content storage let go of the manager); remove the
-setTextStorage:nil in -[NSTextLayoutManager _setTextContentManager:] and the dangling-storage check fails.
*/
#import <AppKit/AppKit.h>
#include <stdio.h>

static int failures;
static void expect(BOOL pass, const char *name) {
    fprintf(stderr, "%s %s\n", pass ? "PASS" : "FAIL", name);
    if (!pass) failures++;
}

int main(void) {
    NSAutoreleasePool *outer = [NSAutoreleasePool new];
    NSTextContainer *container = [[NSTextContainer alloc] initWithSize:NSMakeSize(200, 1000)];
    NSTextContentStorage *content = [[NSTextContentStorage alloc] init];
    NSTextLayoutManager *manager = [[NSTextLayoutManager alloc] init];
    NSTextView *view = nil;

    // A weak load answers an autoreleased reference, so each phase has its own pool.
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    [content addTextLayoutManager:manager];
    expect([container textLayoutManager] == nil, "a container without a text layout manager answers nil");
    [manager setTextContainer:container];
    expect([container textLayoutManager] == manager, "setTextContainer: links the container back to the text layout manager");

    view = [[NSTextView alloc] initWithFrame:NSMakeRect(0, 0, 200, 200) textContainer:container];
    expect([view textLayoutManager] == manager, "the text view answers the container's text layout manager");
    expect([view textContentStorage] == content, "the text view answers the content storage of that manager");
    [[content textStorage] replaceCharactersInRange:NSMakeRange(0, 0) withString:@"hello world"];
    expect([view textStorage] == [content textStorage], "the text view shows the storage of its content storage");

    id<NSTextLocation> start = [[manager documentRange] location];
    id<NSTextLocation> after = [manager locationFromLocation:start withOffset:5];
    expect(after != nil && [manager offsetFromLocation:start toLocation:after] == 5, "location and offset arithmetic");

    id delegateObject = [[NSObject alloc] init];
    [manager setDelegate:(id)delegateObject];
    [content setDelegate:(id)delegateObject];
    expect([manager delegate] == delegateObject && [content delegate] == delegateObject, "the delegates of the layout manager and the content manager are kept");
    [pool drain];
    [delegateObject release];
    pool = [NSAutoreleasePool new];
    expect([manager delegate] == nil && [content delegate] == nil, "and are not retained: they read nil once the delegate is gone");
    [pool drain];

    // The content storage lets go of the layout manager; only the view keeps it.
    [content removeTextLayoutManager:manager];
    [manager release];
    pool = [NSAutoreleasePool new];
    expect([view textLayoutManager] != nil, "the text view keeps the layout manager alive");
    [pool drain];

    // The content storage goes away first: the view must not show a dangling text storage.
    [content release];
    pool = [NSAutoreleasePool new];
    expect([view textLayoutManager] != nil && [view textStorage] == nil, "and shows no text storage once the content storage is gone");
    [pool drain];
    [view release];
    pool = [NSAutoreleasePool new];
    expect([container textLayoutManager] == nil, "the container forgets a layout manager that is gone");
    [pool drain];

    // A layout manager attached to its content storage AFTER the text view exists: the view takes that storage.
    NSTextContainer *container2 = [[NSTextContainer alloc] initWithSize:NSMakeSize(200, 1000)];
    NSTextView *view2 = [[NSTextView alloc] initWithFrame:NSMakeRect(0, 0, 200, 200) textContainer:container2];
    NSTextLayoutManager *manager2 = [[NSTextLayoutManager alloc] init];
    [manager2 setTextContainer:container2];
    NSTextContentStorage *content2 = [[NSTextContentStorage alloc] init];
    [content2 addTextLayoutManager:manager2];
    pool = [NSAutoreleasePool new];
    expect([view2 textStorage] != nil && [view2 textStorage] == [content2 textStorage], "a text view takes the storage of a content storage attached after it was made");
    [pool drain];
    [view2 release];
    [manager2 release];
    [content2 release];
    [container2 release];
    [container release];
    fprintf(stderr, "RESULT failures=%d\n", failures);
    [outer drain];
    return failures ? 1 : 0;
}
