// A font with no face has no face attribute in its descriptor, and -[NSFont fontDescriptor] says so in the log once per process
// and font name, not on every call. No font without a face can be made here, so the test drives the reporter that
// -fontDescriptor calls for such a font: +[NSFont _reportFontWithoutFace:] answers YES (and logs) the first time for a name, NO after.
#import <AppKit/AppKit.h>
#include <objc/message.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>

static void expect(BOOL c, NSString *m)
{
    if (!c)
    {
        printf("FAIL: %s\n", [m UTF8String]);
        fflush(stdout);
        exit(1);
    }
}

static NSUInteger count(NSString *haystack, NSString *needle)
{
    return [[haystack componentsSeparatedByString:needle] count] - 1;
}

int main(void)
{
    @autoreleasepool
    {
        SEL report = NSSelectorFromString(@"_reportFontWithoutFace:");
        expect([NSFont respondsToSelector:report], @"NSFont reports a font without a face");
        BOOL (*send)(id, SEL, NSString *) = (BOOL(*)(id, SEL, NSString *))objc_msgSend;

        char path[] = "/tmp/no-face-report-XXXXXX";
        int fd = mkstemp(path);
        expect(fd >= 0, @"temporary file");
        close(fd);
        expect(freopen(path, "w", stderr) != NULL, @"redirect stderr");

        expect(send([NSFont class], report, @"FontA") == YES, @"the first report of a name is made");
        expect(send([NSFont class], report, @"FontA") == NO, @"the second report of the same name is not");
        expect(send([NSFont class], report, @"FontA") == NO, @"nor the third");
        expect(send([NSFont class], report, @"FontB") == YES, @"another name is reported");
        fflush(stderr);

        NSData *data = [NSData dataWithContentsOfFile:@(path)];
        NSString *log = data ? [[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] autorelease] : @"";
        unlink(path);
        expect(count(log, @"NSFont: -fontDescriptor: font") == 2, [NSString stringWithFormat:@"two reports are logged, got %lu", (unsigned long)count(log, @"NSFont: -fontDescriptor: font")]);
        expect(count(log, @"FontA") == 1 && count(log, @"FontB") == 1, @"each name once");
        printf("appkit-font-descriptor-no-face-report: ok\n");
    }
    return 0;
}
