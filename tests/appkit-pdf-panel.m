#import <AppKit/AppKit.h>
#include <stdio.h>

#define EXPECT(cond, msg) do { if (!(cond)) { printf("FAIL: %s\n", msg); return 1; } } while (0)

// The members are the ones Apple's documentation lists. What is not in the public documentation is marked GUESS:
// the defaults and that presenting the panel raises (there is none on Darling).
// The NSPDFPanelOptions values are GNUstep's. Classes are resolved by name so that a build without them prints a FAIL
// line instead of failing to link.
static NSString *raisedName(void (^block)(void)) {
    @try {
        block();
    } @catch (NSException *exception) {
        return [exception name];
    }
    return nil;
}

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    Class info = NSClassFromString(@"NSPDFInfo"), panel = NSClassFromString(@"NSPDFPanel");
    EXPECT(info != Nil && panel != Nil, "NSPDFInfo and NSPDFPanel exist");

    NSPDFInfo *pdf = [[info alloc] init];
    EXPECT(pdf.URL == nil && !pdf.fileExtensionHidden && [pdf.tagNames count] == 0 && pdf.orientation == NSPortraitOrientation &&
           [pdf.attributes count] == 0, "GUESS: defaults are no URL, a visible extension, no tags, portrait, no attributes");
    EXPECT(pdf.paperSize.width > 0 && pdf.paperSize.height > 0 && NSEqualSizes(pdf.paperSize, [[NSPrintInfo sharedPrintInfo] paperSize]),
           "GUESS: the default paper size is the shared print info's");
    NSURL *url = [NSURL fileURLWithPath: @"/tmp/a.pdf"];
    pdf.URL = url;
    pdf.fileExtensionHidden = YES;
    pdf.tagNames = @[ @"red", @"work" ];
    pdf.orientation = NSLandscapeOrientation;
    pdf.paperSize = NSMakeSize(595, 842);
    [pdf.attributes setObject: @"v" forKey: @"k"];
    EXPECT([pdf.URL isEqual: url] && pdf.fileExtensionHidden && [pdf.tagNames isEqual: (@[ @"red", @"work" ])] &&
           pdf.orientation == NSLandscapeOrientation && NSEqualSizes(pdf.paperSize, NSMakeSize(595, 842)), "properties are stored");
    NSPDFInfo *copy = [pdf copy];
    [pdf.attributes setObject: @"w" forKey: @"k2"];
    EXPECT([copy.URL isEqual: url] && copy.fileExtensionHidden && copy.orientation == NSLandscapeOrientation &&
           [copy.attributes isEqual: @{ @"k" : @"v" }] && copy.attributes != pdf.attributes,
           "GUESS: a copy copies every property, and its attributes dictionary is its own");
    NSPDFInfo *decoded = [NSKeyedUnarchiver unarchiveObjectWithData: [NSKeyedArchiver archivedDataWithRootObject: copy]];
    EXPECT([decoded isKindOfClass: info] && [decoded.URL isEqual: url] && [decoded.tagNames isEqual: (@[ @"red", @"work" ])] &&
           decoded.orientation == NSLandscapeOrientation && NSEqualSizes(decoded.paperSize, NSMakeSize(595, 842)) &&
           [decoded.attributes isEqual: @{ @"k" : @"v" }], "an archive round trip keeps every property");
    EXPECT(decoded.fileExtensionHidden, "an archive round trip keeps fileExtensionHidden");
    pdf.tagNames = nil;
    EXPECT(pdf.tagNames != nil && [pdf.tagNames count] == 0, "GUESS: a nil tagNames becomes an empty array");

    NSPDFPanel *pdfPanel = [panel panel];
    EXPECT(pdfPanel != nil && pdfPanel.accessoryController == nil && [pdfPanel.defaultFileName isEqual: @"Untitled"] &&
           pdfPanel.options == NSPDFPanelShowsPaperSize, "the default file name is \"Untitled\" (documented); GUESS: the default option is the paper size flag (GNUstep's)");
    EXPECT(NSPDFPanelShowsPaperSize == (1 << 2) && NSPDFPanelShowsOrientation == (1 << 3) && NSPDFPanelRequestsParentDirectory == (1 << 24),
           "GUESS: option raw values are GNUstep's");
    pdfPanel.defaultFileName = nil;
    EXPECT([pdfPanel.defaultFileName isEqual: @""], "GUESS: a nil default file name becomes empty");
    pdfPanel.options = NSPDFPanelShowsOrientation | NSPDFPanelRequestsParentDirectory;
    pdfPanel.defaultFileName = @"Report";
    EXPECT(pdfPanel.options == (NSPDFPanelShowsOrientation | NSPDFPanelRequestsParentDirectory) &&
           [pdfPanel.defaultFileName isEqual: @"Report"], "panel properties are stored");
    __block BOOL called = NO;
    NSString *name = raisedName(^{
        [pdfPanel beginSheetWithPDFInfo: pdf modalForWindow: nil completionHandler: ^(NSInteger result) { called = YES; }];
    });
    EXPECT([name isEqual: NSInternalInconsistencyException] && !called,
           "GUESS: presenting the PDF panel raises NSInternalInconsistencyException and never calls the handler");

    [pool drain];
    printf("PASS: NSPDFInfo, NSPDFPanel\n");
    return 0;
}
