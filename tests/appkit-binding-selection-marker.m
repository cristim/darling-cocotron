// Link with candidate AppKit; no windows are needed.
#import <AppKit/AppKit.h>
#include <stdlib.h>

static void expect(BOOL condition, NSString *message) {
    if (!condition) { NSLog(@"FAIL: %@", message); exit(1); }
}

// NSBindingSelectionMarker is public AppKit API (NSKeyValueBinding.h, 10.14): the class that vends the three
// selection markers, with a per-class, per-binding default placeholder table. Xcode links it (the class symbol).
int main(void) {
    @autoreleasepool {
        Class markerClass = NSClassFromString(@"NSBindingSelectionMarker");
        expect(markerClass != Nil, @"NSBindingSelectionMarker is a class");
        expect([markerClass respondsToSelector: @selector(multipleValuesSelectionMarker)], @"class property is there");

        id multiple = NSBindingSelectionMarker.multipleValuesSelectionMarker;
        id none = NSBindingSelectionMarker.noSelectionMarker;
        id notApplicable = NSBindingSelectionMarker.notApplicableSelectionMarker;
        expect(multiple && none && notApplicable, @"the three markers exist");
        expect(multiple != none && none != notApplicable && multiple != notApplicable, @"the markers differ");
        expect(multiple == NSMultipleValuesMarker && none == NSNoSelectionMarker && notApplicable == NSNotApplicableMarker,
               @"the markers are the objects of the NSController.h globals");
        expect(NSIsControllerMarker(multiple) && NSIsControllerMarker(none) && NSIsControllerMarker(notApplicable), @"all are controller markers");

        expect([NSBindingSelectionMarker defaultPlaceholderForMarker: multiple onClass: [NSTextField class] withBinding: NSValueBinding] == nil,
               @"no placeholder before one is set");
        [NSBindingSelectionMarker setDefaultPlaceholder: @"Multiple" forMarker: multiple onClass: [NSTextField class] withBinding: NSValueBinding];
        [NSBindingSelectionMarker setDefaultPlaceholder: @"None" forMarker: none onClass: [NSTextField class] withBinding: NSValueBinding];
        [NSBindingSelectionMarker setDefaultPlaceholder: @"Any" forMarker: nil onClass: [NSButton class] withBinding: NSValueBinding];
        expect([[NSBindingSelectionMarker defaultPlaceholderForMarker: multiple onClass: [NSTextField class] withBinding: NSValueBinding] isEqual: @"Multiple"], @"placeholder for the marker");
        expect([[NSBindingSelectionMarker defaultPlaceholderForMarker: none onClass: [NSTextField class] withBinding: NSValueBinding] isEqual: @"None"], @"another marker has its own");
        expect([NSBindingSelectionMarker defaultPlaceholderForMarker: multiple onClass: [NSButton class] withBinding: NSValueBinding] == nil, @"another class has none");
        expect([[NSBindingSelectionMarker defaultPlaceholderForMarker: nil onClass: [NSButton class] withBinding: NSValueBinding] isEqual: @"Any"], @"a nil marker is a key of its own");
        [NSBindingSelectionMarker setDefaultPlaceholder: nil forMarker: multiple onClass: [NSTextField class] withBinding: NSValueBinding];
        expect([NSBindingSelectionMarker defaultPlaceholderForMarker: multiple onClass: [NSTextField class] withBinding: NSValueBinding] == nil, @"nil clears");
        NSLog(@"PASS: binding selection marker");
    }
    return 0;
}
