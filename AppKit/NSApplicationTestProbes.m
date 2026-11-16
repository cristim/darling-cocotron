/*
 This file is part of Darling.

 Copyright (C) 2026 Darling developers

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

#import <AppKit/NSApplication.h>

// Private. Notes sends isRunningTest and then isLaunchedForTesting to its NSApplication subclass at launch (a launch that
// answers neither raises an unrecognized selector exception and the app goes on without finishing its startup). Neither
// the subclass nor anything it inherits defines them, so the answers belong to a category or to AppKit; nothing public
// documents either name. GUESS: both are test environment probes, and an app that is not under a test harness answers NO.
// A category an application framework defines on NSApplication replaces these.
@implementation NSApplication (TestProbes)

- (BOOL) isRunningTest {
    return NO;
}

- (BOOL) isLaunchedForTesting {
    return NO;
}

@end
