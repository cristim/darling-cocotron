/*
 This file is part of Darling.

 Darling is free software: you can redistribute it and/or modify
 it under the terms of the GNU General Public License as published by
 the Free Software Foundation, either version 3 of the License, or
 (at your option) any later version.

 Darling is distributed in the hope that it will be useful,
 but WITHOUT ANY WARRANTY; without even the implied warranty of
 MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 GNU General Public License for more details.

 You should have received a copy of the GNU General Public License
 along with Darling.  If not, see <http://www.gnu.org/licenses/>.
*/

#include <CoreFoundation/CoreFoundation.h>
#include <CoreGraphics/CoreGraphicsExport.h>
#include <pthread.h>
#include <stdint.h>
#include <stdio.h>

// Window server (CGS) functions that QuickTime Player, TV and ColorSync Utility import. No permitted source
// documents them beyond WebKit's declaration of CGSRegisterConnectionNotifyProc, so every behaviour here is a GUESS,
// marked as such. The common shape of the guess: this process has no window server that delivers global hot keys,
// connection notifications or per-window capture rules, and exactly one space (virtual desktop) exists, so a request
// to configure any of those is accepted and has no effect. Each function says so on stderr the first time it is
// called, so that the call is never silent. The no-ops never read their arguments, which stays correct whatever the
// real prototype is; they return 0, the CGError success value, in case a caller checks a result.
#define CGS_NOTE_ONCE(name, what) \
    do { \
        static int reported; \
        if (!__atomic_exchange_n(&reported, 1, __ATOMIC_RELAXED)) \
            fprintf(stderr, "CoreGraphics: " name " " what "\n"); \
    } while (0)

#define CGS_ACCEPTED_NO_EFFECT(name, what) \
    COREGRAPHICS_EXPORT int name(void) { \
        CGS_NOTE_ONCE(#name, what); \
        return 0; \
    }

// GUESS (not in the public documentation, not observed): connection notifications are only ever sent by a window
// server, so registering (and removing) a handler succeeds and the handler is never called. Success is the
// result WebKit's WindowServerConnection.mm requires of the registration (it asserts on any other), and the
// prototype is WebKit's: CGError(CGSConnectionID, proc, CGSNotificationType, void *arg). The prototype of the
// removal is a guess; it is not read, so it cannot go wrong.
CGS_ACCEPTED_NO_EFFECT(CGSRegisterConnectionNotifyProc, "accepts the handler; no window server sends notifications")
CGS_ACCEPTED_NO_EFFECT(CGSRemoveConnectionNotifyProc, "accepts the removal; no handler was ever called")

// GUESS (not in the public documentation, not observed): global hot keys are registered with the window server,
// which intercepts the keys system-wide. Neither backend has such a hook, so the registration is accepted and the
// key never fires.
CGS_ACCEPTED_NO_EFFECT(CGSSetHotKey, "accepts the hot key; it will never fire")
CGS_ACCEPTED_NO_EFFECT(CGSSetHotKeyEnabled, "accepts the change; no hot key was registered")
CGS_ACCEPTED_NO_EFFECT(CGSRemoveHotKey, "accepts the removal; no hot key was registered")

// GUESS (not in the public documentation, not observed): a window's shape is excluded from screen captures by the
// window server. Capturing the screen is not something that can be forbidden here, so the request is accepted and
// has no effect.
CGS_ACCEPTED_NO_EFFECT(CGSSetWindowCaptureExcludeShape, "accepts the shape; captures are not filtered")

// Spaces. GUESS (not in the public documentation, not observed): there is one implicit space with identifier 1,
// the one every window is on, on the Wayland and X11 backends alike. Showing, hiding, moving windows between
// spaces and setting a space's level have no effect on a single space, so they are no-ops.
CGS_ACCEPTED_NO_EFFECT(CGSShowSpaces, "accepts the request; there is one space and it is always shown")
CGS_ACCEPTED_NO_EFFECT(CGSHideSpaces, "accepts the request; there is one space and it is always shown")
CGS_ACCEPTED_NO_EFFECT(CGSRemoveWindowsFromSpaces, "accepts the request; every window is on the one space")
CGS_ACCEPTED_NO_EFFECT(CGSSpaceSetAbsoluteLevel, "accepts the level; spaces are not stacked")

// GUESS (not in the public documentation, not observed): a space creation returns the new space's 64-bit
// identifier (the Create rule, as every CG*Create) and CGSCopySpaces returns a new CFArray of CFNumber identifiers
// (the Copy rule). Created spaces exist only as identifiers, in the order they were created; the implicit space 1
// is always first. The mask CGSCopySpaces takes is not read: every mask answers with all the spaces. Destroying an
// identifier that is not a created space is accepted and does nothing (the real error value is unknown).
#define CGS_IMPLICIT_SPACE 1

static pthread_mutex_t g_spaceLock = PTHREAD_MUTEX_INITIALIZER;
static CFMutableArrayRef g_spaces;  // CFNumbers; the implicit space first. Guarded by g_spaceLock.
static int64_t g_nextSpace = CGS_IMPLICIT_SPACE + 1;

// Caller holds g_spaceLock.
static CFMutableArrayRef spaces(void)
{
    if (g_spaces == NULL) {
        int64_t implicit = CGS_IMPLICIT_SPACE;
        CFNumberRef number = CFNumberCreate(kCFAllocatorDefault, kCFNumberSInt64Type, &implicit);
        g_spaces = CFArrayCreateMutable(kCFAllocatorDefault, 0, &kCFTypeArrayCallBacks);
        CFArrayAppendValue(g_spaces, number);
        CFRelease(number);
    }
    return g_spaces;
}

COREGRAPHICS_EXPORT uint64_t CGSSpaceCreate(int32_t connection, void *reserved, CFDictionaryRef options)
{
    (void) connection; (void) reserved; (void) options;
    CGS_NOTE_ONCE("CGSSpaceCreate", "creates a space that exists only as an identifier");
    pthread_mutex_lock(&g_spaceLock);
    int64_t created = g_nextSpace++;
    CFNumberRef number = CFNumberCreate(kCFAllocatorDefault, kCFNumberSInt64Type, &created);
    CFArrayAppendValue(spaces(), number);
    CFRelease(number);
    pthread_mutex_unlock(&g_spaceLock);
    return (uint64_t) created;
}

COREGRAPHICS_EXPORT int CGSSpaceDestroy(int32_t connection, uint64_t space)
{
    (void) connection;
    CGS_NOTE_ONCE("CGSSpaceDestroy", "removes a space that exists only as an identifier");
    int64_t destroyed = (int64_t) space;
    CFNumberRef number = CFNumberCreate(kCFAllocatorDefault, kCFNumberSInt64Type, &destroyed);
    pthread_mutex_lock(&g_spaceLock);
    CFMutableArrayRef all = spaces();
    CFIndex found = CFArrayGetFirstIndexOfValue(all, CFRangeMake(0, CFArrayGetCount(all)), number);
    if (found > 0)  // index 0 is the implicit space, which cannot be destroyed
        CFArrayRemoveValueAtIndex(all, found);
    pthread_mutex_unlock(&g_spaceLock);
    CFRelease(number);
    return 0;
}

COREGRAPHICS_EXPORT CFArrayRef CGSCopySpaces(int32_t connection, uint32_t mask)
{
    (void) connection; (void) mask;
    CGS_NOTE_ONCE("CGSCopySpaces", "answers with the one implicit space and the spaces created in this process");
    pthread_mutex_lock(&g_spaceLock);
    CFArrayRef copy = CFArrayCreateCopy(kCFAllocatorDefault, spaces());
    pthread_mutex_unlock(&g_spaceLock);
    return copy;
}
