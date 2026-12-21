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


// ===== DIAG (scratch, never for merge): controlled hook modes for the LaunchServices worker abort. Names/classes only, PUBLIC API only. =====
// DIAG_MODE=noop | sleep (DIAG_SLEEP_MS) | probe (DIAG_API=<name>, DIAG_AT_MS after NSApp exists); DIAG_ABRT=1 installs a names-only SIGABRT frame walk.
#import <CoreFoundation/CoreFoundation.h>
#import <sys/sysctl.h>
extern int proc_listpids(uint32_t type, uint32_t typeinfo, void *buffer, int buffersize);
static double DiagNow(void) { struct timespec ts; clock_gettime(CLOCK_REALTIME, &ts); return (double)ts.tv_sec + ts.tv_nsec / 1e9; }
static void DiagLog(const char *what, const char *detail) {
    uint64_t tid = 0; pthread_threadid_np(NULL, &tid);
    fprintf(stderr, "DIAG t=%.3f tid=%llu %s%s%s\n", DiagNow(), (unsigned long long)tid, what, detail ? " " : "", detail ? detail : ""); fflush(stderr);
}
static const char *DiagCls(const void *o, char *buf, size_t cap) {
    if (o == NULL) { snprintf(buf, cap, "nil"); return buf; }
    snprintf(buf, cap, "%s", object_getClassName((id)o)); return buf;
}
static struct sigaction DiagPrevAbrt;
static void DiagAbrt(int sig, siginfo_t *si, void *ucp) {
    void **fp = (void **)__builtin_frame_address(0);
    uint64_t atid = 0; pthread_threadid_np(NULL, &atid);
    fprintf(stderr, "DIAG t=%.3f SIGABRT(%s) tid=%llu frames:", DiagNow(), pthread_main_np() ? "main" : "other", (unsigned long long)atid);
    for (int i = 0; i < 40 && fp != NULL && ((uintptr_t)fp & 7) == 0; i++) {
        uintptr_t p = (uintptr_t)fp[1] & 0x0000ffffffffffffULL;
        if (p < 0x10000) break;
        Dl_info info; const char *nm = "?";
        if (dladdr((void *)(p - 1), &info) != 0 && info.dli_fname != NULL) { const char *sl = strrchr(info.dli_fname, '/'); nm = sl ? sl + 1 : info.dli_fname; }
        fprintf(stderr, " %s", nm);
        void **nx = (void **)((uintptr_t)fp[0] & 0x0000ffffffffffffULL);
        if (nx <= fp) break;
        fp = nx;
    }
    fprintf(stderr, "\n"); fflush(stderr);
    if (DiagPrevAbrt.sa_flags & SA_SIGINFO) { if (DiagPrevAbrt.sa_sigaction != NULL) DiagPrevAbrt.sa_sigaction(sig, si, ucp); }
    else if (DiagPrevAbrt.sa_handler != SIG_DFL && DiagPrevAbrt.sa_handler != SIG_IGN && DiagPrevAbrt.sa_handler != NULL) DiagPrevAbrt.sa_handler(sig);
    signal(SIGABRT, SIG_DFL);
    raise(SIGABRT);
}
static void DiagInstallAbrt(void) {
    struct sigaction mine; memset(&mine, 0, sizeof mine);
    mine.sa_sigaction = &DiagAbrt; mine.sa_flags = SA_SIGINFO | SA_NODEFER; sigemptyset(&mine.sa_mask);
    sigaction(SIGABRT, &mine, &DiagPrevAbrt);
}
typedef CFArrayRef (*F_AppsForBID)(CFStringRef, CFErrorRef *);
typedef CFURLRef (*F_DefaultAppForURL)(CFURLRef, uint32_t, CFErrorRef *);
typedef CFArrayRef (*F_AppsForURL)(CFURLRef, uint32_t);
typedef int32_t (*F_StrForURL)(CFURLRef, CFStringRef *);
typedef int32_t (*F_Register)(CFURLRef, Boolean);
typedef CFStringRef (*F_UTIForTag)(CFStringRef, CFStringRef, CFStringRef);
typedef CFDictionaryRef (*F_UTIDecl)(CFStringRef);
static void *DiagSym(const char *n) {
    void *s = dlsym(RTLD_DEFAULT, n);
    if (s == NULL) { dlopen("/System/Library/Frameworks/CoreServices.framework/CoreServices", RTLD_LAZY); s = dlsym(RTLD_DEFAULT, n); }
    return s;
}
// returns a result class name ("nil" for NULL), or "unresolved"/"unknown-api"
static void DiagCall(const char *api, char *res, size_t cap) {
    CFURLRef hosts = CFURLCreateWithFileSystemPath(NULL, CFSTR("/etc/hosts"), kCFURLPOSIXPathStyle, false);
    CFErrorRef err = NULL; void *r = NULL; char tmp[96];
    if (!strcmp(api, "LSCopyApplicationURLsForBundleIdentifier")) {
        F_AppsForBID f = DiagSym(api); if (!f) { snprintf(res, cap, "unresolved"); return; }
        r = (void *)f(CFSTR("com.apple.finder"), &err);
    } else if (!strcmp(api, "LSCopyDefaultApplicationURLForURL")) {
        F_DefaultAppForURL f = DiagSym(api); if (!f) { snprintf(res, cap, "unresolved"); return; }
        r = (void *)f(hosts, 0xFFFFFFFFu, &err);
    } else if (!strcmp(api, "LSCopyApplicationURLsForURL")) {
        F_AppsForURL f = DiagSym(api); if (!f) { snprintf(res, cap, "unresolved"); return; }
        r = (void *)f(hosts, 0xFFFFFFFFu);
    } else if (!strcmp(api, "LSCopyKindStringForURL") || !strcmp(api, "LSCopyDisplayNameForURL")) {
        F_StrForURL f = DiagSym(api); if (!f) { snprintf(res, cap, "unresolved"); return; }
        CFStringRef out = NULL; int32_t rc = f(hosts, &out);
        snprintf(res, cap, "status=%d out=%s", (int)rc, DiagCls(out, tmp, sizeof tmp)); return;
    } else if (!strcmp(api, "LSRegisterURL")) {
        F_Register f = DiagSym(api); if (!f) { snprintf(res, cap, "unresolved"); return; }
        CFURLRef app = CFBundleCopyBundleURL(CFBundleGetMainBundle());
        int32_t rc = f(app, false); snprintf(res, cap, "status=%d", (int)rc); return;
    } else if (!strcmp(api, "UTTypeCreatePreferredIdentifierForTag")) {
        F_UTIForTag f = DiagSym(api); if (!f) { snprintf(res, cap, "unresolved"); return; }
        r = (void *)f(CFSTR("public.filename-extension"), CFSTR("txt"), NULL);
    } else if (!strcmp(api, "UTTypeCopyDeclaration")) {
        F_UTIDecl f = DiagSym(api); if (!f) { snprintf(res, cap, "unresolved"); return; }
        r = (void *)f(CFSTR("public.plain-text"));
    } else if (!strcmp(api, "UTType")) {
        dlopen("/System/Library/Frameworks/UniformTypeIdentifiers.framework/UniformTypeIdentifiers", RTLD_LAZY);
        Class c = objc_getClass("UTType"); if (!c) { snprintf(res, cap, "unresolved"); return; }
        r = (void *)[c performSelector:NSSelectorFromString(@"typeWithIdentifier:") withObject:@"public.plain-text"];
    } else if (!strcmp(api, "NSURLTypeIdentifierKey") || !strcmp(api, "NSURLLocalizedTypeDescriptionKey")) {
        NSString *key = !strcmp(api, "NSURLTypeIdentifierKey") ? NSURLTypeIdentifierKey : NSURLLocalizedTypeDescriptionKey;
        NSError *e = nil; id v = nil; [(NSURL *)hosts getResourceValue:&v forKey:key error:&e];
        snprintf(res, cap, "value=%s error=%s", DiagCls((__bridge const void *)v, tmp, sizeof tmp), e ? "yes" : "no"); return;
    } else if (!strcmp(api, "sysctl-procs")) {
        int mib[3] = { CTL_KERN, KERN_PROC, KERN_PROC_ALL }; size_t len = 0;
        int rc = sysctl(mib, 3, NULL, &len, NULL, 0);
        snprintf(res, cap, "rc=%d entries=%zu", rc, len / 648); return;
    } else if (!strcmp(api, "proc_listpids")) {
        int n = proc_listpids(1, 0, NULL, 0);
        snprintf(res, cap, "bytes=%d", n); return;
    } else if (!strcmp(api, "GetCurrentProcess") || !strcmp(api, "GetNextProcess")) {
        typedef int32_t (*F_PSN)(uint32_t *); F_PSN f = DiagSym(api); if (!f) { snprintf(res, cap, "unresolved"); return; }
        uint32_t psn[2] = { 0, 0 }; if (!strcmp(api, "GetNextProcess")) { psn[0] = 0; psn[1] = 0; }
        int32_t rc = f(psn); int cnt = 0;
        if (!strcmp(api, "GetNextProcess")) { while (rc == 0 && cnt < 200) { cnt++; rc = f(psn); } }
        snprintf(res, cap, "status=%d entries=%d", (int)rc, cnt); return;
    } else if (!strncmp(api, "LSApplicationRecord", 19)) {
        // PUBLIC LaunchServices ObjC API (LSApplicationRecord): lookup by bundle identifier, by URL, or enumeration of all records
        Class c = objc_getClass("LSApplicationRecord"); if (!c) { snprintf(res, cap, "class-missing"); return; }
        NSError *e = nil; id o = nil;
        if (!strcmp(api, "LSApplicationRecord-bundleid")) {
            o = [[c alloc] performSelector:NSSelectorFromString(@"initWithBundleIdentifier:allowPlaceholder:error:") withObject:@"com.apple.finder" withObject:nil];
            snprintf(res, cap, "result=%s", DiagCls((__bridge const void *)o, tmp, sizeof tmp)); return;
        } else if (!strcmp(api, "LSApplicationRecord-url")) {
            o = [[c alloc] performSelector:NSSelectorFromString(@"initWithURL:allowPlaceholder:error:") withObject:(__bridge NSURL *)CFBundleCopyBundleURL(CFBundleGetMainBundle()) withObject:nil];
            snprintf(res, cap, "result=%s", DiagCls((__bridge const void *)o, tmp, sizeof tmp)); return;
        } else if (!strcmp(api, "LSApplicationRecord-enum")) {
            id en = [c performSelector:NSSelectorFromString(@"enumeratorWithOptions:") withObject:nil];
            int n = 0; for (id x in en) { (void)x; if (++n >= 50) break; }
            snprintf(res, cap, "enumerator=%s records>=%d", DiagCls((__bridge const void *)en, tmp, sizeof tmp), n); return;
        }
        (void)e; snprintf(res, cap, "unknown-api"); return;
    } else if (!strcmp(api, "TransformProcessType") || !strcmp(api, "GetFrontProcess") || !strcmp(api, "GetProcessForPID")) {
        typedef int32_t (*F_X)(const uint32_t *, uint32_t); typedef int32_t (*F_F)(uint32_t *); typedef int32_t (*F_P)(int, uint32_t *);
        void *f = DiagSym(api); if (!f) { snprintf(res, cap, "unresolved"); return; }
        int32_t rc;
        if (!strcmp(api, "TransformProcessType")) { uint32_t cur2[2] = { 0, 2 }; const char *a = getenv("DIAG_ARG"); rc = ((F_X)f)(cur2, a ? (uint32_t)atoi(a) : 4); }
        else if (!strcmp(api, "GetFrontProcess")) { uint32_t psn[2] = { 0, 0 }; rc = ((F_F)f)(psn); }
        else { uint32_t psn[2] = { 0, 0 }; rc = ((F_P)f)((int)getpid(), psn); }
        snprintf(res, cap, "status=%d", (int)rc); return;
    } else if (!strcmp(api, "Transform+GetCurrent")) {
        typedef int32_t (*F_X)(const uint32_t *, uint32_t); typedef int32_t (*F_F)(uint32_t *);
        F_X fx = DiagSym("TransformProcessType"); F_F fg = DiagSym("GetCurrentProcess");
        if (!fx || !fg) { snprintf(res, cap, "unresolved"); return; }
        uint32_t cur2[2] = { 0, 2 }; const char *a = getenv("DIAG_ARG");
        int32_t r1 = fx(cur2, a ? (uint32_t)atoi(a) : 1);
        char l1[64]; snprintf(l1, sizeof l1, "transform status=%d", (int)r1); DiagLog("PROBE step", l1);
        uint32_t psn[2] = { 0, 0 }; int32_t r2 = fg(psn);
        snprintf(res, cap, "transform=%d getcurrent=%d", (int)r1, (int)r2); return;
    } else { snprintf(res, cap, "unknown-api"); return; }
    char t2[96];
    snprintf(res, cap, "result=%s error=%s", DiagCls(r, tmp, sizeof tmp), err ? DiagCls(err, t2, sizeof t2) : "no");
}

// DIAG_MODE=nh DIAG_NH=tee,pre,unc,abrt,poll,reclaim,class : enable individual pieces of the original hook (bisection of which piece changes the outcome)
static unsigned DiagNHFlags;
static BOOL DiagHas(const char *list, const char *w) { char buf[128]; snprintf(buf, sizeof buf, ",%s,", list); char key[64]; snprintf(key, sizeof key, ",%s,", w); return strstr(buf, key) != NULL; }
static void DiagNHPoll(void) {
    if (DiagNHFlags & 16) NHClaim();
    if (DiagNHFlags & 32) {
        const char *want = getenv("NAMEHOOK_CLASS");
        static BOOL done[16];
        if (want != NULL) {
            char list[256]; snprintf(list, sizeof list, "%s", want);
            char *save = NULL; int i = 0;
            for (char *nm = strtok_r(list, ",", &save); nm != NULL && i < 16; nm = strtok_r(NULL, ",", &save), i++) {
                if (done[i]) continue;
                Class k = objc_lookUpClass(nm);
                if (k == Nil) continue;
                done[i] = YES; fprintf(stderr, "DIAG t=%.3f class %s resolved\n", DiagNow(), nm);
            }
        }
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_MSEC), dispatch_get_global_queue(0, 0), ^{ DiagNHPoll(); });
}
static void DiagNH(const char *list) {
    NHOut = stderr;
    if (DiagHas(list, "tee")) { NHStartTee(); atexit(NHAtExit); DiagNHFlags |= 1; }
    if (DiagHas(list, "abrt")) { struct sigaction cur; if (sigaction(SIGABRT, NULL, &cur) == 0) { NHPrevAbrt = cur; struct sigaction mine; memset(&mine, 0, sizeof mine); mine.sa_sigaction = &NHAbrt; mine.sa_flags = SA_SIGINFO | SA_NODEFER; sigemptyset(&mine.sa_mask); sigaction(SIGABRT, &mine, NULL); } }
    if (DiagHas(list, "pre")) { NHPrevPre = objc_setExceptionPreprocessor(&NHPreprocess); DiagNHFlags |= 4; }
    if (DiagHas(list, "unc")) { NHPrevUncaught = NSGetUncaughtExceptionHandler(); NSSetUncaughtExceptionHandler(&NHUncaught); DiagNHFlags |= 8; }
    if (DiagHas(list, "reclaim")) DiagNHFlags |= 16;
    if (DiagHas(list, "class")) DiagNHFlags |= 32;
    if (DiagHas(list, "poll")) dispatch_async(dispatch_get_global_queue(0, 0), ^{ DiagNHPoll(); });
    DiagLog("nh flags", list);
}
static void DiagCheckIn(const char *variant);
static void *DiagProbeThread(void *arg) {
    const char *api = getenv("DIAG_API"); const char *at = getenv("DIAG_AT_MS");
    double t0 = DiagNow();
    id *napp = (id *)dlsym(RTLD_DEFAULT, "NSApp");
    while (napp != NULL && *napp == nil && DiagNow() - t0 < 60) usleep(2000);
    DiagLog("NSApp exists", napp == NULL ? "(symbol unresolved)" : NULL);
    if (at != NULL) usleep((useconds_t)(atoi(at)) * 1000);
    if (getenv("DIAG_PRECHECKIN") != NULL) DiagCheckIn("pre-probe");
    char res[256]; DiagLog("PROBE begin", api);
    DiagCall(api, res, sizeof res);
    char line[400]; snprintf(line, sizeof line, "%s %s", api, res); DiagLog("PROBE end", line);
    return NULL;
}

// ===== CHECKIN experiment (scratch, never for merge; user-approved single private call, 2026-11-16) =====
// Signature, LSSessionID and kLSDefaultSessionID are from Darling's open-source LaunchServicesPriv.h lines 12, 19 and 80
// (typedef int LSSessionID; kLSDefaultSessionID = -2; CFDictionaryRef _LSApplicationCheckIn(LSSessionID, CFDictionaryRef)).
// Prints only: resolved yes/no, result class name or nil, dictionary key COUNT, elapsed ms. No keys, no values.
typedef int CILSSessionID;
#define CI_kLSDefaultSessionID (-2)
typedef CFDictionaryRef (*CIF_CheckIn)(CILSSessionID, CFDictionaryRef);
static void DiagCheckIn(const char *variant) {
    static int once; if (__sync_lock_test_and_set(&once, 1)) return;
    double t0 = DiagNow();
    const char *how = "default";
    CIF_CheckIn f = (CIF_CheckIn)dlsym(RTLD_DEFAULT, "_LSApplicationCheckIn");
    if (f == NULL) { how = "dlopen"; f = (CIF_CheckIn)DiagSym("_LSApplicationCheckIn"); }
    if (f == NULL) { DiagLog("CHECKIN", variant); fprintf(stderr, "DIAG CHECKIN %s resolved=no\n", variant); fflush(stderr); return; }
    CFDictionaryRef r = f(CI_kLSDefaultSessionID, CFBundleGetInfoDictionary(CFBundleGetMainBundle()));
    double ms = (DiagNow() - t0) * 1000.0;
    char cls[96]; long cnt = -1;
    if (r != NULL && CFGetTypeID(r) == CFDictionaryGetTypeID()) cnt = (long)CFDictionaryGetCount(r);
    fprintf(stderr, "DIAG t=%.3f CHECKIN %s resolved=yes(%s) result=%s keycount=%ld ms=%.1f\n", DiagNow(), variant, how, DiagCls(r, cls, sizeof cls), cnt, ms);
    fflush(stderr);
}

// ===== SYSCTL3 experiment (scratch, never for merge): emulates darling-xnu 33a1a2834 (three-component kern.proc.all name accepted, as
// XNU bsd/kern/kern_sysctl.c:748 does) by dyld interposition, because the stage's libsystem_kernel cannot be rebuilt equivalently.
// Prints only a count of rewritten calls. Active only with DIAG_MODE=sysctl3.
static int CIFlagSysctl3;
static int CIRewritten;
static int ci_sysctl(int *name, u_int namelen, void *oldp, size_t *oldlenp, void *newp, size_t newlen) {
    if (CIFlagSysctl3 && namelen == 3 && name[0] == CTL_KERN && name[1] == KERN_PROC && name[2] == KERN_PROC_ALL) {
        int n = __sync_add_and_fetch(&CIRewritten, 1);
        if (n <= 5) { fprintf(stderr, "DIAG t=%.3f SYSCTL3 rewrote a 3-component kern.proc.all call n=%d\n", DiagNow(), n); fflush(stderr); }
        int n4[4] = { CTL_KERN, KERN_PROC, KERN_PROC_ALL, 0 };
        return sysctl(n4, 4, oldp, oldlenp, newp, newlen);
    }
    return sysctl(name, namelen, oldp, oldlenp, newp, newlen);
}
__attribute__((used)) static struct { const void *replacement; const void *replacee; } ci_interpose[] __attribute__((section("__DATA,__interpose"))) = {
    { (const void *)(uintptr_t)&ci_sysctl, (const void *)(uintptr_t)&sysctl },
};
static int DiagRun(const char *mode) {
    DiagLog("constructor mode", mode);
    if (getenv("DIAG_ABRT") != NULL) DiagInstallAbrt();
    if (!strcmp(mode, "sysctl3")) { CIFlagSysctl3 = 1; DiagLog("SYSCTL3 interposer armed", NULL); return 1; }
    if (!strcmp(mode, "checkinA")) { DiagCheckIn("A-ctor"); return 1; }
    if (!strcmp(mode, "checkinB")) {
        [[NSNotificationCenter defaultCenter] addObserverForName:@"NSApplicationWillFinishLaunchingNotification" object:nil queue:nil usingBlock:^(NSNotification *n) {
            DiagLog("WillFinishLaunching", pthread_main_np() ? "main" : "other"); DiagCheckIn("B-willfinish");
        }];
        return 1;
    }
    if (!strcmp(mode, "notif")) {
        [[NSNotificationCenter defaultCenter] addObserverForName:nil object:nil queue:nil usingBlock:^(NSNotification *n) {
            const char *nm = [[n name] UTF8String];
            if (nm && strstr(nm, "Mouse") == NULL) fprintf(stderr, "DIAG t=%.3f notif(%s) %s\n", DiagNow(), pthread_main_np() ? "main" : "other", nm);
        }];
        return 1;
    }
    if (!strcmp(mode, "noop")) return 1;
    if (!strcmp(mode, "nh") && getenv("DIAG_NH") != NULL) { DiagNH(getenv("DIAG_NH")); return 1; }
    if (!strcmp(mode, "sleep")) { const char *ms = getenv("DIAG_SLEEP_MS"); usleep((useconds_t)(ms ? atoi(ms) : 0) * 1000); DiagLog("constructor slept", ms); return 1; }
    if (!strcmp(mode, "probe") && getenv("DIAG_API") != NULL) { pthread_t t; pthread_create(&t, NULL, DiagProbeThread, NULL); return 1; }
    return 0;
}

__attribute__((constructor)) static void NHInstall(void) {
    { const char *dm = getenv("DIAG_MODE"); if (dm != NULL && DiagRun(dm)) return; }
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
