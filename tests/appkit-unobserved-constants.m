#import <AppKit/AppKit.h>
#include <dlfcn.h>
#include <stdio.h>

#define EXPECT(cond, msg) do { if (!(cond)) { printf("FAIL: %s\n", msg); return 1; } } while (0)

// NSPrintPhotoJobStyleHint is a documented NAME (NSPrintPanelJobStyleHint); only its string VALUE is a GUESS.
// GUESS (not in the public documentation, not observed on a Mac): TV, Photos, ColorSync Utility and Mail import
// three string constants whose values are unknown. Each is exported, is an NSString, and (GUESS) equals its own
// symbol name, the pattern of the constants whose value was observed. Names are looked up with dlsym so that a
// build without them prints a FAIL line instead of failing to link.
static NSString *constant(const char *name) {
    NSString **p = dlsym(RTLD_DEFAULT, name);
    return p ? *p : nil;
}

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    const char *names[] = { "NSAppearanceNameFunctionRow", "NSPrintPhotoJobStyleHint", "NSReaderDelegateDocumentOption" };
    for (int i = 0; i < 3; i++) {
        NSString *value = constant(names[i]);
        char message[160];
        snprintf(message, sizeof message, "GUESS: %s is exported", names[i]);
        EXPECT(value != nil, message);
        snprintf(message, sizeof message, "GUESS: %s is a string equal to its symbol name", names[i]);
        EXPECT([value isKindOfClass: [NSString class]] && [value isEqual: [NSString stringWithUTF8String: names[i]]], message);
    }
    EXPECT(![constant("NSAppearanceNameFunctionRow") isEqual: NSAppearanceNameAqua],
           "GUESS: the function row appearance name differs from the Aqua one");
    EXPECT(![constant("NSReaderDelegateDocumentOption") isEqual: NSBaseURLDocumentOption],
           "GUESS: the reader delegate option key differs from the existing document option keys");
    NSPrintPanelJobStyleHint typed = constant("NSPrintPhotoJobStyleHint");
    EXPECT([typed isEqual: @"NSPrintPhotoJobStyleHint"], "NSPrintPanelJobStyleHint is the documented type of NSPrintPhotoJobStyleHint");

    // The reader has no delegate support: a delegate passed under the key must not be silently ignored.
    NSData *data = [@"text" dataUsingEncoding: NSUTF8StringEncoding];
    NSString *withKey = nil, *withoutKey = nil;
    @try {
        [[NSAttributedString alloc] initWithData: data options: @{ constant("NSReaderDelegateDocumentOption") : [NSObject new] }
                              documentAttributes: NULL error: NULL];
    } @catch (NSException *exception) {
        withKey = [exception name];
        EXPECT([[exception reason] rangeOfString: @"NSReaderDelegateDocumentOption"].location != NSNotFound,
               "GUESS: the exception names the NSReaderDelegateDocumentOption key");
    }
    EXPECT([withKey isEqual: NSInternalInconsistencyException],
           "GUESS: a reader delegate passed under NSReaderDelegateDocumentOption raises NSInternalInconsistencyException");
    @try {
        [[NSAttributedString alloc] initWithData: data options: @{ NSDefaultAttributesDocumentOption : @{} }
                              documentAttributes: NULL error: NULL];
    } @catch (NSException *exception) {
        withoutKey = [exception name];
    }
    EXPECT(![withoutKey isEqual: NSInternalInconsistencyException], "options without the key are not refused");

    [pool drain];
    printf("PASS: unobserved AppKit constants\n");
    return 0;
}
