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
APPKIT_FAIL_LOUD(NSAccessibilityEntryPointValueForAttribute)
APPKIT_FAIL_LOUD(NSSidebarGroupRowFont)
APPKIT_FAIL_LOUD(NSSidebarGroupRowTextColor_isEmphasized)
APPKIT_FAIL_LOUD(_NSNameFromKeyEquivalentString)
