// Our own program, public API only, our own inputs. One case per process. Prints numbers, yes/no and lengths, no font
// names. Only installed fonts and names that no font has are asked for, so nothing is downloaded.
#import <Foundation/Foundation.h>
#import <CoreText/CoreText.h>
#include <pthread.h>

static NSArray *keyNames, *keys;
static CFSetRef mandatory;

static NSArray *names(NSArray *descriptors) {
    NSMutableArray *result = [NSMutableArray array];
    for (id d in descriptors)
        [result addObject: CFBridgingRelease(CTFontDescriptorCopyAttribute((__bridge CTFontDescriptorRef) d, kCTFontNameAttribute)) ?: @"?"];
    return result;
}

static NSArray *reference(NSArray *input) {
    NSMutableArray *all = [NSMutableArray array];
    for (id d in input)
        [all addObjectsFromArray: CFBridgingRelease(CTFontDescriptorCreateMatchingFontDescriptors((__bridge CTFontDescriptorRef) d, mandatory)) ?: @[]];
    return all;
}
static pthread_t caller;

static CTFontDescriptorRef named(CFStringRef attribute, NSString *value) {
    return CTFontDescriptorCreateWithAttributes((__bridge CFDictionaryRef) @{(__bridge NSString *) attribute: value});
}

static void describe(NSDictionary *info, NSArray *input) {
    NSUInteger known = 0;
    for (NSUInteger i = 0; i < keys.count; i++) {
        id value = info[keys[i]];
        if (value == nil) continue;
        known++;
        printf(" %s=", [keyNames[i] UTF8String]);
        if ([value isKindOfClass: [NSArray class]]) {
            printf("array%lu", (unsigned long) [value count]);
            if ([value count] && CFGetTypeID((__bridge CFTypeRef) [value firstObject]) == CTFontDescriptorGetTypeID()) {
                printf("(same:");
                for (id d in value) {
                    NSUInteger at = [input indexOfObjectIdenticalTo: d], equal = [input indexOfObject: d];
                    printf("%ld/%ld,", at == NSNotFound ? -1L : (long) at, equal == NSNotFound ? -1L : (long) equal);
                }
                printf(")");
            }
        } else if ([value isKindOfClass: [NSNumber class]]) {
            printf("number(%g)", [value doubleValue]);
        } else if ([value isKindOfClass: [NSError class]]) {
            printf("error(domainIsFontManager %d code %ld userInfo %lu)",
                   [[value domain] isEqualToString: (__bridge NSString *) kCTFontManagerErrorDomain], (long) [value code],
                   (unsigned long) [[value userInfo] count]);
        } else if (CFGetTypeID((__bridge CFTypeRef) value) == CTFontDescriptorGetTypeID()) {
            printf("descriptor(identical %ld equal %ld)", (long) (NSInteger) [input indexOfObjectIdenticalTo: value],
                   (long) (NSInteger) [input indexOfObject: value]);
        } else
            printf("other");
    }
    for (id key in info) {
        if ([keys containsObject: key]) continue;
        id value = info[key];
        printf(" unknownKey(length %lu number %d %g array %d)", (unsigned long) [key length], [value isKindOfClass: [NSNumber class]],
               [value isKindOfClass: [NSNumber class]] ? [value doubleValue] : -1, [value isKindOfClass: [NSArray class]]);
    }
    NSArray *result = info[keys[2]];
    if (result) {
        id source = info[keys[0]];
        printf(" namesAsCreateMatching=%d", [names(result) isEqualToArray: names(reference(source ? @[source] : input))]);
    }
}

int main(int argc, char **argv) {
    @autoreleasepool {
        setvbuf(stdout, NULL, _IONBF, 0);
        keys = @[(__bridge id) kCTFontDescriptorMatchingSourceDescriptor, (__bridge id) kCTFontDescriptorMatchingDescriptors,
                 (__bridge id) kCTFontDescriptorMatchingResult, (__bridge id) kCTFontDescriptorMatchingPercentage,
                 (__bridge id) kCTFontDescriptorMatchingCurrentAssetSize,
                 (__bridge id) kCTFontDescriptorMatchingTotalDownloadedSize,
                 (__bridge id) kCTFontDescriptorMatchingTotalAssetSize, (__bridge id) kCTFontDescriptorMatchingError];
        keyNames = @[@"Source", @"Descriptors", @"Result", @"Percentage", @"CurrentAssetSize", @"TotalDownloadedSize",
                     @"TotalAssetSize", @"Error"];
        NSString *kind = @(argv[1]), *mode = argc > 3 ? @(argv[3]) : @"";
        int refuse = argc > 2 ? atoi(argv[2]) : -1;
        if ([kind isEqualToString: @"constants"]) {
            printf("source value is CTFontDescriptorMatchingSourceDescriptor %d\n",
                   [keys[0] isEqualToString: @"CTFontDescriptorMatchingSourceDescriptor"]);
            for (NSUInteger i = 0; i < keys.count; i++)
                printf("%s value is guess %d\n", [keyNames[i] UTF8String],
                       [keys[i] isEqualToString: [@"CTFontDescriptorMatching" stringByAppendingString: keyNames[i]]]);
            printf("states %d %d %d %d %d %d %d %d %d\n", (int) kCTFontDescriptorMatchingDidBegin,
                   (int) kCTFontDescriptorMatchingDidFinish, (int) kCTFontDescriptorMatchingWillBeginQuerying,
                   (int) kCTFontDescriptorMatchingStalled, (int) kCTFontDescriptorMatchingWillBeginDownloading,
                   (int) kCTFontDescriptorMatchingDownloading, (int) kCTFontDescriptorMatchingDidFinishDownloading,
                   (int) kCTFontDescriptorMatchingDidMatch, (int) kCTFontDescriptorMatchingDidFailWithError);
            return 0;
        }
        id yes = CFBridgingRelease(named(kCTFontNameAttribute, @"Helvetica"));
        id yes2 = CFBridgingRelease(named(kCTFontNameAttribute, @"Courier"));
        id family = CFBridgingRelease(named(kCTFontFamilyNameAttribute, @"Helvetica"));
        id no = CFBridgingRelease(named(kCTFontNameAttribute, @"DarlingNoSuchFont-Qzx"));
        id no2 = CFBridgingRelease(named(kCTFontNameAttribute, @"DarlingNoOtherFont-Qzx"));
        id wrongFamily = CFBridgingRelease(CTFontDescriptorCreateWithAttributes((__bridge CFDictionaryRef)
                @{(__bridge NSString *) kCTFontNameAttribute: @"Helvetica",
                  (__bridge NSString *) kCTFontFamilyNameAttribute: @"DarlingNoSuchFamily"}));
        NSDictionary *inputs = @{@"yes": @[yes], @"no": @[no], @"yesno": @[yes, no], @"noyes": @[no, yes],
                                 @"yesyes": @[yes, yes2], @"nono": @[no, no2], @"family": @[family], @"empty": @[],
                                 @"twice": @[yes, yes], @"wrongfamily": @[wrongFamily]};
        NSArray *input = inputs[kind];
        if ([mode isEqualToString: @"mandName"])
            mandatory = (CFSetRef) CFBridgingRetain([NSSet setWithObject: (__bridge id) kCTFontNameAttribute]);
        if ([mode isEqualToString: @"mandFamily"])
            mandatory = (CFSetRef) CFBridgingRetain([NSSet setWithObject: (__bridge id) kCTFontFamilyNameAttribute]);
        CFArrayRef plain = input.count ? CTFontDescriptorCreateMatchingFontDescriptors((__bridge CTFontDescriptorRef) input[0], NULL) : NULL;
        CFArrayRef must = input.count ? CTFontDescriptorCreateMatchingFontDescriptors((__bridge CTFontDescriptorRef) input[0], mandatory) : NULL;
        printf("CreateMatching of the first: NULL set %ld, given set %ld (-1 is NULL)\n", plain ? CFArrayGetCount(plain) : -1L,
               must ? CFArrayGetCount(must) : -1L);
        dispatch_semaphore_t done = dispatch_semaphore_create(0);
        __block int count = 0, inside = 0, overlapped = 0;
        __block BOOL returned = NO;
        CTFontDescriptorProgressHandler handler = ^bool(CTFontDescriptorMatchingState state, CFDictionaryRef info) {
            if (inside++) overlapped = 1;
            const char *label = dispatch_queue_get_label(DISPATCH_CURRENT_QUEUE_LABEL);
            printf("state %d main %d caller %d mainQueue %d afterReturn %d", (int) state, (int) [NSThread isMainThread],
                   (int) pthread_equal(pthread_self(), caller),
                   label && !strcmp(label, dispatch_queue_get_label(dispatch_get_main_queue())), returned);
            if (info) describe((__bridge NSDictionary *) info, input); else printf(" info NULL");
            bool answer = (int) state != refuse;
            printf(" answer %d\n", answer);
            count++;
            if (state == kCTFontDescriptorMatchingDidBegin) usleep(200000); // does the call wait?
            inside--;
            if (state == kCTFontDescriptorMatchingDidFinish) dispatch_semaphore_signal(done);
            return answer;
        };
        __block bool result = false;
        void (^call)(void) = ^{
            caller = pthread_self();
            result = CTFontDescriptorMatchFontDescriptorsWithProgressHandler((__bridge CFArrayRef) input, mandatory,
                    [mode isEqualToString: @"nohandler"] ? NULL : handler);
            returned = YES;
            printf("returned %d after %d calls\n", result, count);
        };
        if ([mode isEqualToString: @"background"]) {
            dispatch_async(dispatch_get_global_queue(0, 0), call);
        } else
            call();
        // first without a run loop on the main thread, then with one
        long late = dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC));
        printf("finished without a run loop %d (%d calls)\n", !late, count);
        if (late) {
            [[NSRunLoop mainRunLoop] runUntilDate: [NSDate dateWithTimeIntervalSinceNow: 5]];
            printf("after a run loop: %d calls\n", count);
        }
        [[NSRunLoop mainRunLoop] runUntilDate: [NSDate dateWithTimeIntervalSinceNow: 0.5]];
        printf("total %d overlapped %d\n", count, overlapped);
    }
    return 0;
}
