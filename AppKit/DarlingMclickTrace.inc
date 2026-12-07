// STAGE-ONLY TRACE (never upstream). With DARLING_MCLICK_TRACE=1 every NSRangeException and NSInvalidArgumentException that is thrown logs one
// "MCLICKTRACE" block to stderr at the throw site: the exception name and reason, the type of the event being
// dispatched, the number of windows the application knows, and the return addresses of the throwing thread as
// image basename + exported symbol name the dynamic linker reports (when it has one); the offset is logged only for
// the images of the Darling runtime, never for an application's own binaries.
// It hooks the Objective-C runtime's public exception preprocessor (as CoreFoundation does for its own stack trace key)
// and chains to the one installed before it. It reads only what the running process tells about itself.
#import <objc/runtime.h>
#include <dlfcn.h>
#include <execinfo.h>
#include <pthread.h>

typedef id (*DarlingMclickPreprocessor)(id);
extern DarlingMclickPreprocessor objc_setExceptionPreprocessor(DarlingMclickPreprocessor fn);

static DarlingMclickPreprocessor mclickPrevious;
static int mclickLogged;
static BOOL mclickBusy;

static id mclickPreprocess(id exception) {
    id result = mclickPrevious != NULL ? mclickPrevious(exception) : exception;

    if (mclickBusy || mclickLogged >= 60 || exception == nil ||
        !class_respondsToSelector(object_getClass(exception), @selector(isKindOfClass:)) ||
        ![exception isKindOfClass: [NSException class]] ||
        !([[(NSException *) exception name] isEqualToString: NSRangeException] ||
          [[(NSException *) exception name] isEqualToString: NSInvalidArgumentException]))
        return result;

    // DARLING_MCLICK_REASON: only exceptions whose reason contains this text are logged.
    const char *wanted = getenv("DARLING_MCLICK_REASON");
    if (wanted != NULL && strstr([[(NSException *) exception reason] UTF8String] ?: "", wanted) == NULL)
        return result;

    mclickBusy = YES;
    mclickLogged++;
    fprintf(stderr, "MCLICKTRACE begin #%d %s: %s\n", mclickLogged, [[(NSException *) exception name] UTF8String],
            [[(NSException *) exception reason] UTF8String] ?: "(no reason)");
    if (pthread_main_np())
    @try {
        fprintf(stderr, "MCLICKTRACE event type=%ld windows=%lu\n", (long) [[NSApp currentEvent] type],
                (unsigned long) [[NSApp windows] count]);
    } @catch (id ignored) {
    }

    // backtrace() is empty on the main thread here (its stack bounds look wrong), so walk the frame pointer chain
    // by hand: each frame is {previous frame pointer, return address}, the chain grows upwards and ends at 0.
    void *frames[48];
    int count = 0;
#if defined(__aarch64__)
    void **fp = (void **) __builtin_frame_address(0);

    while (fp != NULL && count < 48 && ((uintptr_t) fp & 15) == 0) {
        void **next = (void **) fp[0];

        frames[count++] = fp[1];
        if (next <= fp || (uintptr_t) next - (uintptr_t) fp > (16u << 20))
            break;
        fp = next;
    }
#else
    count = backtrace(frames, 48);
#endif

    for (int i = 0; i < count; i++) {
        Dl_info info;
        const char *image = "?", *symbol = "";
        unsigned long offset = 0;
        BOOL ours = NO;

        if (dladdr(frames[i], &info) && info.dli_fname != NULL) {
            const char *base = strrchr(info.dli_fname, '/');
            image = base != NULL ? base + 1 : info.dli_fname;
            ours = strstr(info.dli_fname, "/libexec/darling/") != NULL;
            offset = ours ? (unsigned long) ((char *) frames[i] - (char *) info.dli_fbase) : 0;
            if (info.dli_sname != NULL)
                symbol = info.dli_sname;
        }
        if (ours)
            fprintf(stderr, "MCLICKTRACE frame %d %s+0x%lx %s\n", i, image, offset, symbol);
        else
            fprintf(stderr, "MCLICKTRACE frame %d %s %s\n", i, image, symbol);
    }
    fprintf(stderr, "MCLICKTRACE end #%d\n", mclickLogged);
    fflush(stderr);
    mclickBusy = NO;
    return result;
}

static void mclickTraceInstall(void) __attribute__((constructor));
static void mclickTraceInstall(void) {
    if (getenv("DARLING_MCLICK_TRACE") == NULL || getenv("DARLING_MCLICK_TRACE")[0] != '1')
        return;
    mclickPrevious = objc_setExceptionPreprocessor(&mclickPreprocess);
    fprintf(stderr, "MCLICKTRACE installed\n");
}
