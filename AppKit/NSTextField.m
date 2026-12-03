/* Copyright (c) 2006-2007 Christopher J. W. Lloyd

Permission is hereby granted, free of charge, to any person obtaining a copy of
this software and associated documentation files (the "Software"), to deal in
the Software without restriction, including without limitation the rights to
use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of
the Software, and to permit persons to whom the Software is furnished to do so,
subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS
FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR
COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER
IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN
CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */
#import <objc/runtime.h>
#import "NSKeyValueBinding/NSObject+BindingSupport.h"
#import "NSKeyValueBinding/NSTextFieldBinder.h"
#import <AppKit/NSApplication.h>
#import <AppKit/NSCursor.h>
#import <AppKit/NSAttributedString.h>
#import <AppKit/NSDragging.h>
#import <AppKit/NSFont.h>
#import <AppKit/NSParagraphStyle.h>
#import <AppKit/NSPasteboard.h>
#import <AppKit/NSTextField.h>
#import <AppKit/NSTextFieldCell.h>
#import <AppKit/NSTextStorage.h>
#import <AppKit/NSTextView.h>
#import <AppKit/NSWindow.h>

@interface NSTextView (TypingAttributesPrivate)
- (void) _updateTypingAttributes;
@end

@interface NSTextFieldCell (Private)

- (CGFloat) _fontSize;
- (void) _setFontSize: (CGFloat) fontSize;
- (NSString *) _fontFamilyName;
- (void) _setFontFamilyName: (NSString *) familyName;

@end

static char writingToolsKey, writingToolsAffordanceKey, contentTypeKey, lineBreakStrategyKey;

@implementation NSTextField

// LOCAL EXPERIMENT, never for upstream. QUIRK: -allowsWritingTools, -allowsWritingToolsAffordance, -contentType and
// -lineBreakStrategy and their setters exist and only store their value (NO, nil, 0 until set). Not documented here.
// Evidence: inference (weakest tier), SwiftUI's text field subclass was sent the setters while Xcode launched under
// Darling; nothing here acts on them. Test: tests/appkit-nstextfield-stored-state.m
- (BOOL) allowsWritingTools { return [objc_getAssociatedObject(self, &writingToolsKey) boolValue]; }
- (void) setAllowsWritingTools: (BOOL) flag { objc_setAssociatedObject(self, &writingToolsKey, [NSNumber numberWithBool: flag], OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
- (BOOL) allowsWritingToolsAffordance { return [objc_getAssociatedObject(self, &writingToolsAffordanceKey) boolValue]; }
- (void) setAllowsWritingToolsAffordance: (BOOL) flag {
    objc_setAssociatedObject(self, &writingToolsAffordanceKey, [NSNumber numberWithBool: flag], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
- (NSString *) contentType { return objc_getAssociatedObject(self, &contentTypeKey); }
- (void) setContentType: (NSString *) type { objc_setAssociatedObject(self, &contentTypeKey, type, OBJC_ASSOCIATION_COPY_NONATOMIC); }
- (NSInteger) lineBreakStrategy { return [objc_getAssociatedObject(self, &lineBreakStrategyKey) integerValue]; }
- (void) setLineBreakStrategy: (NSInteger) strategy {
    objc_setAssociatedObject(self, &lineBreakStrategyKey, [NSNumber numberWithInteger: strategy], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

@synthesize preferredMaxLayoutWidth = _preferredMaxLayoutWidth;

+ (instancetype)labelWithString:(NSString *)stringValue {
    NSTextField *field = [[[self alloc] initWithFrame:NSZeroRect] autorelease];
    [field setStringValue:stringValue];
    [field setEditable:NO];
    [field setSelectable:NO];
    [field setBezeled:NO];
    [field setBordered:NO];
    [field setDrawsBackground:NO];
    [field setLineBreakMode:NSLineBreakByClipping];
    [field sizeToFit];
    return field;
}

// Ported from upstream darling-cocotron (AppKit/NSTextField.m, 74826b6be), which this base predates: the two other
// public convenience constructors, +wrappingLabelWithString: and +textFieldWithString:.
+ (instancetype) wrappingLabelWithString: (NSString *) stringValue {
    NSTextField *label = [[[self alloc] initWithFrame: NSZeroRect] autorelease];
    [label setStringValue: (stringValue != nil) ? stringValue : @""];
    [label setBezeled: NO];
    [label setDrawsBackground: NO];
    [label setEditable: NO];
    [label setSelectable: YES];
    [label setFont: [NSFont systemFontOfSize: [NSFont systemFontSize]]];
    [label setLineBreakMode: NSLineBreakByWordWrapping];
    return label;
}

+ (instancetype) textFieldWithString: (NSString *) stringValue {
    NSTextField *field = [[[self alloc] initWithFrame: NSZeroRect] autorelease];
    [field setStringValue: (stringValue != nil) ? stringValue : @""];
    [field setBezeled: YES];
    [field setDrawsBackground: YES];
    [field setEditable: YES];
    [field setSelectable: YES];
    [field setFont: [NSFont systemFontOfSize: [NSFont systemFontSize]]];
    [field sizeToFit];
    return field;
}

// SDK header: a non-editable, non-selectable text field that displays attributed text; its line break mode is
// determined by the attributed string's paragraph style.
+ (instancetype)labelWithAttributedString:(NSAttributedString *)attributedStringValue {
    NSTextField *field = [[[self alloc] initWithFrame:NSZeroRect] autorelease];
    [field setAttributedStringValue:attributedStringValue];
    [field setEditable:NO];
    [field setSelectable:NO];
    [field setBezeled:NO];
    [field setBordered:NO];
    [field setDrawsBackground:NO];
    if ([attributedStringValue length] > 0) {
        NSParagraphStyle *style = [attributedStringValue attribute:NSParagraphStyleAttributeName
                                                           atIndex:0
                                                    effectiveRange:NULL];
        // GUESS: with no paragraph style the field keeps the cell's default (word wrapping, which is also the
        // default paragraph style's mode); the header does not say.
        if (style != nil)
            [field setLineBreakMode:[style lineBreakMode]];
    }
    [field sizeToFit];
    return field;
}

+ (Class) cellClass {
    return [NSTextFieldCell class];
}

+ (Class) _binderClassForBinding: (id) binding {
    if ([binding isEqual: @"value"])
        return [_NSTextFieldBinder class];
    else
        return [super _binderClassForBinding: binding];
}

- initWithCoder: (NSCoder *) coder {
    NSLog(@"NSTextField initWithCoder");
    [super initWithCoder: coder];
    [self registerForDraggedTypes:
                    [NSArray arrayWithObject: NSStringPboardType]];
    _automaticTextCompletionEnabled = YES;

    if ([coder allowsKeyedCoding]) {
        NSKeyedUnarchiver *keyed = (NSKeyedUnarchiver *) coder;

        [self setDelegate: [keyed decodeObjectForKey: @"NSDelegate"]];
        _errorAction = NSSelectorFromString(
                [keyed decodeObjectForKey: @"NSErrorAction"]);

        _preferredMaxLayoutWidth =
                [keyed decodeDoubleForKey: @"NSPreferredMaxLayoutWidth"];
        // TODO
    } else {
        NSInteger version = [coder versionForClassName: @"NSTextField"];

        if (version < 25) {
            [self setNextKeyView: [coder decodeObject]];
            [[coder decodeObject] setNextKeyView: self];
        }

        [self setDelegate: [coder decodeObject]];
        [coder decodeValuesOfObjCTypes: ":", &_errorAction];
    }
    return self;
}

- (void) encodeWithCoder: (NSCoder *) coder {
    [super encodeWithCoder: coder];

    if (coder.allowsKeyedCoding) {
        [coder encodeObject: _delegate forKey: @"NSDelegate"];
        [coder encodeObject: NSStringFromSelector(_errorAction)
                     forKey: @"NSErrorAction"];
        [coder encodeDouble: _preferredMaxLayoutWidth
                     forKey: @"NSPreferredMaxLayoutWidth"];
        // TODO
    } else {
        [NSException raise: NSInvalidArchiveOperationException
                    format: @"TODO: support unkeyed encoding in NSTextField"];
    }
}

- initWithFrame: (NSRect) frame {
    [super initWithFrame: frame];
    // Default for a NSTextFieldCell is NOT the same as NSTextField
    [_cell setEditable: YES];
    [_cell setSelectable: YES];
    [_cell setBezeled: YES];
    _automaticTextCompletionEnabled = YES;
    [self registerForDraggedTypes:
                    [NSArray arrayWithObject: NSStringPboardType]];
    return self;
}

- (BOOL) isFlipped {
    return YES;
}

// Stored only: field editing offers no completions yet.
- (BOOL) isAutomaticTextCompletionEnabled {
    return _automaticTextCompletionEnabled;
}

- (void) setAutomaticTextCompletionEnabled: (BOOL) value {
    _automaticTextCompletionEnabled = value;
}

- (BOOL) isOpaque {
    return [_cell drawsBackground] || [_cell isBezeled];
}

- (void) resetCursorRects {
    [_cell resetCursorRect: [self bounds] inView: self];
}

- delegate {
    return _delegate;
}

- (void) setDelegate: delegate {
    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    struct {
        SEL selector;
        NSString *name;
    } notes[] = {{@selector(controlTextDidBeginEditing:),
                  NSControlTextDidBeginEditingNotification},
                 {@selector(controlTextDidChange:),
                  NSControlTextDidChangeNotification},
                 {@selector(controlTextDidEndEditing:),
                  NSControlTextDidEndEditingNotification},
                 {NULL, nil}};
    int i;

    if (_delegate != nil)
        for (i = 0; notes[i].selector != NULL; i++)
            [center removeObserver: _delegate name: notes[i].name object: self];

    _delegate = delegate;

    for (i = 0; notes[i].selector != NULL; i++)
        if ([_delegate respondsToSelector: notes[i].selector])
            [center addObserver: _delegate
                       selector: notes[i].selector
                           name: notes[i].name
                         object: self];
}

- (NSColor *) backgroundColor {
    return [_cell backgroundColor];
}

- (NSColor *) textColor {
    return [_cell textColor];
}

- (BOOL) drawsBackground {
    return [_cell drawsBackground];
}

- (void) setBackgroundColor: (NSColor *) color {
    [_cell setBackgroundColor: color];
    [self setNeedsDisplay: YES];
}

- (void) setTextColor: (NSColor *) color {
    [_cell setTextColor: color];
    [self setNeedsDisplay: YES];
}

- (void) setDrawsBackground: (BOOL) flag {
    [_cell setDrawsBackground: flag];
    [self setNeedsDisplay: YES];
}

- (NSTextFieldBezelStyle) bezelStyle {
    return [_cell bezelStyle];
}

- (void) setBezelStyle: (NSTextFieldBezelStyle) style {
    [_cell setBezelStyle: style];
    [self setNeedsDisplay: YES];
}

- (NSString *) placeholderString {
    return [_cell placeholderString];
}

- (void) setPlaceholderString: (NSString *) placeholderString {
    [_cell setPlaceholderString: placeholderString];
}

- (NSAttributedString *) placeholderAttributedString {
    return [_cell placeholderAttributedString];
}

- (void) setPlaceholderAttributedString:
        (NSAttributedString *) placeholderAttributedString
{
    [_cell setPlaceholderAttributedString: placeholderAttributedString];
}

- (NSInteger) maximumNumberOfLines {
    // TODO
    return 0;
}

- (void) setMaximumNumberOfLines: (NSInteger) maximumNumberOfLines {
    // TODO
}

- (BOOL) acceptsFirstResponder {
    return YES;
}

- (BOOL) canBecomeKeyView {
    if (![self isEditable])
        return NO;

    return [super canBecomeKeyView];
}

- (BOOL) needsPanelToBecomeKey {
    return NO;
}

- (BOOL) becomeFirstResponder {
    [self selectText: nil];
    return YES;
}

- (void) _selectTextWithRange: (NSRange) range {
    NSTextFieldCell *cell = [self selectedCell];

    if (![cell isEnabled])
        return;

    if ([cell isEditable] || [cell isSelectable]) {
        if (_currentEditor == nil) {
            NSText *editor = [[self window] fieldEditor: YES forObject: self];
            _currentEditor = [[cell setUpFieldEditorAttributes: editor] retain];
            [_currentEditor setDelegate: self];
            [_currentEditor registerForDraggedTypes: [self _draggedTypes]];
            [[self window] makeFirstResponder: _currentEditor];
        }

        [cell selectWithFrame: [self bounds]
                       inView: self
                       editor: _currentEditor
                     delegate: self
                        start: range.location
                       length: range.length];
    }
}

- (void) selectText: sender {
    [self _selectTextWithRange: NSMakeRange(0, [[self stringValue] length])];
}

- (void) setPreviousText: text {
    // FIX, not sure how to implement this
    //   [self setPreviousKeyView:text];
}

- (void) setNextText: text {
    [self setNextKeyView: text];
}

- previousText {
    return [self previousKeyView];
}

- nextText {
    return [self nextKeyView];
}

- (void) validateEditing {
    if (_currentEditor) {
        NSString *string = [_currentEditor string];
        BOOL acceptsString = YES;
        NSFormatter *formatter = [self formatter];
        if (formatter) {
            acceptsString = NO;

            id objectValue = nil;
            NSString *error = nil;
            if ([formatter getObjectValue: &objectValue
                                forString: string
                         errorDescription: &error] == YES) {
                [[self selectedCell] setObjectValue: objectValue];
            } else {
                // Ask the delegate what to do
                SEL sel = @selector(control:
                        didFailToFormatString:errorDescription:);
                if ([_delegate respondsToSelector: sel]) {
                    acceptsString = [_delegate control: self
                                 didFailToFormatString: string
                                      errorDescription: error];
                }
            }
        }
        if (acceptsString) {
            if ([_currentEditor isRichText]) {
                if ([_currentEditor isKindOfClass: [NSTextView class]]) {
                    NSTextView *textview = (NSTextView *) _currentEditor;
                    NSAttributedString *text = [textview textStorage];
                    NSAttributedString *attrStr = [[[NSAttributedString alloc]
                            initWithAttributedString: text] autorelease];
                    [[self selectedCell] setAttributedStringValue: attrStr];
                } else {
                    [[self selectedCell] setStringValue: string];
                }
            } else {
                [[self selectedCell] setStringValue: string];
            }
        }
    }
}

- (void) textDidEndEditing: (NSNotification *) note {

    int movement = [[[note userInfo] objectForKey: @"NSTextMovement"] intValue];

    [super textDidEndEditing: note];

    if (movement == NSReturnTextMovement ||
        [[self selectedCell] sendsActionOnEndEditing])
        [self sendAction: [self action] to: [self target]];

    if (movement == NSTabTextMovement)
        [[self window] selectKeyViewFollowingView: self];

    if (movement == NSBacktabTextMovement)
        [[self window] selectKeyViewPrecedingView: self];
}

- (void) mouseDown: (NSEvent *) event {
    NSTextFieldCell *cell = [self selectedCell];

    if (![cell isEnabled])
        return;

    if ([[self window] firstResponder] != self) {
        // This will create our editor if needed
        [[self window] makeFirstResponder: self];
    }

    NSPoint point = [self convertPoint: [event locationInWindow] fromView: nil];
    NSRect bounds = [self bounds];
    NSRect editingFrame = [cell titleRectForBounds: bounds];
    NSRect hitRect = NSMakeRect(editingFrame.origin.x, bounds.origin.y,
                                editingFrame.size.width, bounds.size.height);

    // In case we get the mouse down because we hadn't an editor yet, propagate
    // the mouse event to the editor
    if (_currentEditor &&
        NSMouseInRect(point, hitRect, [self isFlipped])) {
        [_currentEditor mouseDown: event];
    } else {
        [super mouseDown: event];
    }
}

- (void) rightMouseDown: (NSEvent *) event {
    if (_currentEditor) {
        [_currentEditor rightMouseDown: event];
    } else {
        [super rightMouseDown: event];
    }
}

- (void) keyDown: (NSEvent *) event {
    if (_currentEditor) {
        [_currentEditor keyDown: event];
    } else {
        [super keyDown: event];
    }
}

- (BOOL) performKeyEquivalent: (NSEvent *) event {
    if (_currentEditor && [_currentEditor performKeyEquivalent: event])
        return YES;
    return [super performKeyEquivalent: event];
}

- (BOOL) textShouldBeginEditing: (NSText *) text {
    if ([_delegate respondsToSelector: @selector(control:
                                               textShouldBeginEditing:)])
        if ([_delegate control: self textShouldBeginEditing: text] == NO) {
            NSBeep();
            return NO;
        }
    return YES;
}

- (BOOL) textShouldEndEditing: (NSText *) text {
    if ([_delegate respondsToSelector: @selector(control:
                                               textShouldEndEditing:)])
        if ([_delegate control: self textShouldEndEditing: text] == NO) {
            NSBeep();
            return NO;
        }

    NSFormatter *formatter = [[self selectedCell] formatter];
    BOOL acceptsString = YES;
    if (formatter) {
        // Ask the formatter if the string is valid
        // If it's not, then we'll present an error and refuse the end of the
        // editing

        NSString *string = [text string];
        id objectValue;
        NSError *error = nil;
        if ([formatter isKindOfClass: [NSNumberFormatter class]]) {
            NSNumberFormatter *numberFormatter =
                    (NSNumberFormatter *) formatter;
            acceptsString = [numberFormatter getObjectValue: &objectValue
                                                  forString: string
                                                      range: NULL
                                                      error: &error];
        } else {
            NSString *errorString;
            if ([formatter getObjectValue: &objectValue
                                forString: string
                         errorDescription: &errorString] == NO) {

                acceptsString = NO;
                NSDictionary *info = nil;
                if (errorString == nil) {
                    // Just in case we get no error from the formatter
                    errorString = NSLocalizedStringFromTableInBundle(
                            @"Invalid number", nil,
                            [NSBundle bundleForClass: [NSTextField class]],
                            @"");
                }
                info = [NSDictionary
                        dictionaryWithObject: errorString
                                      forKey: NSLocalizedDescriptionKey];
                error = [NSError errorWithDomain: NSCocoaErrorDomain
                                            code: 2048
                                        userInfo: info];
            }
        }
        if (error) {
            [self presentError: error];
        }
    }
    return acceptsString;
}

- (void) setEditable: (BOOL) flag {
    [super setEditable: flag];
    [_currentEditor setEditable: [self isEditable]];
}

- (void) setSelectable: (BOOL) flag {
    [super setSelectable: flag];
    [_currentEditor setSelectable: [self isSelectable]];
}

- (NSString *) _stringForTargetValue: (id) targetValue {
    NSString *str = nil;
    if ([self formatter] != nil)
        str = [[self formatter] editingStringForObjectValue: targetValue]
                      ?: [[self formatter] stringForObjectValue: targetValue];
    if (str == nil) {
        if ([targetValue isKindOfClass: [NSString class]])
            str = (NSString *) targetValue;
        else if ([targetValue isKindOfClass: [NSAttributedString class]])
            str = [(NSAttributedString *) targetValue string];
        else if ([targetValue respondsToSelector: @selector(descriptionWithLocale:)])
            str = [targetValue descriptionWithLocale: [NSLocale currentLocale]];
        else if ([targetValue respondsToSelector: @selector(description)])
            str = [targetValue description];
    }
    return str ?: @"";
}

- (void) _syncCurrentEditorSelectingEntireString: (BOOL) isEntireString
                                   previousRange: (NSRange) selectedRange
                                      attributed: (BOOL) useAttributed
                                     targetValue: (id) targetValue
{
    NSAttributedString *attrValue = [targetValue isKindOfClass: [NSAttributedString class]]
                                            ? (NSAttributedString *) targetValue
                                            : nil;
    if ([_currentEditor isKindOfClass: [NSTextView class]]) {
        NSTextView *editorView = (NSTextView *) _currentEditor;
        NSTextStorage *storage = [editorView textStorage];
        NSMutableParagraphStyle *paraStyle =
                [[[NSParagraphStyle defaultParagraphStyle] mutableCopy]
                        autorelease];
        [paraStyle setAlignment: [self alignment]];
        [paraStyle setLineBreakMode: [self lineBreakMode]];
        if (useAttributed && [attrValue length] > 0) {
            NSMutableAttributedString *mutableAttr =
                    [[attrValue mutableCopy] autorelease];
            NSFont *defaultFont = [self font] ?: [_currentEditor font];
            if (defaultFont != nil) {
                NSUInteger length = [mutableAttr length];
                NSUInteger index = 0;
                while (index < length) {
                    NSRange effRange = NSMakeRange(0, 0);
                    id fontAttr = [mutableAttr attribute: NSFontAttributeName
                                                 atIndex: index
                                          effectiveRange: &effRange];
                    if (fontAttr == nil && effRange.length > 0) {
                        [mutableAttr addAttribute: NSFontAttributeName
                                            value: defaultFont
                                            range: effRange];
                    }
                    if (effRange.length == 0)
                        break;
                    index = NSMaxRange(effRange);
                }
            }
            NSUInteger length = [mutableAttr length];
            NSUInteger index = 0;
            while (index < length) {
                NSRange effRange = NSMakeRange(0, 0);
                id styleAttr = [mutableAttr attribute: NSParagraphStyleAttributeName
                                              atIndex: index
                                       effectiveRange: &effRange];
                if (styleAttr == nil && effRange.length > 0) {
                    [mutableAttr addAttribute: NSParagraphStyleAttributeName
                                        value: paraStyle
                                        range: effRange];
                }
                if (effRange.length == 0)
                    break;
                index = NSMaxRange(effRange);
            }
            [storage setAttributedString: mutableAttr];
        } else {
            NSString *str = [self _stringForTargetValue: targetValue];
            NSMutableDictionary *attrs = [NSMutableDictionary
                    dictionaryWithObject: paraStyle
                                  forKey: NSParagraphStyleAttributeName];
            NSFont *defaultFont = [self font] ?: [_currentEditor font];
            if (defaultFont != nil)
                [attrs setObject: defaultFont forKey: NSFontAttributeName];
            NSColor *color = [self textColor] ?: [_currentEditor textColor];
            if (color != nil)
                [attrs setObject: color forKey: NSForegroundColorAttributeName];
            NSAttributedString *plainAttr = [[[NSAttributedString alloc]
                    initWithString: str
                        attributes: attrs] autorelease];
            [storage setAttributedString: plainAttr];
        }
    } else {
        [_currentEditor setString: [self _stringForTargetValue: targetValue]];
    }

    NSRange entireString = NSMakeRange(0, [[_currentEditor string] length]);
    if (isEntireString) {
        [_currentEditor setSelectedRange: entireString];
    } else {
        if (selectedRange.location > entireString.length)
            selectedRange = NSMakeRange(entireString.length, 0);
        else if (NSMaxRange(selectedRange) > entireString.length)
            selectedRange.length = entireString.length - selectedRange.location;
        [_currentEditor setSelectedRange: selectedRange];
    }
    if ([_currentEditor isKindOfClass: [NSTextView class]])
        [(NSTextView *) _currentEditor _updateTypingAttributes];
    [self invalidateIntrinsicContentSize];
    [self setNeedsDisplay: YES];
}

- (void) setObjectValue: (id<NSCopying>) object {
    if (!_currentEditor)
        [super setObjectValue: object];
    else {
        NSRange selectedRange = [_currentEditor selectedRange];
        BOOL isEntireString =
                NSEqualRanges(selectedRange,
                              NSMakeRange(0, [[_currentEditor string] length]));
        BOOL isAttr = [(id) object isKindOfClass: [NSAttributedString class]];
        [[self selectedCell] setObjectValue: object];
        [self _syncCurrentEditorSelectingEntireString: isEntireString
                                        previousRange: selectedRange
                                           attributed: isAttr
                                          targetValue: [[self selectedCell] objectValue]];
    }
}

- (void) setStringValue: (NSString *) value {
    if (!_currentEditor)
        [super setStringValue: value];
    else {
        NSRange selectedRange = [_currentEditor selectedRange];
        BOOL isEntireString =
                NSEqualRanges(selectedRange,
                              NSMakeRange(0, [[_currentEditor string] length]));
        [[self selectedCell] setStringValue: value];
        [self _syncCurrentEditorSelectingEntireString: isEntireString
                                        previousRange: selectedRange
                                           attributed: NO
                                          targetValue: [[self selectedCell] objectValue]];
    }
}

- (void) setAttributedStringValue: (NSAttributedString *) value {
    if (!_currentEditor)
        [super setAttributedStringValue: value];
    else {
        NSRange selectedRange = [_currentEditor selectedRange];
        BOOL isEntireString =
                NSEqualRanges(selectedRange,
                              NSMakeRange(0, [[_currentEditor string] length]));
        [[self selectedCell] setAttributedStringValue: value];
        [self _syncCurrentEditorSelectingEntireString: isEntireString
                                        previousRange: selectedRange
                                           attributed: YES
                                          targetValue: [[self selectedCell] objectValue]];
    }
}

- (void) setFont: (NSFont *) font {
    // Don't do extra work if we don't need to...
    if (font != [self font]) {
        [super setFont: font];
        [_currentEditor setFont: [self font]];
    }
}

- (void) setAlignment: (NSTextAlignment) alignment {
    [super setAlignment: alignment];
    [_currentEditor setAlignment: [self alignment]];
}

- (void) setRefusesFirstResponder: (BOOL) flag {
    [_cell setRefusesFirstResponder: flag];
}

- (BOOL) textView: (NSTextView *) textView doCommandBySelector: (SEL) selector {
    if ([_delegate respondsToSelector: @selector(control:textView:doCommandBySelector:)]) {
        return [_delegate control: self
                         textView: textView
              doCommandBySelector: selector];
    }
    return NO;
}

- (void) doCommandBySelector: (SEL) selector {
    BOOL didSelector = NO;

    if ([_delegate respondsToSelector: @selector(control:
                                                textView:doCommandBySelector:)])
        didSelector = [_delegate control: self
                                textView: (NSTextView *) _currentEditor
                     doCommandBySelector: selector];

    if (!didSelector)
        [super doCommandBySelector: selector];
}

- (void) setTitleWithMnemonic: (NSString *) value {
    [self setStringValue: value];
}

- (BOOL) allowsDefaultTighteningForTruncation {
    return [(NSTextFieldCell *) _cell allowsDefaultTighteningForTruncation];
}

- (void) setAllowsDefaultTighteningForTruncation: (BOOL) flag {
    [(NSTextFieldCell *) _cell setAllowsDefaultTighteningForTruncation: flag];
}

- (BOOL) allowsEditingTextAttributes {
    return [(NSTextFieldCell *) _cell allowsEditingTextAttributes];
}

- (void) setAllowsEditingTextAttributes: (BOOL) flag {
    [(NSTextFieldCell *) _cell setAllowsEditingTextAttributes: flag];
}

- (NSSize) intrinsicContentSize {
    NSSize size = [super intrinsicContentSize];
    if ([self isEditable])
        size.width = NSViewNoIntrinsicMetric;
    return size;
}

- (CGFloat) _verticalTextInset {
    if ([self isBezeled])
        return 3.0;
    if ([self isBordered])
        return 2.0;
    return 0.0;
}

- (CGFloat) firstBaselineOffsetFromTop {
    NSFont *font = [self font] ?: [NSFont systemFontOfSize: [NSFont systemFontSize]];
    return [self _verticalTextInset] + [font ascender];
}

- (CGFloat) lastBaselineOffsetFromBottom {
    NSFont *font = [self font] ?: [NSFont systemFontOfSize: [NSFont systemFontSize]];
    return [self _verticalTextInset] + MAX(0.0, -[font descender]);
}

@end

@implementation NSTextField (Bindings)

- (CGFloat) _fontSize {
    return [(NSTextFieldCell *) _cell _fontSize];
}
- (void) _setFontSize: (CGFloat) fontSize {
    [(NSTextFieldCell *) _cell _setFontSize: fontSize];
}
- (NSString *) _fontFamilyName {
    return [(NSTextFieldCell *) _cell _fontFamilyName];
}

- (void) _setFontFamilyName: (NSString *) familyName {
    [(NSTextFieldCell *) _cell _setFontFamilyName: familyName];
}

@end

@implementation NSTextField (NonVibrantAppearance)

// Name observed as an unrecognized selector sent by a guest application's text field subclass from its nib's -awakeFromNib
// (rung 4 of the escalation ladder; the application's behaviour supplies only the name). GUESS: a flag asking for text drawn
// without vibrancy. Cocotron draws no vibrancy, so there is nothing to switch and the flag is not kept.
- (void) _setUsesNonVibrantAppearance: (BOOL) usesNonVibrantAppearance {
}

@end
