#import <CoreGraphics/CoreGraphics.h>
#import <Foundation/Foundation.h>
#include <dlfcn.h>
#include <stdio.h>
#include <stdlib.h>
#include <signal.h>
#include <string.h>
#include <sys/resource.h>
#include <sys/wait.h>
#include <unistd.h>

// CGDataProviderCreateDirect, CGDataProviderCreateSequential and CGDataProviderCreateWithURL. The callback contracts
// are public documentation (EXPECT_DOC). What is not in the public documentation is a GUESS (EXPECT_GUESS): the bytes
// are fetched lazily on the first use of the data, once, and cached; releaseInfo runs exactly once when the provider
// dies even if nothing was read; a file URL is read at creation; other URL schemes give NULL; a failed creation does
// not call releaseInfo. The names are looked up with dlsym: the stock link line of the harness does not export them.
typedef CGDataProviderRef (*DirectFn)(void *, off_t, const CGDataProviderDirectCallbacks *);
typedef CGDataProviderRef (*SequentialFn)(void *, const CGDataProviderSequentialCallbacks *);
typedef CGDataProviderRef (*URLFn)(CFURLRef);

static int failures;
#define EXPECT_DOC(condition, message) \
    do { if (!(condition)) { printf("FAIL (documented contract): %s\n", message); failures++; } } while (0)
#define EXPECT_GUESS(condition, message) \
    do { if (!(condition)) { printf("FAIL (GUESS, not in the public documentation): %s\n", message); failures++; } } while (0)

#define SOURCE_SIZE 150000

static unsigned char source[SOURCE_SIZE];

typedef struct {
    unsigned pointerCalls, pointerReleases, positionCalls, releaseInfoCalls;
    off_t lastPosition;
    int positionsAscending;
    size_t limit;       // getBytesAtPosition serves bytes only below this offset
    const void *handedOut;
} DirectInfo;

static const void *getPointer(void *info) { DirectInfo *i = info; i->pointerCalls++; i->handedOut = source; return source; }
static void releasePointer(void *info, const void *pointer) {
    DirectInfo *i = info;
    i->pointerReleases++;
    if (pointer != i->handedOut) i->pointerReleases += 100;
}
static size_t getAtPosition(void *info, void *buffer, off_t position, size_t count) {
    DirectInfo *i = info;
    if (i->positionCalls > 0 && position <= i->lastPosition) i->positionsAscending = 0;
    i->positionCalls++;
    i->lastPosition = position;
    if ((size_t) position >= i->limit) return 0;
    if ((size_t) position + count > i->limit) count = i->limit - (size_t) position;
    memcpy(buffer, source + position, count);
    return count;
}
static void releaseDirectInfo(void *info) { ((DirectInfo *) info)->releaseInfoCalls++; }

typedef struct {
    size_t total, offset;
    unsigned rewinds, reads, releaseInfoCalls;
    int rewindBeforeFirstRead;
} SeqInfo;

static size_t seqGetBytes(void *info, void *buffer, size_t count) {
    SeqInfo *i = info;
    if (i->reads == 0 && i->rewinds > 0) i->rewindBeforeFirstRead = 1;
    i->reads++;
    size_t n = i->total - i->offset;
    if (n > 10) n = 10;
    if (n > count) n = count;
    memcpy(buffer, source + i->offset, n);
    i->offset += n;
    return n;
}
static off_t seqSkip(void *info, off_t count) { SeqInfo *i = info; i->offset += (size_t) count; return count; }
static void seqRewind(void *info) { SeqInfo *i = info; i->rewinds++; i->offset = 0; }
static void seqRelease(void *info) { ((SeqInfo *) info)->releaseInfoCalls++; }

static int sameBytes(CFDataRef data, size_t length) {
    return data != NULL && (size_t) CFDataGetLength(data) == length && memcmp(CFDataGetBytePtr(data), source, length) == 0;
}

typedef struct { CGDataProviderRef provider; } ReentrantInfo;
static const void *reentrantPointer(void *info) {
    CFDataRef again = CGDataProviderCopyData(((ReentrantInfo *) info)->provider);
    if (again) CFRelease(again);
    return source;
}

// A callback that reads its own provider: runs in a child; 0 = the child finished (a deadlock would be killed by the
// alarm), the message names the problem and the child aborted.
static int reentrantAborts(DirectFn createDirect) {
    int fds[2];
    pipe(fds);
    fflush(stdout);
    pid_t child = fork();
    if (child == 0) {
        dup2(fds[1], STDERR_FILENO); close(fds[0]); close(fds[1]);
        setrlimit(RLIMIT_CORE, &(struct rlimit){ 0, 0 });
        alarm(20);
        ReentrantInfo info = {0};
        CGDataProviderDirectCallbacks cb = { 0, reentrantPointer, NULL, NULL, NULL };
        info.provider = createDirect(&info, 10, &cb);
        CFDataRef d = CGDataProviderCopyData(info.provider);
        _exit(d != NULL ? 0 : 1);
    }
    close(fds[1]);
    char message[512] = {0}; size_t length = 0; ssize_t got;
    while ((got = read(fds[0], message + length, sizeof message - 1 - length)) > 0) length += (size_t) got;
    close(fds[0]);
    int status = 0; waitpid(child, &status, 0);
    return WIFSIGNALED(status) && WTERMSIG(status) == SIGABRT && strstr(message, "callback used the provider it belongs to") != NULL;
}

int main(void) {
    setvbuf(stdout, NULL, _IONBF, 0);
    DirectFn createDirect = (DirectFn) dlsym(RTLD_DEFAULT, "CGDataProviderCreateDirect");
    SequentialFn createSequential = (SequentialFn) dlsym(RTLD_DEFAULT, "CGDataProviderCreateSequential");
    URLFn createWithURL = (URLFn) dlsym(RTLD_DEFAULT, "CGDataProviderCreateWithURL");
    if (!createDirect || !createSequential || !createWithURL) { printf("FAIL: the three creators are exported\n"); return 1; }
    for (size_t k = 0; k < SOURCE_SIZE; k++) source[k] = (unsigned char) (k * 7 + k / 251);
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];

    // Direct, byte pointer form.
    {
        DirectInfo info = {0};
        CGDataProviderDirectCallbacks cb = { 0, getPointer, releasePointer, NULL, releaseDirectInfo };
        CGDataProviderRef p = createDirect(&info, 100, &cb);
        EXPECT_DOC(p != NULL, "direct provider with a byte pointer callback is created");
        EXPECT_GUESS(info.pointerCalls == 0, "creation fetches no bytes (lazy)");
        CFDataRef d = CGDataProviderCopyData(p);
        EXPECT_DOC(sameBytes(d, 100), "CopyData returns the `size` bytes of the byte pointer");
        EXPECT_DOC(info.pointerCalls == 1 && info.pointerReleases == 1, "getBytePointer is paired with releaseBytePointer (the same pointer)");
        if (d) CFRelease(d);
        d = CGDataProviderCopyData(p);
        EXPECT_GUESS(sameBytes(d, 100) && info.pointerCalls == 1, "a second CopyData reuses the cached bytes (no second getBytePointer)");
        if (d) CFRelease(d);
        EXPECT_GUESS(info.releaseInfoCalls == 0, "releaseInfo has not run while the provider is alive");
        CGDataProviderRelease(p);
        EXPECT_GUESS(info.releaseInfoCalls == 1, "releaseInfo runs exactly once when the provider dies");
    }

    EXPECT_GUESS(reentrantAborts(createDirect), "a callback that reads its own provider aborts with a message instead of deadlocking");

    // Direct, getBytesAtPosition only, more than one 64 KiB chunk.
    {
        DirectInfo info = { .limit = SOURCE_SIZE, .positionsAscending = 1 };
        CGDataProviderDirectCallbacks cb = { 0, NULL, NULL, getAtPosition, releaseDirectInfo };
        CGDataProviderRef p = createDirect(&info, SOURCE_SIZE, &cb);
        EXPECT_DOC(p != NULL, "direct provider with only getBytesAtPosition is created");
        CFDataRef d = CGDataProviderCopyData(p);
        EXPECT_DOC(sameBytes(d, SOURCE_SIZE), "CopyData assembles all `size` bytes from getBytesAtPosition");
        EXPECT_DOC(info.positionCalls >= 3 && info.positionsAscending, "the positions requested ascend across several calls");
        if (d) CFRelease(d);
        CGDataProviderRelease(p);
        EXPECT_GUESS(info.releaseInfoCalls == 1, "releaseInfo runs once for the position provider");
    }

    // Direct, one byte more than a 64 KiB chunk: the last byte is not lost.
    {
        DirectInfo info = { .limit = 65537, .positionsAscending = 1 };
        CGDataProviderDirectCallbacks cb = { 0, NULL, NULL, getAtPosition, releaseDirectInfo };
        CGDataProviderRef p = createDirect(&info, 65537, &cb);
        CFDataRef d = CGDataProviderCopyData(p);
        EXPECT_DOC(sameBytes(d, 65537), "CopyData returns all `size` bytes when size is one more than a 64 KiB chunk");
        if (d) CFRelease(d);
        CGDataProviderRelease(p);
    }

    // Direct, the callback runs out of bytes before `size`: the data ends there.
    {
        DirectInfo info = { .limit = 70000, .positionsAscending = 1 };
        CGDataProviderDirectCallbacks cb = { 0, NULL, NULL, getAtPosition, releaseDirectInfo };
        CGDataProviderRef p = createDirect(&info, SOURCE_SIZE, &cb);
        CFDataRef d = CGDataProviderCopyData(p);
        EXPECT_GUESS(sameBytes(d, 70000), "a getBytesAtPosition that returns 0 early ends the data at that point");
        if (d) CFRelease(d);
        CGDataProviderRelease(p);
    }

    // Documented failures: no way to read, negative size, no callbacks. releaseInfo is not called (GUESS).
    {
        DirectInfo info = {0};
        CGDataProviderDirectCallbacks none = { 0, NULL, NULL, NULL, releaseDirectInfo };
        CGDataProviderDirectCallbacks ok = { 0, getPointer, releasePointer, NULL, releaseDirectInfo };
        EXPECT_DOC(createDirect(&info, 10, &none) == NULL, "direct provider without getBytePointer and getBytesAtPosition is NULL");
        EXPECT_DOC(createDirect(&info, -1, &ok) == NULL, "direct provider with a negative size is NULL");
        EXPECT_DOC(createDirect(&info, 10, NULL) == NULL, "direct provider without callbacks is NULL");
        EXPECT_GUESS(info.releaseInfoCalls == 0, "a failed creation does not call releaseInfo");
    }

    // Sequential.
    {
        SeqInfo info = { .total = 95 };
        CGDataProviderSequentialCallbacks cb = { 0, seqGetBytes, seqSkip, seqRewind, seqRelease };
        CGDataProviderRef p = createSequential(&info, &cb);
        EXPECT_DOC(p != NULL, "sequential provider is created");
        EXPECT_GUESS(info.reads == 0 && info.rewinds == 0, "creation reads nothing (lazy)");
        CFDataRef d = CGDataProviderCopyData(p);
        EXPECT_DOC(sameBytes(d, 95), "CopyData returns the bytes of the whole stream");
        EXPECT_DOC(info.reads >= 10, "the stream is read in the chunks the callback serves");
        EXPECT_GUESS(info.rewinds == 1 && info.rewindBeforeFirstRead, "the stream is rewound once, before the first read");
        if (d) CFRelease(d);
        unsigned reads = info.reads;
        d = CGDataProviderCopyData(p);
        EXPECT_GUESS(sameBytes(d, 95) && info.reads == reads && info.rewinds == 1, "a second CopyData reuses the cached bytes");
        if (d) CFRelease(d);
        CGDataProviderRelease(p);
        EXPECT_GUESS(info.releaseInfoCalls == 1, "releaseInfo runs exactly once for the sequential provider");
        SeqInfo unused = {0};
        p = createSequential(&unused, &cb);
        CGDataProviderRelease(p);
        EXPECT_GUESS(unused.releaseInfoCalls == 1 && unused.reads == 0, "releaseInfo runs even when no byte was read");
        CGDataProviderSequentialCallbacks noRead = { 0, NULL, seqSkip, seqRewind, seqRelease };
        EXPECT_DOC(createSequential(&unused, &noRead) == NULL, "sequential provider without getBytes is NULL");
        EXPECT_DOC(createSequential(&unused, NULL) == NULL, "sequential provider without callbacks is NULL");
    }

    // A direct provider as the data of an image: the decoders read it through the same object.
    {
        static const unsigned char pixels[16] = { 255,0,0,255, 0,255,0,255, 0,0,255,255, 255,255,255,255 };
        DirectInfo info = { .limit = 16, .positionsAscending = 1 };
        memcpy(source, pixels, 16);
        CGDataProviderDirectCallbacks cb = { 0, NULL, NULL, getAtPosition, releaseDirectInfo };
        CGDataProviderRef p = createDirect(&info, 16, &cb);
        CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
        CGImageRef image = CGImageCreate(2, 2, 8, 32, 8, rgb, kCGImageAlphaPremultipliedLast, p, NULL, false, kCGRenderingIntentDefault);
        EXPECT_GUESS(image != NULL, "an image can be created over a direct provider");
        unsigned char out[16] = {0};
        CGContextRef ctx = CGBitmapContextCreate(out, 2, 2, 8, 8, rgb, kCGImageAlphaPremultipliedLast);
        if (image && ctx) {
            CGContextDrawImage(ctx, CGRectMake(0, 0, 2, 2), image);
            int redSomewhere = 0;
            for (int k = 0; k < 4; k++) if (out[k * 4] == 255 && out[k * 4 + 1] == 0 && out[k * 4 + 2] == 0) redSomewhere = 1;
            EXPECT_GUESS(redSomewhere && info.positionCalls > 0, "the image decoder reads the pixels through the direct provider");
        }
        if (ctx) CGContextRelease(ctx);
        if (image) CGImageRelease(image);
        CGColorSpaceRelease(rgb);
        CGDataProviderRelease(p);
        EXPECT_GUESS(info.releaseInfoCalls == 1, "releaseInfo runs once after the image released the provider");
        for (size_t k = 0; k < SOURCE_SIZE; k++) source[k] = (unsigned char) (k * 7 + k / 251);
    }

    // URL.
    {
        char path[] = "/tmp/cg-provider-url-XXXXXX";
        int fd = mkstemp(path);
        if (fd < 0 || write(fd, source, 1234) != 1234) { printf("FAIL: setup (temp file)\n"); return 1; }
        close(fd);
        CFStringRef cfpath = CFStringCreateWithCString(NULL, path, kCFStringEncodingUTF8);
        CFURLRef url = CFURLCreateWithFileSystemPath(NULL, cfpath, kCFURLPOSIXPathStyle, false);
        CGDataProviderRef p = createWithURL(url);
        EXPECT_DOC(p != NULL, "a provider is made from an existing file URL");
        CFDataRef d = p ? CGDataProviderCopyData(p) : NULL;
        EXPECT_DOC(sameBytes(d, 1234), "the provider supplies the file's bytes");
        if (d) CFRelease(d);
        if (p) CGDataProviderRelease(p);
        unlink(path);
        EXPECT_DOC(createWithURL(url) == NULL, "a file URL whose file does not exist gives NULL");
        CFRelease(url);
        CFStringRef dirPath = CFSTR("/tmp");
        CFURLRef dirURL = CFURLCreateWithFileSystemPath(NULL, dirPath, kCFURLPOSIXPathStyle, true);
        EXPECT_GUESS(createWithURL(dirURL) == NULL, "a directory URL gives NULL");
        CFRelease(dirURL);
        CFURLRef http = CFURLCreateWithString(NULL, CFSTR("http://127.0.0.1:9/never.bin"), NULL);
        EXPECT_GUESS(createWithURL(http) == NULL, "a non-file URL gives NULL (no network is touched)");
        CFRelease(http);
        // A non-file URL whose path names a readable file is still not a file URL.
        char path2[] = "/tmp/cg-provider-url2-XXXXXX";
        int fd2 = mkstemp(path2);
        if (fd2 < 0 || write(fd2, source, 10) != 10) { printf("FAIL: setup (second temp file)\n"); return 1; }
        close(fd2);
        char spec[128];
        snprintf(spec, sizeof spec, "http://127.0.0.1:9%s", path2);
        CFStringRef cfspec = CFStringCreateWithCString(NULL, spec, kCFStringEncodingUTF8);
        CFURLRef httpWithPath = CFURLCreateWithString(NULL, cfspec, NULL);
        EXPECT_GUESS(createWithURL(httpWithPath) == NULL, "a non-file URL gives NULL even when its path names a readable file");
        CFRelease(httpWithPath); CFRelease(cfspec);
        unlink(path2);
        // A device or FIFO is not a regular file: /dev/zero would be read without limit and a FIFO would block forever.
        CFURLRef devNull = CFURLCreateWithFileSystemPath(NULL, CFSTR("/dev/null"), kCFURLPOSIXPathStyle, false);
        EXPECT_GUESS(createWithURL(devNull) == NULL, "a file URL that names a device (/dev/null) gives NULL: only regular files are read");
        CFRelease(devNull);
        EXPECT_DOC(createWithURL(NULL) == NULL, "a NULL URL gives NULL");
        CFRelease(cfpath);
    }

    [pool release];
    if (failures) { printf("%d failure(s)\n", failures); return 1; }
    printf("PASS\n");
    return 0;
}
