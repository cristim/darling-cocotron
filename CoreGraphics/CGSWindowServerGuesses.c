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
#include <stdint.h>
#include <stdio.h>

// Window server (CGS) functions that QuickTime Player and TV import. No permitted source documents them beyond
// WebKit's declaration of CGSRegisterConnectionNotifyProc and Mozilla's declaration of the space mask, so every
// behaviour here is a GUESS, marked as such. The common shape of the guess: this process has no window server
// that sends connection notifications, and exactly one space (virtual desktop) exists, so a request to show, hide
// or re-level spaces, or to move windows between them, is accepted and has no effect. Each no-op says so on
// stderr the first time it is called, so that the call is never silent. The no-ops never read their arguments,
// which stays correct whatever the real prototype is; they return 0 (CGError success) in a full 64-bit register
// in case a caller checks a result.
//
// Deliberately NOT here, and still fail-loud: global hot keys (CGSSetHotKey, CGSSetHotKeyEnabled, CGSRemoveHotKey:
// upstream Cocotron has X11 hot key grabs that a silent no-op would collide with), the window capture exclusion
// (CGSSetWindowCaptureExcludeShape: a privacy request that must not be dropped silently) and space creation and
// destruction (CGSSpaceCreate, CGSSpaceDestroy: no public caller of either was found to constrain the prototype).
#define CGS_NOTE_ONCE(name, what) \
    do { \
        static int reported; \
        if (!__atomic_exchange_n(&reported, 1, __ATOMIC_RELAXED)) \
            fprintf(stderr, "CoreGraphics: " name " " what "\n"); \
    } while (0)

#define CGS_ACCEPTED_NO_EFFECT(name, what) \
    COREGRAPHICS_EXPORT int64_t name(void) { \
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

// Spaces. GUESS (not in the public documentation, not observed): there is one implicit space with identifier 1,
// the one every window is on, on the Wayland and X11 backends alike. Showing, hiding, moving windows between
// spaces and setting a space's level have no effect on a single space, so they are no-ops.
CGS_ACCEPTED_NO_EFFECT(CGSShowSpaces, "accepts the request; there is one space and it is always shown")
CGS_ACCEPTED_NO_EFFECT(CGSHideSpaces, "accepts the request; there is one space and it is always shown")
CGS_ACCEPTED_NO_EFFECT(CGSRemoveWindowsFromSpaces, "accepts the request; every window is on the one space")
CGS_ACCEPTED_NO_EFFECT(CGSSpaceSetAbsoluteLevel, "accepts the level; spaces are not stacked")

// GUESS (not in the public documentation, not observed): CGSCopySpaces(connection, mask) returns a new CFArray
// (the CF Copy naming convention) of CFNumber space identifiers. The mask bits are the ones Mozilla declares for
// the sibling CGSCopySpacesForWindows in widget/cocoa/nsCocoaWindow.mm lines 116-123: IncludesCurrent 1,
// IncludesOthers 2, IncludesUser 4 (all three: 7), and its line 114 types an identifier as NSUInteger, so a
// CFNumber of 64 bits; its comment at line 5429 says that space identifiers start at 1 (the default space).
// With the one implicit space, which is current and a user space, the answer is [1] when the mask has the Current
// or the User bit, and [] for a mask of only Others or of 0, because no other space exists.
#define CGS_SPACE_INCLUDES_CURRENT (1u << 0)
#define CGS_SPACE_INCLUDES_OTHERS (1u << 1)
#define CGS_SPACE_INCLUDES_USER (1u << 2)
#define CGS_IMPLICIT_SPACE 1

COREGRAPHICS_EXPORT CFArrayRef CGSCopySpaces(int32_t connection, uint32_t mask)
{
    (void) connection;
    CGS_NOTE_ONCE("CGSCopySpaces", "answers with the one implicit space, identifier 1, for the current and user masks");
    CFMutableArrayRef spaces = CFArrayCreateMutable(kCFAllocatorDefault, 0, &kCFTypeArrayCallBacks);
    if (mask & (CGS_SPACE_INCLUDES_CURRENT | CGS_SPACE_INCLUDES_USER)) {
        int64_t implicit = CGS_IMPLICIT_SPACE;
        CFNumberRef number = CFNumberCreate(kCFAllocatorDefault, kCFNumberSInt64Type, &implicit);
        CFArrayAppendValue(spaces, number);
        CFRelease(number);
    }
    return spaces;
}
