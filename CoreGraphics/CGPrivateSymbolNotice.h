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

#ifndef CGPRIVATESYMBOLNOTICE_H
#define CGPRIVATESYMBOLNOTICE_H

#include <stdio.h>
#include <stdlib.h>

// One line on stderr when a private function that is implemented from inference only is called, so a run shows
// which of them an application really uses. Off unless DARLING_LOG_PRIVATE_SYMBOLS is set.
#define CG_PRIVATE_SYMBOL_NOTICE() \
    do { \
        static int noticeEnabled = -1; \
        if (noticeEnabled < 0) \
            noticeEnabled = getenv("DARLING_LOG_PRIVATE_SYMBOLS") != NULL; \
        if (noticeEnabled) \
            fprintf(stderr, "CoreGraphics: private symbol %s called\n", __func__); \
    } while (0)

#endif
