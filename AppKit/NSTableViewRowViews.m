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

#import <AppKit/NSTableRowView.h>
#import <AppKit/NSTableView.h>

@implementation NSTableView (NSTableViewRowViews)

// GUESS: this table view builds the cell views of a row on demand and keeps no row views, so there is no on-screen row view to
// return. With makeIfNecessary the caller gets a standalone row view sized to the row; it is not in the view hierarchy, so what an
// application sets on it (selection, emphasis) has no visible effect. Without makeIfNecessary the answer is nil, the documented
// result for a row that is not on screen (not strictly right for a visible row).
- (NSTableRowView *) rowViewAtRow: (NSInteger) row makeIfNecessary: (BOOL) makeIfNecessary {
    if (!makeIfNecessary || row < 0 || row >= [self numberOfRows])
        return nil;
    return [[[NSTableRowView alloc] initWithFrame: [self rectOfRow: row]] autorelease];
}

@end
