// Our own program, public API only. Prints counts, yes/no and lengths; no font name of the system.
#import <Foundation/Foundation.h>
#import <CoreText/CoreText.h>

static NSArray *names(void) { return CFBridgingRelease(CTFontManagerCopyAvailablePostScriptNames()); }

static void order(const char *label, NSArray *list, NSComparisonResult (^compare)(NSString *, NSString *)) {
    NSUInteger bad = 0;
    for (NSUInteger i = 1; i < list.count; i++)
        if (compare(list[i - 1], list[i]) == NSOrderedDescending) bad++;
    printf("order %s: inversions %lu\n", label, (unsigned long) bad);
}

static void orders(const char *what, NSArray *list) {
    printf("-- order of %s (%lu)\n", what, (unsigned long) list.count);
    order("literal", list, ^(NSString *a, NSString *b) { return [a compare: b options: NSLiteralSearch]; });
    order("caseInsensitive", list, ^(NSString *a, NSString *b) { return [a caseInsensitiveCompare: b]; });
    order("localized", list, ^(NSString *a, NSString *b) { return [a localizedCompare: b]; });
    order("localizedCaseInsensitive", list, ^(NSString *a, NSString *b) { return [a localizedCaseInsensitiveCompare: b]; });
    order("localizedStandard", list, ^(NSString *a, NSString *b) { return [a localizedStandardCompare: b]; });
}

static NSUInteger occurrences(NSArray *list, NSString *name) {
    NSUInteger n = 0;
    for (NSString *each in list) if ([each isEqualToString: name]) n++;
    return n;
}

static NSArray *dotted(NSArray *list, BOOL dot) {
    return [list filteredArrayUsingPredicate: [NSPredicate predicateWithBlock: ^BOOL(NSString *s, id unused) { return [s hasPrefix: @"."] == dot; }]];
}

int main(int argc, char **argv) {
    @autoreleasepool {
        CFArrayRef raw = CTFontManagerCopyAvailablePostScriptNames();
        printf("null: %d\n", raw == NULL);
        NSArray *list = CFBridgingRelease(raw);
        NSUInteger notString = 0, empty = 0;
        NSMutableSet *folded = [NSMutableSet set];
        for (id n in list) {
            if (![n isKindOfClass: [NSString class]]) notString++;
            else if ([n length] == 0) empty++;
            else [folded addObject: [n lowercaseString]];
        }
        NSSet *set = [NSSet setWithArray: list];
        printf("count %lu distinct %lu distinctFolded %lu notString %lu empty %lu dot %lu\n", (unsigned long) list.count,
               (unsigned long) set.count, (unsigned long) folded.count, (unsigned long) notString, (unsigned long) empty,
               (unsigned long) dotted(list, YES).count);
        printf("second call equal %d\n", [names() isEqualToArray: list]);
        orders("all", list);
        orders("without dot", dotted(list, NO));
        orders("dot only", dotted(list, YES));

        NSUInteger same[2] = {0}, other[2] = {0};
        NSMutableSet *familiesOfNames = [NSMutableSet set];
        for (NSString *n in list) {
            CTFontRef font = CTFontCreateWithName((__bridge CFStringRef) n, 12, NULL);
            NSString *got = CFBridgingRelease(CTFontCopyPostScriptName(font));
            NSString *family = CFBridgingRelease(CTFontCopyFamilyName(font));
            int dot = [n hasPrefix: @"."];
            if ([got isEqualToString: n]) { same[dot]++; if (family) [familiesOfNames addObject: family]; }
            else other[dot]++;
            CFRelease(font);
        }
        printf("create by name: plain same %lu other %lu; dot same %lu other %lu\n", (unsigned long) same[0],
               (unsigned long) other[0], (unsigned long) same[1], (unsigned long) other[1]);

        NSArray *families = CFBridgingRelease(CTFontManagerCopyAvailableFontFamilyNames());
        NSSet *familySet = [NSSet setWithArray: families];
        NSMutableSet *outside = [familiesOfNames mutableCopy]; [outside minusSet: familySet];
        NSMutableSet *uncovered = [familySet mutableCopy]; [uncovered minusSet: familiesOfNames];
        printf("families %lu dot %lu; families of the names %lu, not in the family list %lu (dot %lu); listed families with no name %lu\n",
               (unsigned long) families.count, (unsigned long) dotted(families, YES).count,
               (unsigned long) familiesOfNames.count, (unsigned long) outside.count,
               (unsigned long) dotted(outside.allObjects, YES).count, (unsigned long) uncovered.count);

        NSArray *urls = CFBridgingRelease(CTFontManagerCopyAvailableFontURLs());
        NSMutableSet *fragments = [NSMutableSet set];
        for (NSURL *url in urls)
            if ([url.fragment hasPrefix: @"postscript-name="])
                [fragments addObject: [[url.fragment substringFromIndex: 16] stringByRemovingPercentEncoding]];
        NSMutableSet *both = [fragments mutableCopy]; [both intersectSet: set];
        printf("urls %lu fragment names %lu, in the names %lu\n", (unsigned long) urls.count,
               (unsigned long) fragments.count, (unsigned long) both.count);

        NSString *dir = [[NSFileManager defaultManager] currentDirectoryPath];
        struct { const char *file; NSString *name; } fonts[] = {
            {"a.ttf", @"DarlingVerticalTest-Regular"}, {"dot.ttf", @".DarlingDotNameTestx-Regular"},
            {"low.ttf", @"aarlingverticaltest-Regular"}, {"twin.ttf", @"DarlingVerticalTest-Regular"},
        };
        for (int i = 0; i < 4; i++) {
            NSString *path = [dir stringByAppendingPathComponent: @(fonts[i].file)];
            NSArray *before = names();
            CFErrorRef error = NULL;
            bool ok = CTFontManagerRegisterFontsForURL((__bridge CFURLRef) [NSURL fileURLWithPath: path], kCTFontManagerScopeProcess, &error);
            NSArray *after = names();
            NSUInteger at = [after indexOfObject: fonts[i].name];
            printf("register %s (name length %lu): ok %d code %ld count %lu -> %lu, occurrences %lu -> %lu, index %ld\n",
                   fonts[i].file, (unsigned long) fonts[i].name.length, ok, error ? (long) CFErrorGetCode(error) : 0,
                   (unsigned long) before.count, (unsigned long) after.count,
                   (unsigned long) occurrences(before, fonts[i].name), (unsigned long) occurrences(after, fonts[i].name),
                   at == NSNotFound ? -1L : (long) at);
        }
        orders("after registration", names());
        for (int i = 3; i >= 0; i--) {
            NSString *path = [dir stringByAppendingPathComponent: @(fonts[i].file)];
            bool ok = CTFontManagerUnregisterFontsForURL((__bridge CFURLRef) [NSURL fileURLWithPath: path], kCTFontManagerScopeProcess, NULL);
            NSArray *after = names();
            printf("unregister %s: ok %d count %lu occurrences %lu\n", fonts[i].file, ok,
                   (unsigned long) after.count, (unsigned long) occurrences(after, fonts[i].name));
        }
        printf("equal to the first answer %d\n", [names() isEqualToArray: list]);

        NSData *data = [NSData dataWithContentsOfFile: [dir stringByAppendingPathComponent: @"a.ttf"]];
        CGDataProviderRef provider = CGDataProviderCreateWithCFData((__bridge CFDataRef) data);
        CGFontRef graphics = CGFontCreateWithDataProvider(provider);
        bool ok = CTFontManagerRegisterGraphicsFont(graphics, NULL);
        printf("graphics register ok %d count %lu occurrences %lu\n", ok, (unsigned long) names().count,
               (unsigned long) occurrences(names(), @"DarlingVerticalTest-Regular"));
        ok = CTFontManagerUnregisterGraphicsFont(graphics, NULL);
        printf("graphics unregister ok %d count %lu\n", ok, (unsigned long) names().count);
    }
    return 0;
}
