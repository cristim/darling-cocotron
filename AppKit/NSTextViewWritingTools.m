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

// Public NSTextView configuration of macOS 15 (Writing Tools and math expression completion) that applications set on
// their text views. Kept and returned; there are no Writing Tools here, so nothing acts on them. The values are
// NSInteger-sized enumerations and option sets, defaulting to 0.

#import <AppKit/NSTextView.h>
#import <Foundation/NSValue.h>
#import <objc/runtime.h>

static char writingToolsBehaviorKey, writingToolsInputOptionsKey, mathExpressionCompletionKey, rolloverButtonKey;

@interface NSTextView (NSTextViewWritingTools)
- (NSInteger) writingToolsBehavior;
- (void) setWritingToolsBehavior: (NSInteger) behavior;
- (NSUInteger) writingToolsAllowedInputOptions;
- (void) setWritingToolsAllowedInputOptions: (NSUInteger) options;
- (NSInteger) mathExpressionCompletionType;
- (void) setMathExpressionCompletionType: (NSInteger) type;
// Not in the public headers (GUESS from the name): whether a selection gets a rollover button. Kept, never acted on.
- (BOOL) usesRolloverButtonForSelection;
- (void) setUsesRolloverButtonForSelection: (BOOL) flag;
@end

@implementation NSTextView (NSTextViewWritingTools)

- (NSInteger) writingToolsBehavior {
    return [objc_getAssociatedObject(self, &writingToolsBehaviorKey) integerValue];
}

- (void) setWritingToolsBehavior: (NSInteger) behavior {
    objc_setAssociatedObject(self, &writingToolsBehaviorKey, [NSNumber numberWithInteger: behavior], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

- (NSUInteger) writingToolsAllowedInputOptions {
    return [objc_getAssociatedObject(self, &writingToolsInputOptionsKey) unsignedIntegerValue];
}

- (void) setWritingToolsAllowedInputOptions: (NSUInteger) options {
    objc_setAssociatedObject(self, &writingToolsInputOptionsKey, [NSNumber numberWithUnsignedInteger: options], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

- (NSInteger) mathExpressionCompletionType {
    return [objc_getAssociatedObject(self, &mathExpressionCompletionKey) integerValue];
}

- (void) setMathExpressionCompletionType: (NSInteger) type {
    objc_setAssociatedObject(self, &mathExpressionCompletionKey, [NSNumber numberWithInteger: type], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

- (BOOL) usesRolloverButtonForSelection {
    return [objc_getAssociatedObject(self, &rolloverButtonKey) boolValue];
}

- (void) setUsesRolloverButtonForSelection: (BOOL) flag {
    objc_setAssociatedObject(self, &rolloverButtonKey, [NSNumber numberWithBool: flag], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

@end
