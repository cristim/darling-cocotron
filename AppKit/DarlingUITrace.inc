// STAGE-ONLY TRACE (never upstream). DARLING_UI_TRACE=1 logs "UITRACE" lines to stderr:
//  (B) the key equivalent path of Command/Option/Control key events: the event, each step of
//      -[NSApplication _performKeyEquivalent:], the menu item matched, its action, target, validation answer, the responder
//      chain, -sendAction:to:from: and -tryToPerform:with: while such an event is dispatched, and any exception raised by the action;
//  (A) with DARLING_UI_TRACE_DIR (a guest path) a one second timer on the main run loop reads <dir>/uitrace.cmd; its content
//      "dump TAG" or "expand TAG" dumps every NSOutlineView of every window (class, data source, delegate, bindings, rows, items,
//      cell views, bound tree controller nodes to depth 3); "expand" first sends -expandItem: for the first row.
// It reads our own AppKit state and the class and selector names of the running application (black-box guest observation).
#import <AppKit/NSOutlineView.h>
#import <AppKit/NSTableColumn.h>
#import <AppKit/NSTableCellView.h>
#import <AppKit/NSTextField.h>
#import <AppKit/NSTreeNode.h>
#import <AppKit/NSTreeController.h>
#include <dlfcn.h>
#include <objc/runtime.h>

static BOOL uiTraceOn(void) {
    static int on = -1;
    if (on < 0)
        on = getenv("DARLING_UI_TRACE") != NULL;
    return on;
}
static int uiTraceKeyDepth;

// The first `max` calls of a probe site: *used counts them.
BOOL DarlingUITraceBudget(int *used, int max) {
    return uiTraceOn() && (*used)++ < max;
}

// Image basename and offset of a return address (no symbol names).
NSString *DarlingUITraceCaller(void *address) {
    Dl_info info;
    if (address == NULL || !dladdr(address, &info) || info.dli_fname == NULL)
        return @"?";
    const char *base = strrchr(info.dli_fname, '/');
    return [NSString stringWithFormat: @"%s+0x%lx", base ? base + 1 : info.dli_fname,
        (unsigned long) ((char *) address - (char *) info.dli_fbase)];
}

BOOL DarlingUITraceKeyActive(void) {
    return uiTraceOn() && uiTraceKeyDepth > 0;
}

void DarlingUITrace(NSString *format, ...) {
    va_list ap;
    va_start(ap, format);
    NSString *s = [[NSString alloc] initWithFormat: format arguments: ap];
    va_end(ap);
    fprintf(stderr, "UITRACE %s\n", [s UTF8String]);
    fflush(stderr);
    [s release];
}

static NSString *uiCls(id o) {
    return o == nil ? @"nil" : NSStringFromClass([o class]);
}

static NSString *uiClip(id o) {
    NSString *s = o == nil ? @"nil" : [o description];
    return [s length] > 80 ? [[s substringToIndex: 80] stringByAppendingString: @"..."] : s;
}

NSString *DarlingUITraceChain(SEL action) {
    NSMutableString *s = [NSMutableString string];
    NSWindow *kw = [NSApp keyWindow], *mw = [NSApp mainWindow];
    [s appendFormat: @"keyWindow=%@ mainWindow=%@ chain:", uiCls(kw), uiCls(mw)];
    NSWindow *w = kw != nil ? kw : mw;
    int n = 0;
    for (NSResponder *r = [w firstResponder]; r != nil && n < 40; r = [r nextResponder], n++)
        [s appendFormat: @" %@%@", uiCls(r), (action && [r respondsToSelector: action]) ? @"(+)" : @""];
    id wc = [w windowController];
    id doc = [wc document];
    id del = [NSApp delegate];
    [s appendFormat: @" | windowController=%@%@ document=%@%@ app=%@%@ appDelegate=%@%@", uiCls(wc),
        (action && [wc respondsToSelector: action]) ? @"(+)" : @"", uiCls(doc),
        (action && [doc respondsToSelector: action]) ? @"(+)" : @"", uiCls(NSApp),
        (action && [NSApp respondsToSelector: action]) ? @"(+)" : @"", uiCls(del),
        (action && [del respondsToSelector: action]) ? @"(+)" : @""];
    return s;
}

static void uiCollectOutlines(NSView *v, NSMutableArray *out) {
    if ([v isKindOfClass: [NSOutlineView class]])
        [out addObject: v];
    for (NSView *sub in [v subviews])
        uiCollectOutlines(sub, out);
}

static NSString *uiCellText(NSView *v) {
    if (v == nil)
        return @"(no view)";
    if ([v respondsToSelector: @selector(textField)] && [(NSTableCellView *) v textField] != nil)
        return [NSString stringWithFormat: @"textField='%@'", uiClip([[(NSTableCellView *) v textField] stringValue])];
    if ([v isKindOfClass: [NSTextField class]])
        return [NSString stringWithFormat: @"self text='%@'", uiClip([(NSTextField *) v stringValue])];
    for (NSView *sub in [v subviews])
        if ([sub isKindOfClass: [NSTextField class]])
            return [NSString stringWithFormat: @"sub text='%@'", uiClip([(NSTextField *) sub stringValue])];
    return @"(no text field)";
}

static void uiDumpNode(NSString *tag, NSTreeNode *node, int depth) {
    NSArray *kids = [node respondsToSelector: @selector(childNodes)] ? [node childNodes] : nil;
    DarlingUITrace(@"[%@] TC node depth=%d rep=%@ leaf=%d children=%lu", tag, depth, uiCls([node representedObject]),
        [node isLeaf] ? 1 : 0, (unsigned long) [kids count]);
    if (depth >= 3)
        return;
    NSUInteger i = 0;
    for (NSTreeNode *kid in kids) {
        if (i++ >= 12)
            break;
        uiDumpNode(tag, kid, depth + 1);
    }
}

static void uiDumpTreeController(NSString *tag, id tc) {
    id content = [tc respondsToSelector: @selector(content)] ? [tc content] : nil;
    id arranged = [tc respondsToSelector: @selector(arrangedObjects)] ? [tc arrangedObjects] : nil;
    DarlingUITrace(@"[%@] TC %p class=%@ content=%@ contentCount=%ld childrenKeyPath=%@ countKeyPath=%@ leafKeyPath=%@ arrangedObjects=%@",
        tag, tc, uiCls(tc), uiCls(content), [content respondsToSelector: @selector(count)] ? (long) [content count] : -1L,
        [tc childrenKeyPath], [tc countKeyPath], [tc leafKeyPath], uiCls(arranged));
    if ([arranged respondsToSelector: @selector(childNodes)])
        uiDumpNode(tag, arranged, 0);
}


// ---- cell view painting probes (navigator-cells lane) ----
static NSString *uiViewState(NSView *v) {
    return [NSString stringWithFormat: @"%@ %p frame=%@ bounds=%@ hidden=%d hiddenOrAncestor=%d alpha=%.2f layer=%d needsDisplay=%d needsLayout=%d tamic=%d flipped=%d constraints=%lu window=%d",
        uiCls(v), v, NSStringFromRect([v frame]), NSStringFromRect([v bounds]), [v isHidden] ? 1 : 0,
        [v isHiddenOrHasHiddenAncestor] ? 1 : 0, [v alphaValue], [v wantsLayer] ? 1 : 0, [v needsDisplay] ? 1 : 0,
        [v needsLayout] ? 1 : 0, [v translatesAutoresizingMaskIntoConstraints] ? 1 : 0, [v isFlipped] ? 1 : 0,
        (unsigned long) [[v constraints] count], [v window] != nil ? 1 : 0];
}

// Which of these selectors a class of the running application implements itself (public runtime API: the method of the
// class differs from the one of its nearest AppKit superclass).
static NSString *uiOverrides(NSView *v) {
    NSMutableString *s = [NSMutableString string];
    NSArray *names = @[@"layout", @"updateConstraints", @"resizeSubviewsWithOldSize:", @"resizeWithOldSuperviewSize:", @"viewWillDraw", @"setFrame:",
        @"setFrameSize:", @"setBounds:", @"drawRect:", @"intrinsicContentSize", @"fittingSize", @"isFlipped", @"viewDidMoveToSuperview", @"viewDidMoveToWindow",
        @"setObjectValue:", @"setTextField:", @"textField", @"setBackgroundStyle:", @"needsLayout", @"setNeedsLayout:", @"addSubview:", @"setFrameOrigin:"];
    Class appKitSuper = [v class];
    while (appKitSuper != Nil && ![NSStringFromClass(appKitSuper) hasPrefix: @"NS"] )
        appKitSuper = [appKitSuper superclass];
    for (NSString *n in names) {
        SEL sel = NSSelectorFromString(n);
        Method own = class_getInstanceMethod([v class], sel), base = appKitSuper ? class_getInstanceMethod(appKitSuper, sel) : NULL;
        if (own != NULL && own != base && (base == NULL || method_getImplementation(own) != method_getImplementation(base)))
            [s appendFormat: @" %@", n];
    }
    return [NSString stringWithFormat: @"%@ (nearest AppKit superclass %@)", [s length] ? s : @" none", NSStringFromClass(appKitSuper)];
}

static void uiDumpViewTree(NSString *tag, NSString *prefix, NSView *v, int depth) {
    NSString *extra = [NSString stringWithFormat: @" mask=0x%lx autoresizesSubviews=%d overrides:%@", (unsigned long) [v autoresizingMask],
        [v autoresizesSubviews] ? 1 : 0, uiOverrides(v)];
    if ([v isKindOfClass: [NSTextField class]])
        extra = [extra stringByAppendingFormat: @" text='%@' intrinsic=%@ hugging=%.0f/%.0f compression=%.0f/%.0f", uiClip([(NSTextField *) v stringValue]),
            NSStringFromSize([v intrinsicContentSize]), [v contentHuggingPriorityForOrientation: NSLayoutConstraintOrientationHorizontal],
            [v contentHuggingPriorityForOrientation: NSLayoutConstraintOrientationVertical],
            [v contentCompressionResistancePriorityForOrientation: NSLayoutConstraintOrientationHorizontal],
            [v contentCompressionResistancePriorityForOrientation: NSLayoutConstraintOrientationVertical]];
    DarlingUITrace(@"[%@] %@ %@%@", tag, prefix, uiViewState(v), extra);
    if (depth >= 4)
        return;
    for (NSView *sub in [v subviews])
        uiDumpViewTree(tag, [prefix stringByAppendingString: @" >"], sub, depth + 1);
}

static void uiDumpOutlineGeometry(NSString *tag, NSOutlineView *ov) {
    NSScrollView *sv = [ov enclosingScrollView];
    NSClipView *cv = [sv contentView];
    DarlingUITrace(@"[%@] GEOM %p stronglyReferencesItems=%d autosaveExpandedItems=%d autosaveName=%@ columnAutoresizing=%ld intercell=%@ rowHeight=%.1f indentation=%.1f outlineColumn=%@",
        tag, ov, [ov stronglyReferencesItems] ? 1 : 0, [ov autosaveExpandedItems] ? 1 : 0, [ov autosaveName],
        (long) [ov columnAutoresizingStyle], NSStringFromSize([ov intercellSpacing]), [ov rowHeight], [ov indentationPerLevel],
        [[ov outlineTableColumn] identifier]);
    DarlingUITrace(@"[%@] GEOM %p visibleRect=%@ scrollView=%@ clipBounds=%@ clipFrame=%@ window=%@ windowContent=%@", tag, ov,
        NSStringFromRect([ov visibleRect]), sv ? NSStringFromRect([sv frame]) : @"nil", cv ? NSStringFromRect([cv bounds]) : @"nil",
        cv ? NSStringFromRect([cv frame]) : @"nil", NSStringFromRect([[ov window] frame]), NSStringFromRect([[[ov window] contentView] frame]));
    for (NSTableColumn *col in [ov tableColumns])
        DarlingUITrace(@"[%@] GEOM %p column %@ width=%.1f min=%.1f max=%.1f hidden=%d resizingMask=%lu rectOfColumn=%@", tag, ov,
            [col identifier], [col width], [col minWidth], [col maxWidth], [col isHidden] ? 1 : 0, (unsigned long) [col resizingMask],
            NSStringFromRect([ov rectOfColumn: [[ov tableColumns] indexOfObject: col]]));
    NSInteger rows = [ov numberOfRows];
    for (NSInteger r = 0; r < rows && r < 4; r++) {
        id item = [ov itemAtRow: r];
        id ds = [ov dataSource];
        id parent = [ov parentForItem: item];
        NSInteger idx = parent == nil ? r : -1;
        id fresh = nil;
        if (idx >= 0 && [ds respondsToSelector: @selector(outlineView:child:ofItem:)])
            fresh = [ds outlineView: ov child: idx ofItem: nil];
        DarlingUITrace(@"[%@] GEOM %p row %ld rectOfRow=%@ frameOfCell=%@ rowView=%@ itemEqualToFresh=%d hashEqual=%d samePointer=%d", tag, ov, (long) r,
            NSStringFromRect([ov rectOfRow: r]), NSStringFromRect([ov frameOfCellAtColumn: 0 row: r]),
            [ov rowViewAtRow: r makeIfNecessary: NO] ? uiViewState([ov rowViewAtRow: r makeIfNecessary: NO]) : @"nil",
            fresh ? ([item isEqual: fresh] ? 1 : 0) : -1, fresh ? ([item hash] == [fresh hash] ? 1 : 0) : -1, fresh ? (item == fresh ? 1 : 0) : -1);
        NSView *cell = [ov viewAtColumn: 0 row: r makeIfNecessary: NO];
        if (cell != nil) {
            DarlingUITrace(@"[%@] GEOM %p row %ld cell superview=%@ superviewIsRowView=%d", tag, ov, (long) r, uiCls([cell superview]),
                [cell superview] == [ov rowViewAtRow: r makeIfNecessary: NO] ? 1 : 0);
            uiDumpViewTree(tag, @"CELLTREE", cell, 0);
        }
    }
}

static void uiDumpOutline(NSString *tag, NSOutlineView *ov, BOOL keyWindow, NSMutableSet *seenControllers) {
    id ds = [ov dataSource];
    DarlingUITrace(@"[%@] OUTLINE %p class=%@ keyWindow=%d frame=%@ hidden=%d dataSource=%@ delegate=%@ rows=%ld columns=%lu",
        tag, ov, uiCls(ov), keyWindow ? 1 : 0, NSStringFromRect([ov frame]), [ov isHidden] ? 1 : 0, uiCls(ds),
        uiCls([ov delegate]), (long) [ov numberOfRows], (unsigned long) [[ov tableColumns] count]);
    NSMutableArray *bound = [NSMutableArray array];
    for (NSString *key in @[@"content", @"contentArray", @"contentObject", @"value"]) {
        NSDictionary *info = [ov infoForBinding: key];
        if ([info count])
            [bound addObject: info];
        DarlingUITrace(@"[%@] OUTLINE binding %@ -> %@ keyPath=%@", tag, key, uiCls([info objectForKey: NSObservedObjectKey]),
            [info objectForKey: NSObservedKeyPathKey]);
    }
    for (NSTableColumn *col in [ov tableColumns]) {
        for (NSString *key in @[@"value", @"content", @"hidden", @"enabled"]) {
            NSDictionary *info = [col infoForBinding: key];
            if ([info count]) {
                [bound addObject: info];
                DarlingUITrace(@"[%@] COLUMN %@ binding %@ -> %@ keyPath=%@", tag, [col identifier], key,
                    uiCls([info objectForKey: NSObservedObjectKey]), [info objectForKey: NSObservedKeyPathKey]);
            }
        }
    }
    NSMutableArray *controllers = [NSMutableArray array];
    for (NSDictionary *info in bound)
        if ([[info objectForKey: NSObservedObjectKey] isKindOfClass: [NSTreeController class]])
            [controllers addObject: [info objectForKey: NSObservedObjectKey]];
    if ([ds isKindOfClass: [NSTreeController class]])
        [controllers addObject: ds];
    for (id tc in controllers) {
        NSValue *key = [NSValue valueWithNonretainedObject: tc];
        if ([seenControllers containsObject: key])
            continue;
        [seenControllers addObject: key];
        uiDumpTreeController(tag, tc);
    }
    uiDumpOutlineGeometry(tag, ov);
    NSInteger rows = [ov numberOfRows];
    for (NSInteger r = 0; r < rows && r < 40; r++) {
        id item = [ov itemAtRow: r];
        NSView *cell = [ov viewAtColumn: 0 row: r makeIfNecessary: NO];
        id rep = [item respondsToSelector: @selector(representedObject)] ? [item representedObject] : nil;
        NSString *dsValue = @"-";
        if ([ds respondsToSelector: @selector(outlineView:objectValueForTableColumn:byItem:)] && [[ov tableColumns] count])
            dsValue = uiClip([ds outlineView: ov objectValueForTableColumn: [[ov tableColumns] objectAtIndex: 0] byItem: item]);
        DarlingUITrace(@"[%@] ROW %ld item=%@ rep=%@ expandable=%d level=%ld expanded=%d cellView=%@ %@ dsValue='%@'", tag,
            (long) r, uiCls(item), uiCls(rep), [ov isExpandable: item] ? 1 : 0, (long) [ov levelForRow: r],
            [ov isItemExpanded: item] ? 1 : 0, uiCls(cell), uiCellText(cell), dsValue);
    }
}

static void uiDumpAllOutlines(NSString *tag, BOOL expandFirst) {
    NSMutableSet *seen = [NSMutableSet set];
    NSWindow *key = [NSApp keyWindow];
    DarlingUITrace(@"[%@] windows=%lu key=%@ main=%@", tag, (unsigned long) [[NSApp windows] count], uiCls(key),
        uiCls([NSApp mainWindow]));
    BOOL expanded = NO;
    for (NSWindow *w in [NSApp windows]) {
        NSMutableArray *outlines = [NSMutableArray array];
        uiCollectOutlines([w contentView], outlines);
        if ([outlines count] == 0)
            continue;
        DarlingUITrace(@"[%@] window %@ title='%@' visible=%d key=%d outlines=%lu", tag, uiCls(w), uiClip([w title]),
            [w isVisible] ? 1 : 0, w == key ? 1 : 0, (unsigned long) [outlines count]);
        for (NSOutlineView *ov in outlines) {
            uiDumpOutline(tag, ov, w == key, seen);
            if (expandFirst && !expanded && [ov numberOfRows] > 0 && [ov isExpandable: [ov itemAtRow: 0]]) {
                expanded = YES;
                id item = [ov itemAtRow: 0];
                @try {
                    [ov expandItem: item];
                    DarlingUITrace(@"[%@] expandItem: on first row of %p done, rows now %ld expanded=%d", tag, ov,
                        (long) [ov numberOfRows], [ov isItemExpanded: item] ? 1 : 0);
                    [ov setNeedsDisplay: YES];
                } @catch (NSException *e) {
                    DarlingUITrace(@"[%@] expandItem: raised %@: %@", tag, [e name], [e reason]);
                }
                uiDumpOutline([tag stringByAppendingString: @"-expanded"], ov, w == key, seen);
            }
        }
    }
    if (expandFirst && !expanded)
        DarlingUITrace(@"[%@] expand: no expandable first row found", tag);
}

static NSString *uiLastCmd;

static void uiPoll(void) {
    const char *dir = getenv("DARLING_UI_TRACE_DIR");
    if (dir == NULL)
        return;
    NSString *path = [NSString stringWithFormat: @"%s/uitrace.cmd", dir];
    NSString *cmd = [[NSString stringWithContentsOfFile: path encoding: NSUTF8StringEncoding error: NULL]
        stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if ([cmd length] == 0 || [cmd isEqualToString: uiLastCmd])
        return;
    uiLastCmd = [cmd copy];
    NSArray *parts = [cmd componentsSeparatedByString: @" "];
    NSString *tag = [parts count] > 1 ? [parts objectAtIndex: 1] : @"x";
    @try {
        uiDumpAllOutlines(tag, [[parts objectAtIndex: 0] isEqualToString: @"expand"]);
    } @catch (NSException *e) {
        DarlingUITrace(@"[%@] dump raised %@: %@", tag, [e name], [e reason]);
    }
}

void DarlingUITraceStart(void) {
    if (!uiTraceOn())
        return;
    DarlingUITrace(@"trace on, dir=%s", getenv("DARLING_UI_TRACE_DIR") ?: "(none)");
    NSTimer *timer = [NSTimer timerWithTimeInterval: 1.0 repeats: YES block: ^(NSTimer *t) { uiPoll(); }];
    [[NSRunLoop mainRunLoop] addTimer: timer forMode: NSRunLoopCommonModes];
}
