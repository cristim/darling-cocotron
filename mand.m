// Our own program, public API only, our own inputs: which mandatory attribute turns a match into none. Prints counts.
#import <Foundation/Foundation.h>
#import <CoreText/CoreText.h>

int main(void) {
    @autoreleasepool {
        NSURL *nowhere = [NSURL fileURLWithPath: @"/nonexistent/darling-no-such-font.ttf"];
        NSString *family = (__bridge NSString *) kCTFontFamilyNameAttribute;
        CTFontDescriptorRef any = CTFontDescriptorCreateWithAttributes((__bridge CFDictionaryRef) @{family: @"Helvetica"});
        NSArray *faces = CFBridgingRelease(CTFontDescriptorCreateMatchingFontDescriptors(any, NULL));
        NSString *name = CFBridgingRelease(CTFontDescriptorCopyAttribute((__bridge CTFontDescriptorRef) faces[0], kCTFontNameAttribute));
        NSArray *bases = @[@{(__bridge NSString *) kCTFontNameAttribute: name}, @{family: @"Helvetica"}];
        NSArray *extras = @[
            @[(__bridge NSString *) kCTFontURLAttribute, nowhere],
            @[(__bridge NSString *) kCTFontTraitsAttribute, @{(__bridge NSString *) kCTFontSymbolicTrait: @(kCTFontTraitCondensed | kCTFontTraitItalic)}],
            @[@"DarlingNoSuchAttribute", @"DarlingNoSuchValue"],
            @[(__bridge NSString *) kCTFontFormatAttribute, @(9999)],
        ];
        for (NSUInteger b = 0; b < bases.count; b++)
            for (NSUInteger e = 0; e < extras.count; e++) {
                NSMutableDictionary *attributes = [bases[b] mutableCopy];
                attributes[extras[e][0]] = extras[e][1];
                id descriptor = CFBridgingRelease(CTFontDescriptorCreateWithAttributes((__bridge CFDictionaryRef) attributes));
                NSSet *mandatory = [NSSet setWithObject: extras[e][0]];
                NSArray *without = CFBridgingRelease(CTFontDescriptorCreateMatchingFontDescriptors((__bridge CTFontDescriptorRef) descriptor, NULL));
                NSArray *with = CFBridgingRelease(CTFontDescriptorCreateMatchingFontDescriptors((__bridge CTFontDescriptorRef) descriptor, (__bridge CFSetRef) mandatory));
                __block long matched = 0;
                dispatch_semaphore_t done = dispatch_semaphore_create(0);
                CTFontDescriptorMatchFontDescriptorsWithProgressHandler((__bridge CFArrayRef) @[descriptor], (__bridge CFSetRef) mandatory,
                        ^bool(CTFontDescriptorMatchingState state, CFDictionaryRef progress) {
                    if (state == kCTFontDescriptorMatchingDidMatch) matched++;
                    if (state == kCTFontDescriptorMatchingDidFinish) {
                        matched = 100 * matched + [((__bridge NSDictionary *) progress)[(__bridge NSString *) kCTFontDescriptorMatchingResult] count];
                        dispatch_semaphore_signal(done);
                    }
                    return true;
                });
                dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC));
                printf("base %lu extra %lu: without %lu with %lu handler %ld\n", (unsigned long) b, (unsigned long) e,
                       (unsigned long) without.count, (unsigned long) with.count, matched);
            }
    }
    return 0;
}
