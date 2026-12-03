#import <AppKit/AppKit.h>
#include <stdio.h>

// NSBindingSelectionMarker (macOS 10.14): the class properties are the three markers that NSController and bindings
// compare against, and the default placeholders registry returns what was stored, per marker, class and binding.
// QUIRK (inference): the markers are not instances of the class, they are the legacy marker objects.
#define CHECK(c) do { if (!(c)) { printf("FAIL line %d: %s\n", __LINE__, #c); failures++; } } while (0)

int main(void) {
    int failures = 0;
    @autoreleasepool {
        CHECK([NSBindingSelectionMarker noSelectionMarker] == NSNoSelectionMarker);
        CHECK([NSBindingSelectionMarker multipleValuesSelectionMarker] == NSMultipleValuesMarker);
        CHECK([NSBindingSelectionMarker notApplicableSelectionMarker] == NSNotApplicableMarker);
        CHECK(NSIsControllerMarker([NSBindingSelectionMarker noSelectionMarker]));
        CHECK([NSBindingSelectionMarker noSelectionMarker] != [NSBindingSelectionMarker notApplicableSelectionMarker]);
        id copy = [[NSBindingSelectionMarker noSelectionMarker] copy];
        CHECK(copy == [NSBindingSelectionMarker noSelectionMarker]);
        [copy release];

        NSBindingSelectionMarker *none = [NSBindingSelectionMarker noSelectionMarker];
        NSBindingSelectionMarker *many = [NSBindingSelectionMarker multipleValuesSelectionMarker];
        CHECK([NSBindingSelectionMarker defaultPlaceholderForMarker:none onClass:[NSTextField class] withBinding:NSValueBinding] == nil);
        [NSBindingSelectionMarker setDefaultPlaceholder:@"None" forMarker:none onClass:[NSTextField class] withBinding:NSValueBinding];
        CHECK([[NSBindingSelectionMarker defaultPlaceholderForMarker:none onClass:[NSTextField class] withBinding:NSValueBinding] isEqual:@"None"]);
        CHECK([NSBindingSelectionMarker defaultPlaceholderForMarker:many onClass:[NSTextField class] withBinding:NSValueBinding] == nil);
        CHECK([NSBindingSelectionMarker defaultPlaceholderForMarker:none onClass:[NSButton class] withBinding:NSValueBinding] == nil);
        CHECK([NSBindingSelectionMarker defaultPlaceholderForMarker:none onClass:[NSTextField class] withBinding:NSTitleBinding] == nil);

        [NSBindingSelectionMarker setDefaultPlaceholder:@"Any" forMarker:nil onClass:[NSTextField class] withBinding:NSValueBinding];
        CHECK([[NSBindingSelectionMarker defaultPlaceholderForMarker:many onClass:[NSTextField class] withBinding:NSValueBinding] isEqual:@"Any"]);
        CHECK([[NSBindingSelectionMarker defaultPlaceholderForMarker:none onClass:[NSTextField class] withBinding:NSValueBinding] isEqual:@"None"]);
        [NSBindingSelectionMarker setDefaultPlaceholder:nil forMarker:none onClass:[NSTextField class] withBinding:NSValueBinding];
        CHECK([[NSBindingSelectionMarker defaultPlaceholderForMarker:none onClass:[NSTextField class] withBinding:NSValueBinding] isEqual:@"Any"]);
    }
    if (failures == 0) printf("PASS: NSBindingSelectionMarker\n");
    return failures ? 1 : 0;
}
