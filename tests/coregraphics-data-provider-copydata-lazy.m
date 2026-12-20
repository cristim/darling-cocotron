#import <CoreGraphics/CoreGraphics.h>
#import <Foundation/Foundation.h>
#include <dlfcn.h>
#include <stdio.h>
#include <string.h>

// Onyx2D's O2DataProviderCopyData read the provider's data field directly, so a provider that makes its data on
// demand (the callback providers of CGDataProviderCreateDirect and CreateSequential) answered NULL until something
// else had read it; the image decoders call it (PNG, TIFF, JPEG). It must ask the provider for its data. Both the
// Onyx2D function and the CoreGraphics one are checked on providers nothing has read yet. The callback providers'
// own behaviour is a GUESS (not in the public documentation, see coregraphics-data-provider-callbacks-guesses).
typedef CFDataRef (*CopyDataFn)(void *);
typedef CGDataProviderRef (*DirectFn)(void *, off_t, const CGDataProviderDirectCallbacks *);
typedef CGDataProviderRef (*SequentialFn)(void *, const CGDataProviderSequentialCallbacks *);

static int failures;
#define EXPECT(condition, message) \
    do { if (!(condition)) { printf("FAIL: %s\n", message); failures++; } } while (0)

static const char bytes[] = "0123456789abcdefghij";
static const void *getPointer(void *info) { return bytes; }
static size_t seqGet(void *info, void *buffer, size_t count) {
    size_t *offset = info;
    size_t n = sizeof bytes - 1 - *offset;
    if (n > count) n = count;
    memcpy(buffer, bytes + *offset, n);
    *offset += n;
    return n;
}
static void seqRewind(void *info) { *(size_t *) info = 0; }

int main(void) {
    setvbuf(stdout, NULL, _IONBF, 0);
    CopyDataFn o2CopyData = (CopyDataFn) dlsym(RTLD_DEFAULT, "O2DataProviderCopyData");
    DirectFn createDirect = (DirectFn) dlsym(RTLD_DEFAULT, "CGDataProviderCreateDirect");
    SequentialFn createSequential = (SequentialFn) dlsym(RTLD_DEFAULT, "CGDataProviderCreateSequential");
    if (!o2CopyData || !createDirect || !createSequential) { printf("FAIL: the names are exported\n"); return 1; }
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];

    CGDataProviderDirectCallbacks direct = { 0, getPointer, NULL, NULL, NULL };
    CGDataProviderRef d = createDirect(NULL, sizeof bytes - 1, &direct);
    CFDataRef data = o2CopyData(d);
    EXPECT(data != NULL && CFDataGetLength(data) == (CFIndex) sizeof bytes - 1 && memcmp(CFDataGetBytePtr(data), bytes, sizeof bytes - 1) == 0,
           "O2DataProviderCopyData returns the bytes of a direct provider nothing has read yet");
    if (data) CFRelease(data);

    size_t offset = 0;
    CGDataProviderSequentialCallbacks seq = { 0, seqGet, NULL, seqRewind, NULL };
    CGDataProviderRef s = createSequential(&offset, &seq);
    data = o2CopyData(s);
    EXPECT(data != NULL && CFDataGetLength(data) == (CFIndex) sizeof bytes - 1, "O2DataProviderCopyData returns the bytes of a sequential provider nothing has read yet");
    if (data) CFRelease(data);
    data = CGDataProviderCopyData(s);
    EXPECT(data != NULL && CFDataGetLength(data) == (CFIndex) sizeof bytes - 1, "CGDataProviderCopyData returns the same bytes");
    if (data) CFRelease(data);

    CFDataRef source = CFDataCreate(NULL, (const UInt8 *) bytes, 5);
    CGDataProviderRef plain = CGDataProviderCreateWithCFData(source);
    data = o2CopyData(plain);
    EXPECT(data != NULL && CFDataGetLength(data) == 5 && memcmp(CFDataGetBytePtr(data), bytes, 5) == 0, "an ordinary data provider still answers its data");
    if (data) CFRelease(data);
    EXPECT(o2CopyData(NULL) == NULL, "NULL gives NULL");

    CGDataProviderRelease(d); CGDataProviderRelease(s); CGDataProviderRelease(plain); CFRelease(source);
    [pool release];
    if (failures) { printf("%d failure(s)\n", failures); return 1; }
    printf("PASS\n");
    return 0;
}
