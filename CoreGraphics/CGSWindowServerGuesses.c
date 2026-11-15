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

#include <CoreGraphics/CoreGraphicsExport.h>
#include <stdint.h>
#include <stdio.h>

// Window server (CGS) functions that QuickTime Player and TV import. The connection notify registration and removal
// were observed on a real Mac (macOS 26.1, probe stubs_f1_probe1.c section notify); the space calls are GUESSes,
// marked as such. The common shape of the guess: this process has no window server that sends connection
// notifications, and exactly one space (virtual desktop) exists, so a request to show, hide or re-level spaces, or
// to move windows between them, is accepted and has no effect. Each no-op says so on
// stderr the first time it is called, so that the call is never silent. The no-ops never read their arguments,
// which stays correct whatever the real prototype is; they return 0 (CGError success) in a full 64-bit register
// in case a caller checks a result.
//
// Deliberately NOT here, and still fail-loud: global hot keys (CGSSetHotKey, CGSSetHotKeyEnabled, CGSRemoveHotKey:
// upstream Cocotron has X11 hot key grabs that a silent no-op would collide with), the window capture exclusion
// (CGSSetWindowCaptureExcludeShape: a privacy request that must not be dropped silently) and space creation and
// destruction (CGSSpaceCreate, CGSSpaceDestroy: no public caller of either was found to constrain the prototype),
// and CGSCopySpaces (a real Mac lists live window server state that no implicit space reproduces; see
// CGPrivateFailLoud.c).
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

// Observed on a real Mac (macOS 26.1, stubs_f1_probe1.c section notify): registering a handler returns 0, removing
// it returns 0, removing it again returns 0, and registering a NULL handler returns 0. Only a window server sends
// notifications, so the handler is never called here (GUESS, not in the public documentation, not observed: the
// handler is never called). The prototype is WebKit's WindowServerConnection.mm one: CGError(CGSConnectionID, proc,
// CGSNotificationType, void *arg); the removal was called with the same four arguments. The arguments are not read.
CGS_ACCEPTED_NO_EFFECT(CGSRegisterConnectionNotifyProc, "accepts the handler; no window server sends notifications")
CGS_ACCEPTED_NO_EFFECT(CGSRemoveConnectionNotifyProc, "accepts the removal; no handler was ever called")

// Spaces. GUESS (not in the public documentation, not observed): there is one implicit space with identifier 1,
// the one every window is on, on the Wayland and X11 backends alike. Showing, hiding, moving windows between
// spaces and setting a space's level have no effect on a single space, so they are no-ops.
CGS_ACCEPTED_NO_EFFECT(CGSShowSpaces, "accepts the request; there is one space and it is always shown")
CGS_ACCEPTED_NO_EFFECT(CGSHideSpaces, "accepts the request; there is one space and it is always shown")
CGS_ACCEPTED_NO_EFFECT(CGSRemoveWindowsFromSpaces, "accepts the request; every window is on the one space")
CGS_ACCEPTED_NO_EFFECT(CGSSpaceSetAbsoluteLevel, "accepts the level; spaces are not stacked")
