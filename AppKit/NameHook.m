// DIAGNOSIS ONLY (scratch, never for merge): image base names of the throw stack of every NSException (first 80 distinct
// reasons) with the exception name and reason text, of SIGABRT and of exit(); names only, no addresses.
#import <Foundation/Foundation.h>
#import <objc/objc-exception.h>
#import <dlfcn.h>
#import <string.h>
#import <pthread.h>
#import <signal.h>
#import <time.h>
#import <unistd.h>
#import <sys/ioctl.h>
#import <objc/runtime.h>
#import <stdio.h>

static FILE *NHOut;   // the real stderr, unbuffered: our own lines must never sit behind the tee
static int NHTeeRead = -1;
static NSUncaughtExceptionHandler *NHPrevUncaught;
static objc_exception_preprocessor NHPrevPre;

static BOOL NHMatches(id exc) {
    if (![exc isKindOfClass:[NSException class]]) return NO;
    static NSMutableSet *seen; static int count;
    @synchronized([NSException class]) {
        if (seen == nil) seen = [[NSMutableSet alloc] init];
        NSString *key = [NSString stringWithFormat:@"%@|%@", [exc name], [exc reason]];
        if ([seen containsObject:key] || count >= 80) return NO;
        [seen addObject:key]; count++;
    }
    NSString *reason = [exc reason];
    fprintf(NHOut, "EXCTEXT(%s) name=%s reason=%.400s\n", pthread_main_np() ? "main" : "other", [[exc name] UTF8String], reason ? [reason UTF8String] : "(nil)");
    return YES;
}

static void NHPrintNames(const char *tag, NSArray *addrs) {
    struct timespec ts; clock_gettime(CLOCK_MONOTONIC, &ts);
    fprintf(NHOut, "FRAMENAMES %s(%s) t=%ld.%03ld:", tag, pthread_main_np() ? "main" : "other", (long)ts.tv_sec % 1000, ts.tv_nsec / 1000000);
    for (NSNumber *a in addrs) {
        uintptr_t p = (uintptr_t)([a unsignedLongLongValue] & 0x0000ffffffffffffULL);
        const char *nm = "?";
        Dl_info info;
        if (p > 1 && dladdr((void *)(p - 1), &info) != 0 && info.dli_fname != NULL) {
            const char *s = strrchr(info.dli_fname, '/');
            nm = s != NULL ? s + 1 : info.dli_fname;
        }
        fprintf(NHOut, " %s", nm);
    }
    fprintf(NHOut, "\n");
    fflush(NHOut);
}

static id NHPreprocess(id exc) {
    if (NHMatches(exc)) {
        NHPrintNames("THREAD", [NSThread callStackReturnAddresses]);
        NHPrintNames("EXC", [(NSException *)exc callStackReturnAddresses]);
    }
    return NHPrevPre != NULL ? NHPrevPre(exc) : exc;
}

static void NHUncaught(NSException *exc) {
    if (NHMatches(exc)) NHPrintNames("UNCAUGHT", [exc callStackReturnAddresses]);
    if (NHPrevUncaught != NULL) NHPrevUncaught(exc);
}

// stderr tee: the app's own stderr is forwarded unchanged; the pointer the objc runtime prints in "no class for metaclass <ptr>" is kept so the SIGABRT
// handler can ask the public runtime API for that class's NAME (never the pointer, never any other metadata).
static volatile uintptr_t NHMeta;
static int NHRealErr = -1;
static void *NHTee(void *arg) {
    int rfd = (int)(intptr_t)arg;
    char buf[4096]; char tail[256]; size_t tl = 0;
    ssize_t n;
    while ((n = read(rfd, buf, sizeof buf - 1)) > 0) {
        for (ssize_t off = 0; off < n;) { ssize_t w = write(NHRealErr, buf + off, n - off); if (w <= 0) break; off += w; }
        buf[n] = 0;
        char scan[sizeof tail + sizeof buf];
        memcpy(scan, tail, tl); memcpy(scan + tl, buf, n + 1);
        const char *m = strstr(scan, "no class for metaclass 0x");
        if (m != NULL) { uintptr_t v = (uintptr_t)strtoull(m + strlen("no class for metaclass "), NULL, 16); if (v) NHMeta = v; }
        tl = (size_t)n < sizeof tail ? (size_t)n : sizeof tail; memcpy(tail, buf + n - tl, tl);
    }
    return NULL;
}
static void NHStartTee(void) {
    int fds[2];
    if (pipe(fds) != 0) return;
    NHRealErr = dup(2);
    if (NHRealErr < 0) return;
    NHOut = fdopen(NHRealErr, "w"); if (NHOut != NULL) setvbuf(NHOut, NULL, _IONBF, 0);
    NHTeeRead = fds[0];
    dup2(fds[1], 2);
    pthread_t t; pthread_create(&t, NULL, NHTee, (void *)(intptr_t)fds[0]);
}
static const char *NHImg(const void *p, char *out, size_t cap) {
    Dl_info info; const char *nm = "?";
    if (p != NULL && dladdr(p, &info) != 0 && info.dli_fname != NULL) { const char *sl = strrchr(info.dli_fname, '/'); nm = sl != NULL ? sl + 1 : info.dli_fname; }
    snprintf(out, cap, "%s", nm); return out;
}
static void NHMetaReport(void) {
    for (int i = 0; i < 100 && NHMeta == 0; i++) usleep(1000);
    if (NHMeta == 0) return;
    alarm(3);
    Class meta = (Class)NHMeta;
    const char *name = class_getName(meta);
    char a[128];
    fprintf(NHOut, "METACLASS name=%s image=%s\n", name != NULL ? name : "?", NHImg((const void *)meta, a, sizeof a));
    fflush(NHOut);
    alarm(0);
}

// SIGABRT diagnostics: plain C frame-pointer walk (the abort may hold the objc runtime lock, so no messaging); image base names only.
static struct sigaction NHPrevAbrt;
static void NHAbrt(int sig, siginfo_t *si, void *uc) {
    void **fp = (void **)__builtin_frame_address(0);
    NHMetaReport();
    struct timespec ts; clock_gettime(CLOCK_MONOTONIC, &ts);
    fprintf(NHOut, "FRAMENAMES SIGABRT(%s) t=%ld.%03ld:", pthread_main_np() ? "main" : "other", (long)ts.tv_sec % 1000, ts.tv_nsec / 1000000);
    for (int i = 0; i < 48 && fp != NULL && ((uintptr_t)fp & 7) == 0; i++) {
        uintptr_t p = (uintptr_t)fp[1] & 0x0000ffffffffffffULL;
        if (p < 0x10000) break;
        Dl_info info; const char *nm = "?";
        if (dladdr((void *)(p - 1), &info) != 0 && info.dli_fname != NULL) { const char *sl = strrchr(info.dli_fname, '/'); nm = sl != NULL ? sl + 1 : info.dli_fname; }
        fprintf(NHOut, " %s", nm);
        void **nx = (void **)((uintptr_t)fp[0] & 0x0000ffffffffffffULL);
        if (nx <= fp) break;
        fp = nx;
    }
    fprintf(NHOut, "\n");
    fflush(NHOut);
    for (int i = 0; i < 50 && NHTeeRead >= 0; i++) { int avail = 0; if (ioctl(NHTeeRead, FIONREAD, &avail) != 0 || avail == 0) break; usleep(1000); }
    usleep(2000);
    if (NHPrevAbrt.sa_flags & SA_SIGINFO) { if (NHPrevAbrt.sa_sigaction != NULL) NHPrevAbrt.sa_sigaction(sig, si, uc); }
    else if (NHPrevAbrt.sa_handler != SIG_DFL && NHPrevAbrt.sa_handler != SIG_IGN && NHPrevAbrt.sa_handler != NULL) NHPrevAbrt.sa_handler(sig);
    signal(SIGABRT, SIG_DFL);
    raise(SIGABRT);
}

static void NHProbeAll(int round);
static void NHAtExit(void) {
    if (getenv("NAMEHOOK_PROBE") != NULL) NHProbeAll(9999);
    void **fp = (void **)__builtin_frame_address(0);
    struct timespec ts; clock_gettime(CLOCK_MONOTONIC, &ts);
    fprintf(NHOut, "FRAMENAMES EXIT(%s) t=%ld.%03ld:", pthread_main_np() ? "main" : "other", (long)ts.tv_sec % 1000, ts.tv_nsec / 1000000);
    for (int i = 0; i < 48 && fp != NULL && ((uintptr_t)fp & 7) == 0; i++) {
        uintptr_t p = (uintptr_t)fp[1] & 0x0000ffffffffffffULL;
        if (p < 0x10000) break;
        Dl_info info; const char *nm = "?";
        if (dladdr((void *)(p - 1), &info) != 0 && info.dli_fname != NULL) { const char *sl = strrchr(info.dli_fname, '/'); nm = sl != NULL ? sl + 1 : info.dli_fname; }
        fprintf(NHOut, " %s", nm);
        void **nx = (void **)((uintptr_t)fp[0] & 0x0000ffffffffffffULL);
        if (nx <= fp) break;
        fp = nx;
    }
    fprintf(NHOut, "\n");
    fflush(NHOut);
}


// DIAGNOSIS ONLY: which loaded images add methods to a class (image base name and count; the two probe selectors by name),
// via the public runtime API and dladdr on the method implementations. NAMEHOOK_PROBE=1.
static const char *NHBase(const void *p, char *out, size_t cap, int *fromSystem) {
    Dl_info info; const char *nm = "?"; *fromSystem = 0;
    p = (const void *)((uintptr_t)p & 0x0000ffffffffffffULL);   // arm64e method pointers carry a signature in the high bits
    if (p != NULL && dladdr(p, &info) != 0 && info.dli_fname != NULL) {
        const char *sl = strrchr(info.dli_fname, '/'); nm = sl != NULL ? sl + 1 : info.dli_fname;
        *fromSystem = strncmp(info.dli_fname, "/System/", 8) == 0 || strncmp(info.dli_fname, "/usr/", 5) == 0;
    }
    snprintf(out, cap, "%s", nm); return out;
}

static void NHProbeClass(const char *cname, int round) {
    Class k = objc_lookUpClass(cname);
    if (k == Nil) { fprintf(NHOut, "PROBE r%d %s: class not loaded\n", round, cname); return; }
    char a[160]; int sys = 0;
    NHBase((const void *)k, a, sizeof a, &sys);
    fprintf(NHOut, "PROBE r%d %s: class lives in %s(%s)\n", round, cname, a, sys ? "system-path" : "disk-path");
    for (int meta = 0; meta < 2; meta++) {
        Class c = meta ? object_getClass((id)k) : k;
        unsigned n = 0; Method *ms = class_copyMethodList(c, &n);
        char names[40][160]; int fs[40]; unsigned cnt[40]; int nn = 0;
        for (unsigned i = 0; i < n; i++) {
            char b[160]; int f = 0;
            NHBase((const void *)method_getImplementation(ms[i]), b, sizeof b, &f);
            int j = 0; for (; j < nn; j++) if (strcmp(names[j], b) == 0 && fs[j] == f) break;
            if (j == nn && nn < 40) { snprintf(names[nn], 160, "%s", b); fs[nn] = f; cnt[nn] = 0; nn++; }
            if (j < nn) cnt[j]++;
        }
        free(ms);
        fprintf(NHOut, "PROBE r%d %s %s methods %u by image:", round, cname, meta ? "class" : "instance", n);
        for (int j = 0; j < nn; j++) fprintf(NHOut, " %s(%s)=%u", names[j], fs[j] ? "system-path" : "disk-path", cnt[j]);
        fprintf(NHOut, "\n");
    }
    const char *sels[2] = { "isRunningTest", "isLaunchedForTesting" };
    for (Class c = k; c != Nil; c = class_getSuperclass(c)) {
        for (int i = 0; i < 2; i++) {
            Method m = class_getInstanceMethod(c, sel_registerName(sels[i]));
            char b[160]; int f = 0;
            fprintf(NHOut, "PROBE r%d %s: %s on %s %s%s\n", round, cname, sels[i], class_getName(c), m ? "defined in " : "not defined",
                    m ? NHBase((const void *)method_getImplementation(m), b, sizeof b, &f) : "");
        }
        break;   // the lookup already walks the superclasses
    }
}

static void NHProbeAll(int round) {
    fprintf(NHOut, "PROBE r%d begin\n", round);
    const char *classes[] = { "NSApplication", "ICMApplication", "NSResponder", "NSView", "NSWindow", "NSObject" };
    for (unsigned i = 0; i < sizeof classes / sizeof *classes; i++) NHProbeClass(classes[i], round);
    void *sym = dlsym(RTLD_DEFAULT, "OBJC_CLASS_$_NSApplication");
    char a[160]; int sys = 0;
    fprintf(NHOut, "PROBE r%d dlsym OBJC_CLASS_$_NSApplication: %s, same class as objc_lookUpClass: %s, lives in %s(%s)\n", round, sym ? "found" : "not found",
            sym == (void *)objc_lookUpClass("NSApplication") ? "yes" : "no", NHBase(sym, a, sizeof a, &sys), sys ? "system-path" : "disk-path");
    fflush(NHOut);
}

// Foundation may install its own preprocessor or Notes its own uncaught handler after ours; re-claim both every 5 ms and chain what we find.
static void NHClaim(void) {
    struct sigaction cur;
    if (sigaction(SIGABRT, NULL, &cur) == 0 && !((cur.sa_flags & SA_SIGINFO) && cur.sa_sigaction == &NHAbrt)) {
        NHPrevAbrt = cur;
        struct sigaction mine; memset(&mine, 0, sizeof mine);
        mine.sa_sigaction = &NHAbrt; mine.sa_flags = SA_SIGINFO | SA_NODEFER; sigemptyset(&mine.sa_mask);
        sigaction(SIGABRT, &mine, NULL);
    }
    if (getenv("NAMEHOOK_ABRT_ONLY") != NULL) return;
    objc_exception_preprocessor pre = objc_setExceptionPreprocessor(&NHPreprocess);
    if (pre != &NHPreprocess) {
        NHPrevPre = pre;
        if (getenv("NAMEHOOK_SELFTEST") != NULL) fprintf(NHOut, "NAMEHOOK claim: preprocessor was %s\n", pre == NULL ? "unset" : "replaced");
    }
    NSUncaughtExceptionHandler *h = NSGetUncaughtExceptionHandler();
    if (h != &NHUncaught) {
        NHPrevUncaught = h;
        NSSetUncaughtExceptionHandler(&NHUncaught);
    }
}

static void NHPoll(void) {
    NHClaim();
    const char *want = getenv("NAMEHOOK_CLASS");
    static BOOL done[16];
    if (want != NULL) {
        // NAMEHOOK_CLASS="A,B,...": public class names; once each resolves, prints which loaded image the class and its metaclass lie in (names only)
        char list[256]; snprintf(list, sizeof list, "%s", want);
        char *save = NULL; int i = 0;
        for (char *nm = strtok_r(list, ",", &save); nm != NULL && i < 16; nm = strtok_r(NULL, ",", &save), i++) {
            if (done[i]) continue;
            Class k = objc_lookUpClass(nm);
            if (k == Nil) continue;
            done[i] = YES; char a[128], b[128];
            fprintf(NHOut, "BYNAME %s class_image=%s meta_image=%s\n", nm, NHImg((const void *)k, a, sizeof a), NHImg((const void *)object_getClass((id)k), b, sizeof b));
            fprintf(NHOut, "BYNAME %s chain:", nm);
            for (Class c = k; c != Nil; c = class_getSuperclass(c)) fprintf(NHOut, " %s(%s)", class_getName(c), NHImg((const void *)c, a, sizeof a));
            fprintf(NHOut, "\n");
        }
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_MSEC), dispatch_get_global_queue(0, 0), ^{ NHPoll(); });
}

__attribute__((constructor)) static void NHInstall(void) {
    NHOut = stderr;
    if (getenv("NAMEHOOK_ABRT_ONLY") == NULL) { NHStartTee(); atexit(NHAtExit); }
    if (getenv("NAMEHOOK_PROBE") != NULL) {
        static const int delays_ms[3] = { 200, 600, 1000 };
        for (int i = 0; i < 3; i++) { int d = delays_ms[i]; dispatch_after(dispatch_time(DISPATCH_TIME_NOW, d * NSEC_PER_MSEC), dispatch_get_global_queue(0, 0), ^{ NHProbeAll(d); }); }
    }
    NHClaim();
    dispatch_async(dispatch_get_global_queue(0, 0), ^{ NHPoll(); });
    if (getenv("NAMEHOOK_SELFTEST") != NULL) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 3 * NSEC_PER_SEC), dispatch_get_global_queue(0, 0), ^{ abort(); });
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC), dispatch_get_global_queue(0, 0), ^{
            NSString *nilFormat = nil;
            @try {
                (void)[[NSString alloc] initWithFormat:nilFormat];
            } @catch (NSException *e) {
                fprintf(NHOut, "NAMEHOOK selftest: caught %s\n", [[e reason] UTF8String]);
            }
            NSArray *paths = @[@"/System/Library/PrivateFrameworks/NotesUI.framework", @"/System/Library/PrivateFrameworks/CoreEmoji.framework",
                               @"/System/Library/Frameworks/Foundation.framework", @"/System/Library/Frameworks/AppKit.framework"];
            for (NSString *path in paths) {
                NSBundle *b = [NSBundle bundleWithPath:path];
                NSString *loc = [b localizedStringForKey:@"probe" value:nil table:nil];
                fprintf(NHOut, "NAMEHOOK probe: bundleWithPath %s -> %s, localizedStringForKey -> %s\n", [path UTF8String], b ? "object" : "nil", loc ? "non-nil" : "nil");
            }
            NSArray *ids = @[@"com.apple.NotesUI", @"com.apple.CoreEmoji", @"com.apple.Foundation", @"com.apple.AppKit"];
            for (NSString *ident in ids) {
                fprintf(NHOut, "NAMEHOOK probe: bundleWithIdentifier %s -> %s\n", [ident UTF8String], [NSBundle bundleWithIdentifier:ident] ? "object" : "nil");
            }
            NSBundle *mb = [NSBundle bundleForClass:[NSObject class]];
            fprintf(NHOut, "NAMEHOOK probe: bundleForClass NSObject -> %s; allFrameworks %lu\n", mb ? [[mb bundlePath] UTF8String] : "nil", (unsigned long)[[NSBundle allFrameworks] count]);
        });
    }
}
