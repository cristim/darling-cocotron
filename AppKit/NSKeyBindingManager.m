/*
 This file is part of Darling.

 Copyright (C) 2019 Lubos Dolezel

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

#import <AppKit/NSKeyBindingManager.h>
#import <Foundation/NSDictionary.h>
#import <Foundation/NSArray.h>
#import <objc/runtime.h>

static char keyBindingDictionaryKey;

@implementation NSKeyBindingManager

+ (NSKeyBindingManager *) sharedKeyBindingManager {
    static NSKeyBindingManager *shared = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        shared = [[self alloc] init];
    });
    return shared;
}

+ (void) interpretKeyEvents: (NSArray *) eventArray sender: (id) sender {
    [[self sharedKeyBindingManager] interpretKeyEvents: eventArray forClient: sender];
}

- (NSDictionary *) dictionary {
    NSDictionary *dict = objc_getAssociatedObject(self, &keyBindingDictionaryKey);
    return dict ?: [NSDictionary dictionary];
}

- (void) setDictionary: (NSDictionary *) dictionary {
    objc_setAssociatedObject(self, &keyBindingDictionaryKey,
                             dictionary != nil ? [[dictionary copy] autorelease] : nil,
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

- (void) interpretKeyEvents: (NSArray *) eventArray forClient: (id) client {
}

- (BOOL) interpretEventAsCommand: (id) event forClient: (id) client {
    return NO;
}

- (void) flushQuote {
}

@end
