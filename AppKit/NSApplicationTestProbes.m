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

// HOLD: not for upstream until a maintainer signs off (upstream AGENTS.md section 3 and section 7: a private selector, inference
// tier evidence). It exists so a stock app's launch can continue while its owner is unknown.
//
// QUIRK: NSApplication answers NO to isRunningTest and isLaunchedForTesting.
// Not documented: no public source names either selector. Evidence, inference tier (the weakest): a stock application sends
// both to its NSApplication subclass at launch. By name, neither the subclass, NSApplication in this tree, NSResponder, NSView,
// NSWindow nor NSObject defines them, and no loaded image adds them to any of those classes: an own probe listed, by image base
// name, the images that contribute methods to NSApplication (this tree's AppKit, ViewBridge, _AppIntents_AppKit and CoreCDPUI)
// and to NSView and NSWindow (about a dozen cache images and the application itself), so categories of cache images and of the
// application do attach to this tree's classes and a loader-wide category failure is not the explanation. With both answering
// NO the launch continues. NO is the neutral answer of a process outside a test harness. OS versions: unknown. Not scoped by
// application. If an image later defines the same selector on NSApplication, which definition wins is undefined (Apple,
// "Programming with Objective-C", Customizing Existing Classes), so nothing here relies on being replaced.
// Test: tests/appkit-application-test-probes.m
@implementation NSApplication (TestProbes)

- (BOOL) isRunningTest {
    return NO;
}

- (BOOL) isLaunchedForTesting {
    return NO;
}

@end
