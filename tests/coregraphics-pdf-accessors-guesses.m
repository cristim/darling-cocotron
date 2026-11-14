#import <CoreGraphics/CoreGraphics.h>
#import <Foundation/Foundation.h>
#include <dlfcn.h>
#include <signal.h>
#include <stdio.h>
#include <string.h>
#include <sys/resource.h>
#include <sys/wait.h>
#include <unistd.h>

// CGPDFDictionaryGetDictionary, CGPDFDictionaryGetNumber, CGPDFDictionaryGetStream, CGPDFStreamCopyData and
// CGPDFPageGetDictionary. The result conventions are public documentation (EXPECT_DOC). Not in the public
// documentation, a GUESS (EXPECT_GUESS): a NULL out-parameter still reports whether the key matched, a stream is not
// a plain dictionary for GetDictionary, a NULL dictionary gives false, a DCT or JPX stream is returned still encoded
// with its format constant (the filters before it applied). The names are looked up with dlsym: the stock link line of the harness does not export them.
typedef bool (*GetDictFn)(CGPDFDictionaryRef, const char *, CGPDFDictionaryRef *);
typedef bool (*GetNumberFn)(CGPDFDictionaryRef, const char *, CGFloat *);
typedef bool (*GetStreamFn)(CGPDFDictionaryRef, const char *, CGPDFStreamRef *);
typedef CFDataRef (*CopyDataFn)(CGPDFStreamRef, int *);
typedef CGPDFDictionaryRef (*PageDictFn)(CGPDFPageRef);

static int failures;
#define EXPECT_DOC(condition, message) \
    do { if (!(condition)) { printf("FAIL (documented contract): %s\n", message); failures++; } } while (0)
#define EXPECT_GUESS(condition, message) \
    do { if (!(condition)) { printf("FAIL (GUESS, not in the public documentation): %s\n", message); failures++; } } while (0)

static const char contents[] = "0 0 10 10 re f";
static const unsigned char fakeJPEG[] = { 0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10, 'J', 'F', 'I', 'F', 0xFF, 0xD9 };
static const unsigned char fakeJPX[] = { 0x00, 0x00, 0x00, 0x0C, 'j', 'P', ' ', ' ', 0x0D, 0x0A, 0x87, 0x0A };

// A zlib stream holding `data` in one stored (uncompressed) block, so the test needs no compressor.
static unsigned char chainStored[64];
static size_t chainLength;
static void makeChain(const unsigned char *data, size_t length) {
    unsigned a = 1, b = 0;
    for (size_t i = 0; i < length; i++) { a = (a + data[i]) % 65521; b = (b + a) % 65521; }
    size_t n = 0;
    chainStored[n++] = 0x78; chainStored[n++] = 0x01;
    chainStored[n++] = 0x01;
    chainStored[n++] = length & 0xFF; chainStored[n++] = (length >> 8) & 0xFF;
    chainStored[n++] = ~length & 0xFF; chainStored[n++] = (~length >> 8) & 0xFF;
    memcpy(chainStored + n, data, length); n += length;
    chainStored[n++] = (b >> 8) & 0xFF; chainStored[n++] = b & 0xFF; chainStored[n++] = (a >> 8) & 0xFF; chainStored[n++] = a & 0xFF;
    chainLength = n;
}

static NSData *fixture(void) {
    NSMutableData *data = [NSMutableData dataWithData:[@"%PDF-1.4\n" dataUsingEncoding:NSASCIIStringEncoding]];
    struct { const char *dict; const void *bytes; size_t length; } objects[] = {
        { "<< /Type /Catalog /Pages 2 0 R >>", NULL, 0 },
        { "<< /Type /Pages /Kids [3 0 R] /Count 1 >>", NULL, 0 },
        { "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 100 100] /Contents 4 0 R /Resources << /ProcSet [/PDF] >> "
          "/Rotate 90 /Weight 3.5 /Dct 5 0 R /Jpx 6 0 R /Chain 7 0 R >>", NULL, 0 },
        { "<< /Length %zu >>", contents, sizeof contents - 1 },
        { "<< /Length %zu /Filter /DCTDecode >>", fakeJPEG, sizeof fakeJPEG },
        { "<< /Length %zu /Filter /JPXDecode >>", fakeJPX, sizeof fakeJPX },
        { "<< /Length %zu /Filter [/FlateDecode /DCTDecode] >>", chainStored, chainLength },
    };
    enum { N = 7 };
    NSUInteger offsets[N];
    for (int i = 0; i < N; i++) {
        offsets[i] = [data length];
        NSString *head = [NSString stringWithFormat:@"%d 0 obj\n", i + 1];
        [data appendData:[head dataUsingEncoding:NSASCIIStringEncoding]];
        NSString *dict = objects[i].bytes ? [NSString stringWithFormat:[NSString stringWithUTF8String:objects[i].dict], objects[i].length]
                                          : [NSString stringWithUTF8String:objects[i].dict];
        [data appendData:[dict dataUsingEncoding:NSASCIIStringEncoding]];
        if (objects[i].bytes) {
            [data appendData:[@"\nstream\n" dataUsingEncoding:NSASCIIStringEncoding]];
            [data appendBytes:objects[i].bytes length:objects[i].length];
            [data appendData:[@"\nendstream" dataUsingEncoding:NSASCIIStringEncoding]];
        }
        [data appendData:[@"\nendobj\n" dataUsingEncoding:NSASCIIStringEncoding]];
    }
    NSUInteger xref = [data length];
    [data appendData:[[NSString stringWithFormat:@"xref\n0 %d\n0000000000 65535 f \n", N + 1] dataUsingEncoding:NSASCIIStringEncoding]];
    for (int i = 0; i < N; i++)
        [data appendData:[[NSString stringWithFormat:@"%010lu 00000 n \n", (unsigned long) offsets[i]] dataUsingEncoding:NSASCIIStringEncoding]];
    [data appendData:[[NSString stringWithFormat:@"trailer\n<< /Size %d /Root 1 0 R >>\nstartxref\n%lu\n%%%%EOF\n", N + 1, (unsigned long) xref] dataUsingEncoding:NSASCIIStringEncoding]];
    return data;
}

static int childCopy(CopyDataFn copyData, CGPDFStreamRef stream, const unsigned char *expected, size_t length, int expectedFormat) {
    fflush(stdout);
    pid_t child = fork();
    if (child == 0) {
        setrlimit(RLIMIT_CORE, &(struct rlimit){ 0, 0 });
        int format = -1;
        CFDataRef data = copyData(stream, &format);
        if (data == NULL) _exit(1);
        if ((size_t) CFDataGetLength(data) != length || memcmp(CFDataGetBytePtr(data), expected, length) != 0) _exit(2);
        _exit(format == expectedFormat ? 0 : 3);
    }
    int status = 0;
    waitpid(child, &status, 0);
    return WIFEXITED(status) ? WEXITSTATUS(status) : 100 + (WIFSIGNALED(status) ? WTERMSIG(status) : 0);
}

int main(void) {
    setvbuf(stdout, NULL, _IONBF, 0);
    GetDictFn getDict = (GetDictFn) dlsym(RTLD_DEFAULT, "CGPDFDictionaryGetDictionary");
    GetNumberFn getNumber = (GetNumberFn) dlsym(RTLD_DEFAULT, "CGPDFDictionaryGetNumber");
    GetStreamFn getStream = (GetStreamFn) dlsym(RTLD_DEFAULT, "CGPDFDictionaryGetStream");
    CopyDataFn copyData = (CopyDataFn) dlsym(RTLD_DEFAULT, "CGPDFStreamCopyData");
    PageDictFn pageDict = (PageDictFn) dlsym(RTLD_DEFAULT, "CGPDFPageGetDictionary");
    if (!getDict || !getNumber || !getStream || !copyData || !pageDict) { printf("FAIL: the five PDF accessors are exported\n"); return 1; }
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];

    makeChain(fakeJPEG, sizeof fakeJPEG);
    CGDataProviderRef provider = CGDataProviderCreateWithCFData((CFDataRef) fixture());
    CGPDFDocumentRef document = CGPDFDocumentCreateWithProvider(provider);
    CGDataProviderRelease(provider);
    CGPDFPageRef page = document ? CGPDFDocumentGetPage(document, 1) : NULL;
    if (!page) { printf("FAIL: setup (fixture parses)\n"); return 1; }

    CGPDFDictionaryRef dict = pageDict(page);
    EXPECT_DOC(dict != NULL, "the page has a dictionary");
    EXPECT_DOC(pageDict(NULL) == NULL, "(guard) the dictionary of a NULL page is NULL");
    if (!dict) return 1;

    // GetDictionary
    CGPDFDictionaryRef sentinelDict = (CGPDFDictionaryRef) 0x1234, found = sentinelDict;
    EXPECT_DOC(getDict(dict, "Resources", &found) && found != NULL && found != sentinelDict, "a dictionary-valued key is returned");
    CGPDFDictionaryRef value = sentinelDict;
    EXPECT_DOC(!getDict(dict, "Missing", &value) && value == sentinelDict, "a missing key gives false and leaves the value alone");
    EXPECT_DOC(!getDict(dict, "Rotate", &value) && value == sentinelDict, "an integer under the key gives false and leaves the value alone");
    EXPECT_GUESS(!getDict(dict, "Contents", &value) && value == sentinelDict, "a stream is not a plain dictionary for GetDictionary");
    EXPECT_GUESS(getDict(dict, "Resources", NULL) && !getDict(dict, "Rotate", NULL), "a NULL out-parameter still reports whether the key matched");
    EXPECT_GUESS(!getDict(NULL, "Resources", &value), "a NULL dictionary gives false");
    CGPDFDictionaryRef resources = found;
    EXPECT_GUESS(getDict(dict, "Resources", &value) && value == resources, "the same dictionary object comes back each time (borrowed, not copied)");

    // GetNumber
    CGFloat number = -1;
    EXPECT_DOC(getNumber(dict, "Rotate", &number) && number == 90.0, "an integer entry is read as a number");
    number = -1;
    EXPECT_DOC(getNumber(dict, "Weight", &number) && number == 3.5, "a real entry is read as a number");
    number = -7;
    EXPECT_DOC(!getNumber(dict, "Missing", &number) && number == -7, "a missing key leaves the number alone");
    EXPECT_DOC(!getNumber(dict, "Resources", &number) && number == -7, "a dictionary under the key gives false and leaves the number alone");
    EXPECT_GUESS(getNumber(dict, "Rotate", NULL) && !getNumber(dict, "Resources", NULL), "a NULL number out-parameter still reports whether the key matched");
    EXPECT_GUESS(!getNumber(NULL, "Rotate", &number), "a NULL dictionary gives false for numbers");

    // GetStream and CopyData
    CGPDFStreamRef sentinelStream = (CGPDFStreamRef) 0x4321, stream = sentinelStream;
    EXPECT_DOC(getStream(dict, "Contents", &stream) && stream != sentinelStream && stream != NULL, "a stream-valued key is returned");
    CGPDFStreamRef untouched = sentinelStream;
    EXPECT_DOC(!getStream(dict, "Resources", &untouched) && untouched == sentinelStream, "a dictionary under the key is not a stream");
    EXPECT_DOC(!getStream(dict, "Missing", &untouched) && untouched == sentinelStream, "a missing key gives false and leaves the stream alone");
    EXPECT_GUESS(getStream(dict, "Contents", NULL) && !getStream(dict, "Resources", NULL), "a NULL stream out-parameter still reports whether the key matched");
    EXPECT_GUESS(!getStream(NULL, "Contents", &untouched), "a NULL dictionary gives false for streams");

    int format = -1;
    CFDataRef data = copyData(stream, &format);
    EXPECT_DOC(data != NULL && CFDataGetLength(data) == (CFIndex) (sizeof contents - 1) && memcmp(CFDataGetBytePtr(data), contents, sizeof contents - 1) == 0, "an unfiltered stream gives its bytes");
    EXPECT_DOC(format == 0, "the format of an unfiltered stream is raw (0)");
    if (data) CFRelease(data);
    EXPECT_GUESS(copyData(stream, NULL) != NULL, "a NULL format out-parameter is accepted");
    EXPECT_GUESS(copyData(NULL, &format) == NULL, "a NULL stream gives NULL");

    CGPDFStreamRef dct = NULL, jpx = NULL, chain = NULL;
    if (!getStream(dict, "Dct", &dct) || !getStream(dict, "Jpx", &jpx) || !getStream(dict, "Chain", &chain)) { printf("FAIL: setup (image streams)\n"); return 1; }
    // The image streams are read in a child: a copy that decodes the image instead of returning it encoded can crash,
    // and a crash must read as a failed expectation. Exit codes: 0 right, 1 no data, 2 wrong bytes, 3 wrong format.
    EXPECT_GUESS(childCopy(copyData, dct, fakeJPEG, sizeof fakeJPEG, 1) == 0, "a DCT stream is returned still encoded (the same bytes) with the JPEG encoded format (1)");
    EXPECT_GUESS(childCopy(copyData, jpx, fakeJPX, sizeof fakeJPX, 2) == 0, "a JPX stream is returned still encoded (the same bytes) with the JPEG 2000 format (2)");
    EXPECT_GUESS(childCopy(copyData, chain, fakeJPEG, sizeof fakeJPEG, 1) == 0, "a [FlateDecode DCTDecode] chain returns the JPEG bytes (the Flate filter applied, the DCT one left undone) with the JPEG encoded format (1)");

    CGPDFDocumentRelease(document);
    [pool release];
    if (failures) { printf("%d failure(s)\n", failures); return 1; }
    printf("PASS\n");
    return 0;
}
