#import <CoreGraphics/CoreGraphics.h>
#import <Foundation/Foundation.h>
#include <dlfcn.h>
#include <signal.h>
#include <stdio.h>
#include <string.h>
#include <sys/resource.h>
#include <sys/wait.h>
#include <unistd.h>

// CGPDFContextCreateWithURL (documented: EXPECT_DOC), CGPDFContextBeginTag and CGPDFContextEndTag (GUESS, not in the
// public documentation: accepted, the PDF stays untagged and valid) and CGPDFContextSetURLForRect (documented
// prototype, effect not implemented: it must abort naming itself instead of dropping the link silently). Names are
// looked up with dlsym: the stock link line of the harness does not export them.
typedef CGContextRef (*CreateURLFn)(CFURLRef, const CGRect *, CFDictionaryRef);
typedef void (*BeginTagFn)(CGContextRef, int, CFDictionaryRef);
typedef void (*EndTagFn)(CGContextRef);
typedef void (*SetURLFn)(CGContextRef, CFURLRef, CGRect);

static int failures;
#define EXPECT_DOC(condition, message) \
    do { if (!(condition)) { printf("FAIL (documented contract): %s\n", message); failures++; } } while (0)
#define EXPECT_GUESS(condition, message) \
    do { if (!(condition)) { printf("FAIL (GUESS, not in the public documentation): %s\n", message); failures++; } } while (0)

static int linkAborts(SetURLFn setURL, CGContextRef ctx, CFURLRef url) {
    int fds[2];
    pipe(fds);
    fflush(stdout);
    pid_t child = fork();
    if (child == 0) {
        dup2(fds[1], STDERR_FILENO); close(fds[0]); close(fds[1]);
        setrlimit(RLIMIT_CORE, &(struct rlimit){ 0, 0 });
        setURL(ctx, url, CGRectMake(0, 0, 10, 10));
        _exit(0);
    }
    close(fds[1]);
    char message[512] = {0}; size_t length = 0; ssize_t got;
    while ((got = read(fds[0], message + length, sizeof message - 1 - length)) > 0) length += (size_t) got;
    close(fds[0]);
    int status = 0; waitpid(child, &status, 0);
    return WIFSIGNALED(status) && WTERMSIG(status) == SIGABRT && strstr(message, "CGPDFContextSetURLForRect") != NULL;
}

int main(void) {
    setvbuf(stdout, NULL, _IONBF, 0);
    CreateURLFn createURL = (CreateURLFn) dlsym(RTLD_DEFAULT, "CGPDFContextCreateWithURL");
    BeginTagFn beginTag = (BeginTagFn) dlsym(RTLD_DEFAULT, "CGPDFContextBeginTag");
    EndTagFn endTag = (EndTagFn) dlsym(RTLD_DEFAULT, "CGPDFContextEndTag");
    SetURLFn setURL = (SetURLFn) dlsym(RTLD_DEFAULT, "CGPDFContextSetURLForRect");
    if (!createURL || !beginTag || !endTag || !setURL) { printf("FAIL: the four PDF context functions are exported\n"); return 1; }
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];

    char path[] = "/tmp/cg-pdf-url-XXXXXX";
    int fd = mkstemp(path);
    if (fd < 0) { printf("FAIL: setup (temp file)\n"); return 1; }
    close(fd);
    CFStringRef cfpath = CFStringCreateWithCString(NULL, path, kCFStringEncodingUTF8);
    CFURLRef url = CFURLCreateWithFileSystemPath(NULL, cfpath, kCFURLPOSIXPathStyle, false);

    CGRect box = CGRectMake(0, 0, 200, 100);
    CGContextRef ctx = createURL(url, &box, NULL);
    EXPECT_DOC(ctx != NULL, "a PDF context is made for a writable file URL");
    if (ctx) {
        CGPDFContextBeginPage(ctx, NULL);
        beginTag(ctx, 200, NULL);
        CGContextFillRect(ctx, CGRectMake(10, 10, 50, 50));
        endTag(ctx);
        CGPDFContextEndPage(ctx);
        EXPECT_GUESS(linkAborts(setURL, ctx, url), "CGPDFContextSetURLForRect aborts naming itself (no link annotation support)");
        CGPDFContextClose(ctx);
        CGContextRelease(ctx);
    }
    NSData *file = [NSData dataWithContentsOfFile:[NSString stringWithUTF8String:path]];
    EXPECT_DOC(file != nil && [file length] > 20 && memcmp([file bytes], "%PDF-", 5) == 0, "the file holds a PDF");
    const char *needle = "%%EOF";
    EXPECT_DOC(file != nil && [file length] > 5 && memmem([file bytes], [file length], needle, 5) != NULL, "the PDF is complete (EOF marker)");
    EXPECT_GUESS(file != nil && memmem([file bytes], [file length], "/StructTreeRoot", 15) == NULL, "the accepted tags leave the PDF untagged");

    CGDataProviderRef provider = CGDataProviderCreateWithCFData((CFDataRef) file);
    CGPDFDocumentRef doc = provider ? CGPDFDocumentCreateWithProvider(provider) : NULL;
    EXPECT_DOC(doc != NULL && CGPDFDocumentGetNumberOfPages(doc) == 1, "the PDF opens with one page");
    CGPDFPageRef page = doc ? CGPDFDocumentGetPage(doc, 1) : NULL;
    CGRect got = page ? CGPDFPageGetBoxRect(page, kCGPDFMediaBox) : CGRectZero;
    EXPECT_DOC(page != NULL && got.size.width == 200 && got.size.height == 100, "the media box given is the page's media box");
    if (doc) CGPDFDocumentRelease(doc);
    if (provider) CGDataProviderRelease(provider);

    // Default media box, 612 x 792.
    ctx = createURL(url, NULL, NULL);
    EXPECT_DOC(ctx != NULL, "a NULL media box is accepted");
    if (ctx) {
        CGPDFContextBeginPage(ctx, NULL);
        CGPDFContextEndPage(ctx);
        CGPDFContextClose(ctx);
        CGContextRelease(ctx);
        file = [NSData dataWithContentsOfFile:[NSString stringWithUTF8String:path]];
        CGDataProviderRef p2 = CGDataProviderCreateWithCFData((CFDataRef) file);
        CGPDFDocumentRef d2 = p2 ? CGPDFDocumentCreateWithProvider(p2) : NULL;
        CGPDFPageRef page2 = d2 ? CGPDFDocumentGetPage(d2, 1) : NULL;
        CGRect box2 = page2 ? CGPDFPageGetBoxRect(page2, kCGPDFMediaBox) : CGRectZero;
        EXPECT_DOC(page2 != NULL && box2.size.width == 612 && box2.size.height == 792, "a NULL media box means 612 x 792");
        if (d2) CGPDFDocumentRelease(d2);
        if (p2) CGDataProviderRelease(p2);
    }
    unlink(path);

    // Failures.
    CFURLRef missing = CFURLCreateWithFileSystemPath(NULL, CFSTR("/nonexistent-directory-for-cg-test/out.pdf"), kCFURLPOSIXPathStyle, false);
    EXPECT_DOC(createURL(missing, &box, NULL) == NULL, "a file that cannot be created gives NULL");
    CFRelease(missing);
    CFURLRef http = CFURLCreateWithString(NULL, CFSTR("http://127.0.0.1:9/out.pdf"), NULL);
    EXPECT_GUESS(createURL(http, &box, NULL) == NULL, "a non-file URL gives NULL (no network is touched)");
    CFRelease(http);
    char path2[] = "/tmp/cg-pdf-url2-XXXXXX";
    int fd2 = mkstemp(path2);
    if (fd2 < 0) { printf("FAIL: setup (second temp file)\n"); return 1; }
    close(fd2);
    char spec[128];
    snprintf(spec, sizeof spec, "http://127.0.0.1:9%s", path2);
    CFStringRef cfspec = CFStringCreateWithCString(NULL, spec, kCFStringEncodingUTF8);
    CFURLRef httpWithPath = CFURLCreateWithString(NULL, cfspec, NULL);
    CGContextRef notFile = createURL(httpWithPath, &box, NULL);
    EXPECT_GUESS(notFile == NULL, "a non-file URL gives NULL even when its path names a writable file");
    if (notFile) CGContextRelease(notFile);
    CFRelease(httpWithPath); CFRelease(cfspec);
    unlink(path2);
    EXPECT_DOC(createURL(NULL, &box, NULL) == NULL, "a NULL URL gives NULL");
    CFRelease(url);
    CFRelease(cfpath);
    [pool release];
    if (failures) { printf("%d failure(s)\n", failures); return 1; }
    printf("PASS\n");
    return 0;
}
