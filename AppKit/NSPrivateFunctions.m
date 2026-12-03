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

#import <AppKit/AppKitExport.h>
#include <stdio.h>
#include <stdlib.h>

// Private AppKit functions that stock applications import. No public header or document gives their
// arguments, results or meaning, so each is exported with no signature (void, GUESS: the real ones take
// arguments and some return values) and a call prints the name and aborts instead of answering with an
// invented value. Whether the applications bind them as functions or as data is not known (GUESS: functions).
static void notImplemented(const char *name) __attribute__((noreturn));

static void notImplemented(const char *name) {
    fprintf(stderr, "AppKit: %s is not implemented\n", name);
    abort();
}

// Imported by Calendar.
APPKIT_EXPORT void NSSidebarMetricsForRowSize(void) {
    notImplemented("NSSidebarMetricsForRowSize");
}

// Imported by Notes and SwiftUI. QUIRK: answers NSTableViewRowSizeStyleMedium (2, the public enum of NSTableView.h),
// as an NSInteger, whatever the arguments (none are read). Not documented: the name suggests the current row size
// style, and Medium is taken to be the system default. Evidence: inference (weakest tier), an application launched
// under Darling called it from SwiftUI and aborted on the fail-loud stub; what macOS answers, and whether the real
// function takes arguments, is not observed. Needs maintainer approval. Test: tests/appkit-private-fail-loud-batch3.m
APPKIT_EXPORT long NSTableViewCurrentRowSizeStyle(void) {
    return 2; // NSTableViewRowSizeStyleMedium
}

// Imported by Contacts. The C name starts with an underscore, so the binary symbol starts with two.
APPKIT_EXPORT void _nsBeginNSPSupport(void) {
    notImplemented("_nsBeginNSPSupport");
}
