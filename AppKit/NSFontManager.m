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

#import "CocotronThreadShared.h"
#import <objc/runtime.h>
#import <CoreText/CTFont.h>
#import <AppKit/NSApplication.h>
#import <AppKit/NSAttributedString.h>
#import <AppKit/NSFont.h>
#import <AppKit/NSFontFamily.h>
#import <AppKit/NSFontManager.h>
#import <AppKit/NSFontPanel.h>
#import <AppKit/NSFontTypeface.h>
#import <AppKit/NSMenu.h>
#import <AppKit/NSMenuItem.h>
#import <AppKit/NSNibLoading.h>
#import <AppKit/NSRaise.h>

@implementation NSFontManager

static Class _fontManagerFactory;
static Class _fontPanelFactory;
// Per-instance counter (associated object to preserve subclass ivar layout) tracking -setSelectedFont:isMultiple: calls.
static const char NSFontManagerSelectionGenerationKey;

+ (NSFontManager *) sharedFontManager {
    NSString *name = @"NSFontManager";

    if (_fontManagerFactory != Nil)
        name = NSStringFromClass(_fontManagerFactory);

    return CocotronThreadSharedObject(name, YES);
}

+ (void) setFontManagerFactory: (Class) value {
    _fontManagerFactory = value;
}

+ (void) setFontPanelFactory: (Class) value {
    _fontPanelFactory = value;
}

- init {
    _panel = nil;
    _action = @selector(changeFont:);
    _selectedFont = [[NSFont userFontOfSize: 0] retain];
    _isMultiple = NO;
    return self;
}

- delegate {
    return _delegate;
}

- target {
    return _target;
}

- (SEL) action {
    return _action;
}

- (void) setDelegate: delegate {
    _delegate = delegate;
}

- (void) setTarget: target {
    _target = target;
}

- (void) setAction: (SEL) value {
    _action = value;
}

- (NSFontAction) currentFontAction {
    return _currentFontAction;
}

- (NSArray *) collectionNames {
    NSUnimplementedMethod();
    return nil;
}

- (BOOL) addCollection: (NSString *) name options: (int) options {
    NSUnimplementedMethod();
    return 0;
}

- (void) addFontDescriptors: (NSArray *) descriptors
               toCollection: (NSString *) name
{
    NSUnimplementedMethod();
}

- (BOOL) removeCollection: (NSString *) name {
    NSUnimplementedMethod();
    return 0;
}

- (NSArray *) fontDescriptorsInCollection: (NSString *) name {
    NSUnimplementedMethod();
    return nil;
}

- (NSArray *) availableFonts {
    NSMutableArray *result = [NSMutableArray array];
    NSArray *families = [NSFontFamily allFontFamilyNames];
    int i, count = [families count];

    for (i = 0; i < count; i++) {
        NSString *familyName = [families objectAtIndex: i];
        NSFontFamily *family = [NSFontFamily fontFamilyWithName: familyName];
        NSArray *typefaces = [family typefaces];
        int t, tcount = [typefaces count];

        for (t = 0; t < tcount; t++) {
            NSFontTypeface *typeface = [typefaces objectAtIndex: t];
            NSString *name = [typeface name];

            [result addObject: name];
        }
    }

    return result;
}

- (NSArray *) availableFontFamilies {
    NSArray *families = [NSFontFamily allFontFamilyNames];

    if (![_delegate respondsToSelector: @selector(fontManager:
                                                willIncludeFont:)])
        return families;
    else {
        NSMutableArray *result = [NSMutableArray array];
        int i, count = [families count];

        for (i = 0; i < count; i++) {
            NSString *familyName = [families objectAtIndex: i];
            NSFontFamily *family =
                    [NSFontFamily fontFamilyWithName: familyName];
            NSArray *typefaces = [family typefaces];
            int t, tcount = [typefaces count];

            for (t = 0; t < tcount; t++) {
                NSFontTypeface *typeface = [typefaces objectAtIndex: t];
                NSString *name = [typeface name];

                if ([_delegate fontManager: self willIncludeFont: name]) {
                    [result addObject: familyName];
                    break;
                }
            }
        }

        return result;
    }
}

- (NSArray *) availableMembersOfFontFamily: (NSString *) familyName {
    NSMutableArray *result = [NSMutableArray array];
    if (familyName == nil)
        return result;
    NSFontFamily *family = [NSFontFamily fontFamilyWithName: familyName];
    NSArray *typefaces = [family typefaces];
    int i, count = [typefaces count];

    for (i = 0; i < count; i++) {
        NSFontTypeface *typeface = [typefaces objectAtIndex: i];
        NSString *name = [typeface name];
        NSString *traitName = [typeface traitName];

        if (name == nil)
            name = familyName;
        if (traitName == nil)
            traitName = @"Regular";

        // Callers expect an array of four objects
        [result addObject: [NSArray arrayWithObjects: name, traitName,
                                                      [NSNumber
                                                              numberWithInt: 0],
                                                      [NSNumber
                                                              numberWithInt: 0],
                                                      nil]];
    }

    return result;
}

- (NSArray *) availableFontNamesMatchingFontDescriptor:
        (NSFontDescriptor *) descriptor
{
    NSUnimplementedMethod();
    return nil;
}

- (NSArray *) availableFontNamesWithTraits: (NSFontTraitMask) traits {
    NSUnimplementedMethod();
    return nil;
}

- (BOOL) fontNamed: (NSString *) name hasTraits: (NSFontTraitMask) traits {
    NSFont *font = [NSFont fontWithName: name size: 12];
    NSFontTraitMask fontTraits = [self traitsOfFont: font];
    return (traits & fontTraits) == traits;
}

- (NSFont *) fontWithFamily: (NSString *) familyName
                     traits: (NSFontTraitMask) traits
                     weight: (int) weight
                       size: (CGFloat) size
{
    // Note : weight is ignored

    NSFontFamily *family = [NSFontFamily fontFamilyWithName: familyName];
    NSArray *typefaces = [family typefaces];
    int i, count = [typefaces count];
    NSString *fontName = nil;

    for (i = 0; i < count; i++) {
        NSFontTypeface *typeface = [typefaces objectAtIndex: i];
        NSFontTraitMask checkTraits = [typeface traits];

        if (((traits & NSItalicFontMask) == (checkTraits & NSItalicFontMask)) &&
            ((traits & NSBoldFontMask) == (checkTraits & NSBoldFontMask))) {
            fontName = [typeface name];
            break;
        }
    }

    if (fontName == nil) {
        // match something!
        if ([typefaces count] > 0) {
            NSFontTypeface *typeface = [typefaces objectAtIndex: 0];
            fontName = [typeface name];
        }
    }

    NSFont *font = nil;
    if (fontName != nil) {
        font = [NSFont fontWithName: fontName size: size];
    } else {
        NSLog(@"unable to match any font in faces '%@' of family '%@' with "
              @"traits mask: %d",
              typefaces, familyName, traits);
    }

    return font;
}

- (int) weightOfFont: (NSFont *) font {
    return 5; // default to the normal weight
}

- (NSFontTraitMask) traitsOfFont: (NSFont *) font {
    if (font == nil)
        return 0;
    NSFontTypeface *typeface =
            [NSFontFamily fontTypefaceWithName: [font fontName]];
    if (typeface != nil)
        return [typeface traits];
    return (NSFontTraitMask) CTFontGetSymbolicTraits((CTFontRef) font);
}

- (NSString *) localizedNameForFamily: (NSString *) family
                                 face: (NSString *) face
{
    if (face == nil) {
        return family;
    }
    return [NSString stringWithFormat: @"%@ %@", family, face];
}

- (void) setFontPanel: (NSFontPanel *) panel {
    panel = [panel retain];
    [_panel release];
    _panel = panel;
}

- (NSFontPanel *) fontPanel: (BOOL) create {
    if (_panel == nil && create) {
        [NSBundle loadNibNamed: @"NSFontPanel" owner: self];
    }

    if (![_panel setFrameUsingName: @"NSFontPanel"]) {
        [_panel center];
    }
    [_panel setFrameAutosaveName: @"NSFontPanel"];

    [_panel setPanelFont: _selectedFont isMultiple: _isMultiple];
    return _panel;
}

- (BOOL) sendAction {
    return [NSApp sendAction: _action
                          to: _target
                        from: self];
}

// YES unless set otherwise. An associated object, not an instance variable: a subclass from a dyld cache image keeps its compiled ivar layout.
static const char NSFontManagerEnabledKey;

- (BOOL) isEnabled {
    NSNumber *flag = objc_getAssociatedObject(self, &NSFontManagerEnabledKey);
    return flag == nil ? YES : [flag boolValue];
}

- (void) setEnabled: (BOOL) flag {
    objc_setAssociatedObject(self, &NSFontManagerEnabledKey, [NSNumber numberWithBool: flag],
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

- (BOOL) isMultiple {
    return _isMultiple;
}

- (NSFont *) selectedFont {
    return _selectedFont;
}

- (void) _configureMenu: (NSMenu *) menu
                forFont: (NSFont *) font
             isMultiple: (BOOL) isMultiple
{
    NSArray *items = [menu itemArray];
    int i, count = [items count];

    for (i = 0; i < count; i++) {
        NSMenuItem *item = [items objectAtIndex: i];

        if ([item hasSubmenu])
            [self _configureMenu: [item submenu]
                         forFont: font
                      isMultiple: isMultiple];
        else if (sel_isEqual([item action], @selector(addFontTrait:)) &&
                 [item target] == self) {
            unsigned tag = [item tag];
            // A mixed selection offers Bold/Italic rather than Unbold/Unitalic based on only the first run.
            NSFontTraitMask traits = isMultiple ? 0 : [self traitsOfFont: font];

            if (tag & (NSItalicFontMask | NSUnitalicFontMask)) {
                if (traits & NSItalicFontMask) {
                    [item setTag: NSUnitalicFontMask];
                    [item setTitle: NSLocalizedStringFromTableInBundle(
                                            @"Unitalic", nil,
                                            [NSBundle bundleForClass:
                                                              [NSFontManager
                                                                      class]],
                                            @"Remove the italic font trait")];
                } else {
                    [item setTag: NSItalicFontMask];
                    [item setTitle: NSLocalizedStringFromTableInBundle(
                                            @"Italic", nil,
                                            [NSBundle bundleForClass:
                                                              [NSFontManager
                                                                      class]],
                                            @"Add the italic font trait")];
                }
            }
            if (tag & (NSBoldFontMask | NSUnboldFontMask)) {
                if (traits & NSBoldFontMask) {
                    [item setTag: NSUnboldFontMask];
                    [item setTitle: NSLocalizedStringFromTableInBundle(
                                            @"Unbold", nil,
                                            [NSBundle bundleForClass:
                                                              [NSFontManager
                                                                      class]],
                                            @"Remove the bold font trait")];
                } else {
                    [item setTag: NSBoldFontMask];
                    [item setTitle: NSLocalizedStringFromTableInBundle(
                                            @"Bold", nil,
                                            [NSBundle bundleForClass:
                                                              [NSFontManager
                                                                      class]],
                                            @"Add the bold font trait")];
                }
            }
        }
    }
}

- (NSUInteger) _selectionGeneration {
    return [objc_getAssociatedObject(self, &NSFontManagerSelectionGenerationKey) unsignedIntegerValue];
}

- (void) setSelectedFont: (NSFont *) font isMultiple: (BOOL) flag {
    objc_setAssociatedObject(self, &NSFontManagerSelectionGenerationKey,
                             [NSNumber numberWithUnsignedInteger: [self _selectionGeneration] + 1],
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [_selectedFont autorelease];
    _selectedFont = [font retain];
    _isMultiple = flag;

    [[self fontPanel: NO] setPanelFont: font isMultiple: flag];
    [self _configureMenu: [NSApp mainMenu] forFont: font isMultiple: flag];
}

- (void) setSelectedAttributes: (NSDictionary *) attributes isMultiple: (BOOL) flag {
    NSFont *font = [attributes objectForKey: NSFontAttributeName];
    if (font != nil)
        [self setSelectedFont: font isMultiple: flag];
}

- (void) _udpdateSelectedFont {
    if (_selectedFont) {
        NSFont *font = [self convertFont: _selectedFont];
        if (font && font != _selectedFont) {
            [self setSelectedFont: font isMultiple: _isMultiple];
        }
    }
}

- (NSFont *) convertFont: (NSFont *) font {

    if (font == nil) {
        return nil;
    }
    switch (_currentFontAction) {

    case NSNoFontChangeAction:
        break;

    case NSViaPanelFontAction:
        font = [_panel panelConvertFont: font];
        break;

    case NSAddTraitFontAction:
        font = [self convertFont: font toHaveTrait: _currentTrait];
        break;

    case NSSizeUpFontAction:
        font = [self convertFont: font toSize: [font pointSize] + 1];
        break;

    case NSSizeDownFontAction: {
        CGFloat ps = [font pointSize];
        if (ps > 1) {
            ps -= 1;
        }
        font = [self convertFont: font toSize: ps];
    } break;

    case NSHeavierFontAction:
        font = [self convertWeight: YES ofFont: font];
        break;

    case NSLighterFontAction:
        font = [self convertWeight: NO ofFont: font];
        break;

    case NSRemoveTraitFontAction:
        font = [self convertFont: font toNotHaveTrait: _currentTrait];
        break;
    }

    return font;
}

- (NSFont *) convertFont: (NSFont *) font toSize: (CGFloat) size {
    if (size == [font pointSize])
        return font;

    return [NSFont fontWithName: [font fontName] size: size];
}

static BOOL isSystemPatternFont(NSFont *font) {
    if (font == nil)
        return NO;
    NSArray *parts = [[font fontName] componentsSeparatedByString: @":"];
    NSFont *systemFont = [NSFont systemFontOfSize: 12];
    NSString *systemFamily = [[[systemFont fontName] componentsSeparatedByString: @":"] objectAtIndex: 0];
    return [systemFamily length] > 0 && [parts count] > 0 &&
           [[parts objectAtIndex: 0] isEqualToString: systemFamily];
}

- (BOOL) _canConvertFont: (NSFont *) font
             toHaveTrait: (NSFontTraitMask) addTraits
{
    if (font == nil)
        return NO;
    NSFontFamily *family =
            [NSFontFamily fontFamilyWithTypefaceName: [font fontName]];
    NSFontTypeface *typeface = [family typefaceWithName: [font fontName]];
    if (typeface == nil && isSystemPatternFont(font)) {
        const NSFontTraitMask supportedPatternTraits =
                NSBoldFontMask | NSUnboldFontMask | NSItalicFontMask | NSUnitalicFontMask;
        BOOL conflictingWeight = (addTraits & (NSBoldFontMask | NSUnboldFontMask)) ==
                                 (NSBoldFontMask | NSUnboldFontMask);
        BOOL conflictingSlant = (addTraits & (NSItalicFontMask | NSUnitalicFontMask)) ==
                                (NSItalicFontMask | NSUnitalicFontMask);
        return !conflictingWeight && !conflictingSlant &&
               (addTraits & supportedPatternTraits) != 0 &&
               (addTraits & ~supportedPatternTraits) == 0;
    }
    NSFontTraitMask traits = [typeface traits];

    if (addTraits & NSItalicFontMask) {
        traits |= NSItalicFontMask;
    }

    if (addTraits & NSBoldFontMask) {
        traits |= NSBoldFontMask;
    }

    if (addTraits & NSUnboldFontMask) {
        traits &= ~NSBoldFontMask;
    }

    if (addTraits & NSUnitalicFontMask) {
        traits &= ~NSItalicFontMask;
    }

    NSFontTypeface *newface = [family typefaceWithTraits: traits];
    return newface != nil;
}

// A font no family lists has no typeface to look a bold or italic up in. The system font "San Francisco" is one: its name is
// resolved through fontconfig, so the variant is asked for in the name's pattern. Only the system font is converted this way:
// fontconfig matches a name it does not know with some unrelated family, which would silently change the font's look, so
// any other font without a typeface is left as it is (the caller logs the failure). A pattern name such as
// "X:style=Italic" keeps the bits that are not asked about: only its Bold/Regular words change for a weight, only Italic/Oblique
// for a slant. Properties weight= and slant= are replaced the same way; a missing one is appended.
static NSFont *convertPatternFont(NSFont *font, NSFontTraitMask add, NSFontTraitMask remove) {
    if (!isSystemPatternFont(font))
        return nil;
    NSMutableArray *parts = [NSMutableArray arrayWithArray: [[font fontName] componentsSeparatedByString: @":"]];
    BOOL bold = add & NSBoldFontMask, unbold = (add & NSUnboldFontMask) || (remove & NSBoldFontMask);
    BOOL italic = add & NSItalicFontMask, unitalic = (add & NSUnitalicFontMask) || (remove & NSItalicFontMask);
    BOOL weightDone = !(bold || unbold), slantDone = !(italic || unitalic);
    for (NSUInteger i = 1; i < [parts count]; i++) {
        NSString *part = [parts objectAtIndex: i];
        if ([part hasPrefix: @"style="]) {
            NSMutableArray *words = [NSMutableArray arrayWithArray: [[part substringFromIndex: 6] componentsSeparatedByString: @" "]];
            if (bold || unbold) {
                [words removeObject: @"Bold"];
                [words removeObject: @"Regular"];
                weightDone = YES;
            }
            if (italic || unitalic) {
                [words removeObject: @"Italic"];
                [words removeObject: @"Oblique"];
                slantDone = YES;
            }
            if (bold)
                [words insertObject: @"Bold" atIndex: 0];
            if (italic)
                [words addObject: @"Italic"];
            [words removeObject: @""];
            [parts replaceObjectAtIndex: i withObject: [@"style=" stringByAppendingString: [words count] > 0 ? [words componentsJoinedByString: @" "] : @"Regular"]];
        } else if ([part hasPrefix: @"weight="] && (bold || unbold)) {
            [parts replaceObjectAtIndex: i withObject: bold ? @"weight=bold" : @"weight=regular"];
            weightDone = YES;
        } else if ([part hasPrefix: @"slant="] && (italic || unitalic)) {
            [parts replaceObjectAtIndex: i withObject: italic ? @"slant=italic" : @"slant=roman"];
            slantDone = YES;
        }
    }
    if (!weightDone)
        [parts addObject: bold ? @"weight=bold" : @"weight=regular"];
    if (!slantDone)
        [parts addObject: italic ? @"slant=italic" : @"slant=roman"];
    return [NSFont fontWithName: [parts componentsJoinedByString: @":"] size: [font pointSize]];
}

- (NSFont *) convertFont: (NSFont *) font
             toHaveTrait: (NSFontTraitMask) addTraits
{
    if (font == nil) {
        return nil;
    }

    NSFontFamily *family =
            [NSFontFamily fontFamilyWithTypefaceName: [font fontName]];
    NSFontTypeface *typeface = [family typefaceWithName: [font fontName]];
    if (typeface == nil && isSystemPatternFont(font)) {
        NSFont *converted = convertPatternFont(font, addTraits, 0);
        if (converted != nil)
            return converted;
    }
    NSFontTraitMask traits = [typeface traits];
    NSFontTypeface *newface;

    if (addTraits & NSItalicFontMask)
        traits |= NSItalicFontMask;
    if (addTraits & NSBoldFontMask)
        traits |= NSBoldFontMask;
    if (addTraits & NSUnboldFontMask)
        traits &= ~NSBoldFontMask;
    if (addTraits & NSUnitalicFontMask)
        traits &= ~NSItalicFontMask;

    newface = [family typefaceWithTraits: traits];

    if (newface != nil) {
        return [NSFont fontWithName: [newface name] size: [font pointSize]];
    }
    NSLog(@"%s failed, %@ %d", sel_getName(_cmd), [font fontName], addTraits);
    return font;
}

- (NSFont *) convertFont: (NSFont *) font
          toNotHaveTrait: (NSFontTraitMask) trait
{
    if (font == nil) {
        return nil;
    }

    NSFontFamily *family =
            [NSFontFamily fontFamilyWithTypefaceName: [font fontName]];
    NSFontTypeface *typeface = [family typefaceWithName: [font fontName]];
    if (typeface == nil && isSystemPatternFont(font)) {
        NSFont *converted = convertPatternFont(font, 0, trait);
        if (converted != nil)
            return converted;
    }
    NSFontTraitMask traits = [typeface traits];
    traits &= ~trait; // remove the traits
    NSFontTypeface *newface;

    newface = [family typefaceWithTraits: traits];

    if (newface != nil) {
        return [NSFont fontWithName: [newface name] size: [font pointSize]];
    }
    NSLog(@"%s failed, %@ %d", sel_getName(_cmd), [font fontName], trait);
    return font;
}

- (NSFont *) convertFont: (NSFont *) font toFace: (NSString *) typeface {
    if (font == nil) {
        return nil;
    }

    NSFont *convertedFont = [NSFont fontWithName: typeface
                                            size: [font pointSize]];
    if (convertedFont) {
        return convertedFont;
    }

    // Return the original font if the conversion fails - same as Apple
    return font;
}

- (NSFont *) convertFont: (NSFont *) font toFamily: (NSString *) family {
    if (font == nil) {
        return nil;
    }

    // Get the current traits so we try and match them...
    NSFontFamily *fontFamily =
            [NSFontFamily fontFamilyWithName: [font familyName]];
    NSFontTypeface *typeface = [fontFamily typefaceWithName: [font fontName]];
    NSFontTraitMask traits = [typeface traits];
    return [self fontWithFamily: family
                         traits: traits
                         weight: 5
                           size: [font pointSize]];
}

- (NSFont *) convertWeight: (BOOL) heavierNotLighter ofFont: (NSFont *) font {
    if (font == nil) {
        return nil;
    }

    NSLog(@"convertWeight: %d ofFont: %@ ignored", heavierNotLighter, font);
    return font;
}

- (NSDictionary *) convertAttributes: (NSDictionary *) attributes {
    NSUnimplementedMethod();
    return nil;
}

- (void) _sendActionAndUpdateSelectedFont {
    NSUInteger gen = [self _selectionGeneration];
    [self sendAction];
    if ([self _selectionGeneration] == gen)
        [self _udpdateSelectedFont];
}

- (void) addFontTrait: sender {
    _currentTrait = [sender tag];
    _currentFontAction = NSAddTraitFontAction;

    [self _sendActionAndUpdateSelectedFont];
}

- (void) modifyFont: sender {
    _currentFontAction = [sender tag];

    [self _sendActionAndUpdateSelectedFont];
}

- (void) modifyFontViaPanel: sender {
    _currentFontAction = NSViaPanelFontAction;

    [self _sendActionAndUpdateSelectedFont];
}

- (void) removeFontTrait: sender {
    _currentTrait = [sender tag];
    _currentFontAction = NSRemoveTraitFontAction;

    [self _sendActionAndUpdateSelectedFont];
}

- (void) orderFrontFontPanel: sender {
    [[NSFontPanel sharedFontPanel] orderFront: sender];
}

- (void) orderFrontStylesPanel: sender {
    NSUnimplementedMethod();
}

#pragma mark -
#pragma mark Font Menu Support

- (BOOL) validateMenuItem: (NSMenuItem *) item {
    // GUESS (the documentation says only that enabled controls the font panel and menu): a disabled font manager invalidates its menu items.
    BOOL valid = [self isEnabled];
    SEL action = [item action];
    if (action == @selector(addFontTrait:)) {
        NSInteger tag = [item tag];
        valid = valid && [self _canConvertFont: [self selectedFont] toHaveTrait: tag];
    }
    return valid;
}

@end
