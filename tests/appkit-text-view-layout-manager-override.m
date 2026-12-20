/*
Guest test: Cocotron's NSTextView and NSLayoutManager read the layout manager through a private accessor, never through the public
-layoutManager of the text view or its container. A TextKit 2 text view of an application overrides -layoutManager with an assertion
("access to the layoutManager is restricted"), so Cocotron's own code must not call it. The subclasses here count the calls.

Deletion probe: change a use of -_darlingLayoutManager in NSTextView.m back to -layoutManager (also the self.layoutManager of the undo
records) and the phase that reaches it reports FAIL with the call counts. Not covered (they need a window or a graphics context):
the drawing sites (-drawRect:, glyph drawing) and the ruler markers.
*/
#import <AppKit/AppKit.h>
#include <stdio.h>

static int viewCalls, containerCalls;

@interface CountingContainer : NSTextContainer @end
@implementation CountingContainer
- (NSLayoutManager *)layoutManager { containerCalls++; return [super layoutManager]; }
@end

@interface CountingView : NSTextView @end
@implementation CountingView
- (NSLayoutManager *)layoutManager { viewCalls++; return [super layoutManager]; }
@end

// Gives the (window-less) view an undo manager, so the undo recording paths run.
@interface UndoDelegate : NSObject { NSUndoManager *manager; } @end
@implementation UndoDelegate
- (id)init { if ((self = [super init])) manager = [[NSUndoManager alloc] init]; return self; }
- (void)dealloc { [manager release]; [super dealloc]; }
- (NSUndoManager *)undoManagerForTextView:(NSTextView *)v { return manager; }
@end

static int failures;
static void expect(BOOL pass, const char *name) {
    fprintf(stderr, "%s %s (view calls %d, container calls %d)\n", (viewCalls == 0 && containerCalls == 0 && pass) ? "PASS" : "FAIL", name, viewCalls, containerCalls);
    if (!(viewCalls == 0 && containerCalls == 0 && pass)) failures++;
    viewCalls = containerCalls = 0; // each phase is judged on its own
}

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    NSTextStorage *storage = [[NSTextStorage alloc] initWithString:@"hello world\nsecond line"];
    NSLayoutManager *manager = [[NSLayoutManager alloc] init];
    [storage addLayoutManager:manager];
    CountingContainer *container = [[CountingContainer alloc] initWithContainerSize:NSMakeSize(200, 100000)];
    [manager addTextContainer:container];
    CountingView *view = [[CountingView alloc] initWithFrame:NSMakeRect(0, 0, 200, 200) textContainer:container];
    expect(YES, "creating the view does not call -layoutManager");

    [view setString:@"hello world\nsecond line"];
    [view setSelectedRange:NSMakeRange(3, 4)];
    [view selectAll:nil];
    [view setSelectedRange:NSMakeRange(2, 0)];
    [view insertText:@"XY"];
    [view setSelectedRange:NSMakeRange(0, 5)];
    [view delete:nil];
    expect(YES, "editing and selecting do not call it");

    [view setSelectedRange:NSMakeRange(8, 0)];
    [view moveToBeginningOfLine:nil];
    [view moveToEndOfLine:nil];
    [view moveUp:nil];
    [view moveDown:nil];
    [view setSelectedRange:NSMakeRange(8, 0)];
    [view deleteToEndOfLine:nil];
    [view deleteToBeginningOfLine:nil];
    expect(YES, "moving by line and deleting to the line ends do not call it");

    [view sizeToFit];
    [view scrollRangeToVisible:NSMakeRange(10, 0)];
    if ([view respondsToSelector:@selector(characterIndexForInsertionAtPoint:)]) // Cocotron's view lacks it
        [view characterIndexForInsertionAtPoint:NSMakePoint(5, 5)];
    [view firstRectForCharacterRange:NSMakeRange(0, 3) actualRange:NULL];
    expect([[view string] length] > 0 && [view textStorage] == storage, "geometry queries do not call it, and the view still works");

    [view setContinuousSpellCheckingEnabled:YES];
    [view setSelectedRange:NSMakeRange(0, 0)];
    [view setContinuousSpellCheckingEnabled:NO];
    [view setSelectedRange:NSMakeRange(1, 0)];
    expect(YES, "spell checking on and off do not call it");

    UndoDelegate *undo = [[UndoDelegate alloc] init];
    [view setDelegate:(id)undo];
    [view setAllowsUndo:YES];
    [view setSelectedRange:NSMakeRange(0, 0)];
    [view insertText:@"typed"];
    [view setTextColor:[NSColor redColor] range:NSMakeRange(0, 3)];
    [view setFont:[NSFont userFontOfSize:14] range:NSMakeRange(0, 3)];
    [view setTextColor:nil range:NSMakeRange(0, 3)]; // removes the attribute
    [view setBaseWritingDirection:NSWritingDirectionLeftToRight range:NSMakeRange(0, 3)];
    expect(YES, "typing and attribute changes with undo recording do not call it");
    [view setDelegate:nil];
    [undo release];

    [view release];
    [container release];
    [manager release];
    [storage release];
    fprintf(stderr, "RESULT failures=%d\n", failures);
    [pool drain];
    return failures ? 1 : 0;
}
