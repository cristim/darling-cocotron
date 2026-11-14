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

// GUESS (not in the public documentation, not observed on a Mac): a new NSPDFInfo has no URL, a visible file extension,
// no tag names, portrait orientation, the shared print info's paper size, and an empty attributes dictionary. A copy
// copies the attributes dictionary. The GNUstep implementation (LGPL) differs on one default: it hides the extension.

#import <AppKit/NSPDFInfo.h>

@implementation NSPDFInfo {
    NSURL *_URL;
    BOOL _fileExtensionHidden;
    NSArray *_tagNames;
    NSPrintingOrientation _orientation;
    NSSize _paperSize;
    NSMutableDictionary *_attributes;
}

- (instancetype) init {
    if ((self = [super init])) {
        _tagNames = [NSArray new];
        _attributes = [NSMutableDictionary new];
        _paperSize = [[NSPrintInfo sharedPrintInfo] paperSize];
    }
    return self;
}

- (void) dealloc {
    [_URL release];
    [_tagNames release];
    [_attributes release];
    [super dealloc];
}

- (NSURL *) URL {
    return _URL;
}

- (void) setURL: (NSURL *) URL {
    URL = [URL copy];
    [_URL release];
    _URL = URL;
}

- (BOOL) isFileExtensionHidden {
    return _fileExtensionHidden;
}

- (void) setFileExtensionHidden: (BOOL) hidden {
    _fileExtensionHidden = hidden;
}

- (NSArray *) tagNames {
    return _tagNames;
}

- (void) setTagNames: (NSArray *) tagNames {
    tagNames = [(tagNames ? tagNames : @[]) copy];
    [_tagNames release];
    _tagNames = tagNames;
}

- (NSPrintingOrientation) orientation {
    return _orientation;
}

- (void) setOrientation: (NSPrintingOrientation) orientation {
    _orientation = orientation;
}

- (NSSize) paperSize {
    return _paperSize;
}

- (void) setPaperSize: (NSSize) size {
    _paperSize = size;
}

- (NSMutableDictionary *) attributes {
    return _attributes;
}

- (id) copyWithZone: (NSZone *) zone {
    NSPDFInfo *copy = [[[self class] allocWithZone: zone] init];
    copy.URL = _URL;
    copy.fileExtensionHidden = _fileExtensionHidden;
    copy.tagNames = _tagNames;
    copy.orientation = _orientation;
    copy.paperSize = _paperSize;
    [copy->_attributes addEntriesFromDictionary: _attributes];
    return copy;
}

- (void) encodeWithCoder: (NSCoder *) coder {
    [coder encodeObject: _URL forKey: @"URL"];
    [coder encodeBool: _fileExtensionHidden forKey: @"fileExtensionHidden"];
    [coder encodeObject: _tagNames forKey: @"tagNames"];
    [coder encodeInteger: _orientation forKey: @"orientation"];
    [coder encodeSize: _paperSize forKey: @"paperSize"];
    [coder encodeObject: _attributes forKey: @"attributes"];
}

- (instancetype) initWithCoder: (NSCoder *) coder {
    if ((self = [self init])) {
        self.URL = [coder decodeObjectForKey: @"URL"];
        self.fileExtensionHidden = [coder decodeBoolForKey: @"fileExtensionHidden"];
        self.tagNames = [coder decodeObjectForKey: @"tagNames"];
        self.orientation = (NSPrintingOrientation) [coder decodeIntegerForKey: @"orientation"];
        self.paperSize = [coder decodeSizeForKey: @"paperSize"];
        [_attributes addEntriesFromDictionary: [coder decodeObjectForKey: @"attributes"]];
    }
    return self;
}

@end
