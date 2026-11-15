/* Copyright (c) 2006-2008 Christopher J. W. Lloyd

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
#import <CoreGraphics/CoreGraphics.h>
#import <CoreText/CTFont.h>
#import <CoreText/CoreTextExport.h>
#import <Foundation/NSString.h>

enum { CGNullGlyph = 0x0 };

// A CTFontRef is any object that answers -cgFont and -pointSize; the CTFont
// functions derive everything else from those two. KTFont is CoreText's own
// such class, used when no other class is registered.
@interface KTFont : NSObject {
    CGFontRef _font;
    CGFloat _size;
}

- initWithFont: (CGFontRef) font size: (CGFloat) size;

- (CFStringRef) copyName;
- (CGFontRef) cgFont;
- (CGFloat) pointSize;

@end

// Makes CoreText create every font as an instance of fontClass, which must
// answer -initWithFont:size:, -cgFont and -pointSize. AppKit registers NSFont
// from +load. Raises if CoreText has already created a font, or if another
// class is already registered: fonts must never be of two classes.
CORETEXT_EXPORT void _CTFontSetConcreteClass(Class fontClass);

// Makes CoreText create every font descriptor made from now on as an instance of descriptorClass, which must answer
// -initWithFontAttributes:, -fontAttributes, -isEqual:, -hash and -_cfTypeID (CTFontDescriptorGetTypeID()). The stand-in
// UIFoundation registers NSFontDescriptor from +load. Descriptors made earlier stay plain CF objects, which CoreText
// reads as well, so registering late is not an error; registering a second, different class raises.
CORETEXT_EXPORT void _CTFontDescriptorSetConcreteClass(Class descriptorClass);

// The style name of a font with these symbolic traits (kCTFontTrait* bits): "Regular", "Bold", "Italic" or "Bold Italic". This
// CoreText reads no style name from a font file, so a font is named by its traits. A constant string, not to be released.
// GUESS (not in the public documentation): the names.
CORETEXT_EXPORT CFStringRef KTFontStyleNameForTraits(uint32_t traits);
