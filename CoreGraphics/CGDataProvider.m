/* Copyright (c) 2007 Christopher J. W. Lloyd

Permission is hereby granted, free of charge, to any person obtaining a copy of
this software and associated documentation files (the "Software"), to deal in
the Software without restriction, including without limitation the rights to
use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of
the Software, and to permit persons to whom the Software is furnished to do so,
subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS
FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR
COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER
IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN
CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import <CoreGraphics/CGDataProvider.h>
#import <Foundation/NSData.h>
#import <Foundation/NSStream.h>
#import <Onyx2D/O2DataProvider.h>
#include <limits.h>
#include <pthread.h>
#include <stdio.h>
#include <sys/stat.h>

// Providers made from callbacks (CGDataProviderCreateDirect, CGDataProviderCreateSequential). The documented
// contracts of the callbacks are public; what is NOT in the public documentation, and therefore a GUESS, is when
// the bytes are fetched: here lazily, all at once into one NSData on the first use of the data (the way every Onyx2D
// decoder reads a provider), under a lock because decoders share providers. A provider whose callbacks return
// fewer bytes than promised (direct) ends the data at that point. releaseInfo runs once when the provider dies,
// even when no byte was ever read (GUESS: not in the public documentation).
#define CALLBACK_CHUNK 65536

@interface CGCallbackDataProvider : O2DataProvider {
  @public
    BOOL _sequential;
    void *_info;
    off_t _size;
    CGDataProviderDirectCallbacks _direct;
    CGDataProviderSequentialCallbacks _seq;
    pthread_mutex_t _lock;
    BOOL _materialized;
    BOOL _materializing;
}
@end

@implementation CGCallbackDataProvider

- (instancetype)initWithInfo:(void *)info {
    _info = info;
    // Recursive, so that a callback that touches the provider it belongs to reaches the check in -materialize and
    // aborts loudly instead of deadlocking on its own lock.
    pthread_mutexattr_t attributes;
    pthread_mutexattr_init(&attributes);
    pthread_mutexattr_settype(&attributes, PTHREAD_MUTEX_RECURSIVE);
    pthread_mutex_init(&_lock, &attributes);
    pthread_mutexattr_destroy(&attributes);
    return self;
}

- (void)materialize {
    pthread_mutex_lock(&_lock);
    if (_materializing) {
        // GUESS (not in the public documentation): a callback may not use its own provider; there is no byte to
        // return yet, so the call aborts naming the problem.
        fprintf(stderr, "CoreGraphics: a CGDataProvider callback used the provider it belongs to while its data was "
                        "being read (GUESS: not in the public documentation)\n");
        abort();
    }
    if (!_materialized) {
        _materializing = YES;
        NSMutableData *all = [[NSMutableData alloc] init];
        uint8_t chunk[CALLBACK_CHUNK];
        if (_sequential) {
            if (_seq.rewind != NULL)
                _seq.rewind(_info);
            size_t got;
            while ((got = _seq.getBytes(_info, chunk, sizeof chunk)) > 0)
                [all appendBytes:chunk length:got];
        } else if (_direct.getBytePointer != NULL) {
            const void *pointer = _direct.getBytePointer(_info);
            if (pointer != NULL) {
                [all appendBytes:pointer length:(size_t)_size];
                if (_direct.releaseBytePointer != NULL)
                    _direct.releaseBytePointer(_info, pointer);
            }
        } else {
            off_t position = 0;
            while (position < _size) {
                size_t want = (size_t)(_size - position < CALLBACK_CHUNK ? _size - position : CALLBACK_CHUNK);
                size_t got = _direct.getBytesAtPosition(_info, chunk, position, want);
                if (got == 0)
                    break;
                if (got > want)
                    got = want;
                [all appendBytes:chunk length:got];
                position += (off_t)got;
            }
        }
        _data = all;
        _bytes = [all bytes];
        _length = [all length];
        _inputStream = [[NSInputStream inputStreamWithData:all] retain];
        [_inputStream open];
        _isDirectAccess = YES;
        _materialized = YES;
        _materializing = NO;
    }
    pthread_mutex_unlock(&_lock);
}

- (NSData *)data { [self materialize]; return [super data]; }
- (const void *)bytes { [self materialize]; return [super bytes]; }
- (size_t)length { [self materialize]; return [super length]; }
- (NSInputStream *)inputStream { [self materialize]; return [super inputStream]; }
- (BOOL)isDirectAccess { return YES; }
- (void)rewind { [self materialize]; [super rewind]; }
- (NSInteger)getBytes:(void *)bytes range:(NSRange)range { [self materialize]; return [super getBytes:bytes range:range]; }

- (void)dealloc {
    void (*releaseInfo)(void *) = _sequential ? _seq.releaseInfo : _direct.releaseInfo;
    if (releaseInfo != NULL)
        releaseInfo(_info);
    pthread_mutex_destroy(&_lock);
    [super dealloc];
}

@end

CGDataProviderRef CGDataProviderCreateDirect(void *info, off_t size, const CGDataProviderDirectCallbacks *callbacks) {
    if (callbacks == NULL || size < 0 || (callbacks->getBytePointer == NULL && callbacks->getBytesAtPosition == NULL))
        return NULL;
    CGCallbackDataProvider *provider = [[CGCallbackDataProvider alloc] initWithInfo:info];
    provider->_size = size;
    provider->_direct = *callbacks;
    return (CGDataProviderRef)provider;
}

CGDataProviderRef CGDataProviderCreateSequential(void *info, const CGDataProviderSequentialCallbacks *callbacks) {
    if (callbacks == NULL || callbacks->getBytes == NULL)
        return NULL;
    CGCallbackDataProvider *provider = [[CGCallbackDataProvider alloc] initWithInfo:info];
    provider->_sequential = YES;
    provider->_seq = *callbacks;
    return (CGDataProviderRef)provider;
}

// GUESS (not in the public documentation): a file URL is read when the provider is created, which also makes the
// documented NULL for an unreadable source immediate; any other URL scheme (the real function may fetch it) gives
// NULL with a note on stderr, never silently.
CGDataProviderRef CGDataProviderCreateWithURL(CFURLRef url) {
    if (url == NULL)
        return NULL;
    CFStringRef scheme = CFURLCopyScheme(url);
    BOOL isFile = scheme != NULL && CFStringCompare(scheme, CFSTR("file"), kCFCompareCaseInsensitive) == kCFCompareEqualTo;
    if (scheme != NULL)
        CFRelease(scheme);
    if (!isFile) {
        fprintf(stderr, "CoreGraphics: CGDataProviderCreateWithURL reads only file URLs (GUESS: not in the public documentation); returning NULL\n");
        return NULL;
    }
    CFStringRef path = CFURLCopyFileSystemPath(url, kCFURLPOSIXPathStyle);
    if (path == NULL)
        return NULL;
    char cpath[PATH_MAX];
    struct stat st;
    BOOL usable = CFStringGetFileSystemRepresentation(path, cpath, sizeof cpath) && stat(cpath, &st) == 0 && S_ISREG(st.st_mode);
    CFRelease(path);
    if (!usable)
        return NULL;
    NSData *data = [NSData dataWithContentsOfFile:[NSString stringWithUTF8String:cpath]];
    return data != nil ? CGDataProviderCreateWithCFData((CFDataRef)data) : NULL;
}

CGDataProviderRef CGDataProviderRetain(CGDataProviderRef provider) {
    return (CGDataProviderRef)O2DataProviderRetain((O2DataProviderRef)provider);
}

void CGDataProviderRelease(CGDataProviderRef provider) {
    O2DataProviderRelease((O2DataProviderRef)provider);
}

CGDataProviderRef CGDataProviderCreateWithCFData(CFDataRef data) {
    return (CGDataProviderRef)O2DataProviderCreateWithCFData(data);
}

COREGRAPHICS_EXPORT CGDataProviderRef
CGDataProviderCreateWithData(void *info, const void *data, size_t size,
                             CGDataProviderReleaseDataCallback releaseCallback)
{
    return (CGDataProviderRef)O2DataProviderCreateWithData(info, data, size, releaseCallback);
}

COREGRAPHICS_EXPORT CFDataRef CGDataProviderCopyData(CGDataProviderRef self) {
    return (CFDataRef) O2DataProviderCopyData((O2DataProviderRef)self);
}
