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

static void NHAtExit(void) {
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


// DIAGNOSIS ONLY: names-only probe of the PUBLIC app group API. NAMEHOOK_GROUP="id1,id2": for each id prints nil or the URL's last path
// component, whether that directory exists, and the image base name that dlsym finds the C lookup function in (or "unresolved").
static void NHGroupProbe(void) {
    const char *want = getenv("NAMEHOOK_GROUP");
    if (want == NULL) return;
    char a[128];
    void *sym = dlsym(RTLD_DEFAULT, "container_create_or_lookup_app_group_path_by_app_group_identifier");
    fprintf(NHOut, "GROUPPROBE c-function image=%s\n", sym != NULL ? NHImg(sym, a, sizeof a) : "unresolved");
    char list[256]; snprintf(list, sizeof list, "%s", want);
    char *save = NULL;
    for (char *id = strtok_r(list, ",", &save); id != NULL; id = strtok_r(NULL, ",", &save)) {
        @autoreleasepool {
            NSURL *u = [[NSFileManager defaultManager] containerURLForSecurityApplicationGroupIdentifier:[NSString stringWithUTF8String:id]];
            BOOL isDir = NO;
            BOOL exists = u != nil && [[NSFileManager defaultManager] fileExistsAtPath:[u path] isDirectory:&isDir];
            fprintf(NHOut, "GROUPPROBE %s -> %s last=%s exists=%d isdir=%d\n", id, u != nil ? object_getClassName(u) : "nil",
                    u != nil ? [[u lastPathComponent] UTF8String] : "-", (int)exists, (int)isDir);
        }
    }
    fflush(NHOut);
}

// EXPERIMENT (scratch): replace the app group lookup with the documented macOS behaviour, ~/Library/Group Containers/<id>, created 0700.
static void NHGroupFix(void) {
    if (getenv("NAMEHOOK_GROUPFIX") == NULL) return;
    Method m = class_getInstanceMethod([NSFileManager class], @selector(containerURLForSecurityApplicationGroupIdentifier:));
    if (m == NULL) { fprintf(NHOut, "GROUPFIX method missing\n"); return; }
    IMP imp = imp_implementationWithBlock(^NSURL *(id self, NSString *gid) {
        if ([gid length] == 0) return nil;
        NSString *dir = [[NSHomeDirectoryForUser(NSUserName()) stringByAppendingPathComponent:@"Library/Group Containers"] stringByAppendingPathComponent:gid];
        NSError *err = nil;
        if (![[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:@{NSFilePosixPermissions: @0700} error:&err]) {
            fprintf(NHOut, "GROUPFIX create failed for %s: %s\n", [gid UTF8String], [[err localizedDescription] UTF8String]);
            return nil;
        }
        fprintf(NHOut, "GROUPFIX lookup %s -> last=%s\n", [gid UTF8String], [[dir lastPathComponent] UTF8String]);
        return [NSURL fileURLWithPath:dir isDirectory:YES];
    });
    method_setImplementation(m, imp);
    fprintf(NHOut, "GROUPFIX installed\n");
}

__attribute__((constructor)) static void NHInstall(void) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 4 * NSEC_PER_SEC), dispatch_get_global_queue(0, 0), ^{ NHGroupProbe(); });
    NHOut = stderr;
    if (getenv("NAMEHOOK_ABRT_ONLY") == NULL) { NHStartTee(); atexit(NHAtExit); }
    NHGroupFix();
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
