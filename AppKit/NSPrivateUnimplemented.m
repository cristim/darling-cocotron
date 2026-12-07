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
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>

// Private function that stock applications import. Nothing public documents its meaning or its values,
// so a call prints the name and aborts instead of answering with an invented accent color.
APPKIT_EXPORT intptr_t NSColorEffectiveUserAccentColor(void)
{
    fprintf(stderr, "AppKit: NSColorEffectiveUserAccentColor is not implemented\n");
    abort();
}

// More private AppKit functions that Xcode imports. Nothing permitted documents their arguments or results (the
// names do not say whether the NSSidebarGroupRow names are functions or constants), so a call prints the name and
// aborts. They have no prototype here on purpose: a caller built against the macOS SDK brings its own.
#define APPKIT_FAIL_LOUD(name) \
    APPKIT_EXPORT void name(void) \
    { \
        fprintf(stderr, "AppKit: " #name " is not implemented\n"); \
        abort(); \
    }

APPKIT_FAIL_LOUD(NSAccessibilityEntryPointIsAttributeSettable)
APPKIT_FAIL_LOUD(NSAccessibilityEntryPointIsAttributeSupported)
APPKIT_FAIL_LOUD(NSAccessibilityEntryPointPerformAction)
// STAGE-ONLY DIAGNOSTIC (lane edtabs, never upstream): a SwiftUI segmented Picker calls this private function (name seen in
// the guest's missing-symbol message, runs/edtabs-s2). The signature (id, id) -> id is a GUESS that this stub tests: it logs
// the two argument registers as raw pointers first, then the class of the first and the description of the second when
// they are objects (messaging a pointer that is not an object would crash; the raw line is already written), and answers
// nil so the program under test goes on to the sections after the Picker.
APPKIT_EXPORT id NSAccessibilityEntryPointValueForAttribute(id a, id b)
{
    fprintf(stderr, "EDTABS-AX NSAccessibilityEntryPointValueForAttribute raw x0=%p x1=%p\n", (void *) a, (void *) b);
    fprintf(stderr, "EDTABS-AX NSAccessibilityEntryPointValueForAttribute arg1class=%s arg2=%s\n",
            a ? class_getName(object_getClass(a)) : "nil",
            [b isKindOfClass: [NSString class]] ? [[b description] UTF8String] : "(not a string)");
    return nil;
}
APPKIT_FAIL_LOUD(NSSidebarGroupRowFont)
APPKIT_FAIL_LOUD(NSSidebarGroupRowTextColor_isEmphasized)
APPKIT_FAIL_LOUD(_NSNameFromKeyEquivalentString)
