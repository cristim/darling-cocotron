#import <CoreText/CTFontDescriptor.h>
#import <CoreText/CTFont.h>
#import "KTCoreTextInternal.h"
#import <Foundation/NSDictionary.h>
#import <Foundation/NSException.h>
#import <Foundation/NSArray.h>
#import <Foundation/NSValue.h>
#import <Foundation/NSSet.h>
#import <Foundation/NSString.h>
#import <Foundation/NSObjCRuntime.h>
#include <CoreFoundation/CFRuntime.h>
#import <objc/runtime.h>
#include <dlfcn.h>
#include <stdlib.h>
#include <string.h>
#include <pthread.h>

#include <stdio.h>

const CFStringRef kCTFontURLAttribute = CFSTR("NSCTFontFileURLAttribute");
const CFStringRef kCTFontNameAttribute = CFSTR("NSFontNameAttribute");
const CFStringRef kCTFontDisplayNameAttribute = CFSTR("NSFontVisibleNameAttribute");
const CFStringRef kCTFontFamilyNameAttribute = CFSTR("NSFontFamilyAttribute");
const CFStringRef kCTFontStyleNameAttribute = CFSTR("NSFontFaceAttribute");
const CFStringRef kCTFontPostScriptNameAttribute = CFSTR("NSFontPostScriptNameAttribute");
const CFStringRef kCTFontTraitsAttribute = CFSTR("NSCTFontTraitsAttribute");
const CFStringRef kCTFontVariationAttribute = CFSTR("NSCTFontVariationAttribute");
const CFStringRef kCTFontVariationAxesAttribute = CFSTR("NSCTFontVariationAxesAttribute");
const CFStringRef kCTFontSizeAttribute = CFSTR("NSFontSizeAttribute");
const CFStringRef kCTFontMatrixAttribute = CFSTR("NSCTFontMatrixAttribute");
const CFStringRef kCTFontCascadeListAttribute = CFSTR("NSCTFontCascadeListAttribute");
const CFStringRef kCTFontCharacterSetAttribute = CFSTR("NSCTFontCharacterSetAttribute");
const CFStringRef kCTFontLanguagesAttribute = CFSTR("NSCTFontLanguagesAttribute");
const CFStringRef kCTFontBaselineAdjustAttribute = CFSTR("NSCTFontBaselineAdjustAttribute");
const CFStringRef kCTFontMacintoshEncodingsAttribute = CFSTR("NSCTFontMacintoshEncodingsAttribute");
const CFStringRef kCTFontFeaturesAttribute = CFSTR("NSCTFontFeaturesAttribute");
const CFStringRef kCTFontFeatureSettingsAttribute = CFSTR("NSCTFontFeatureSettingsAttribute");
const CFStringRef kCTFontFixedAdvanceAttribute = CFSTR("NSCTFontFixedAdvanceAttribute");
const CFStringRef kCTFontOrientationAttribute = CFSTR("NSCTFontOrientationAttribute");
const CFStringRef kCTFontEnabledAttribute = CFSTR("NSCTFontEnabledAttribute");
const CFStringRef kCTFontFormatAttribute = CFSTR("NSCTFontFormatAttribute");
const CFStringRef kCTFontRegistrationScopeAttribute = CFSTR("NSCTFontRegistrationScopeAttribute");
const CFStringRef kCTFontPriorityAttribute = CFSTR("NSCTFontPriorityAttribute");
const CFStringRef kCTFontDescriptorLanguageAttribute = CFSTR("CocotronFontDescriptorLanguageAttribute");

// A descriptor is a CF object that holds its attributes. Where a class named NSCTFontDescriptor exists (the shared
// cache's UIFoundation defines one, toll-free bridged to CTFontDescriptor), descriptors are made instances of it, so
// that class's methods, which call the functions below with self, find the attributes in the object. Without such a
// class they keep CF's own class. The class is looked up, never assumed.
//
// A class registered with _CTFontDescriptorSetConcreteClass takes precedence over both: every descriptor made after the
// registration is an instance of it and keeps its attributes in the instance, the way fonts are NSFont instances. The
// stand-in UIFoundation registers its NSFontDescriptor, so that a CTFontDescriptorRef that cache code casts to
// NSFontDescriptor answers that class's methods instead of stopping on an unrecognized selector in __NSCFType.
// GUESS (not in the public documentation; needs a real-Mac probe of class(CTFontDescriptorRef) and of
// isKindOfClass: NSFontDescriptor): that a CTFontDescriptorRef is an NSFontDescriptor. The public NSFontDescriptor
// documentation says nothing about bridging to CTFontDescriptorRef, and says that the class does not support subclassing.
struct __CTFontDescriptor {
    CFRuntimeBase base;
    CFDictionaryRef attributes;
};

static void finalizeDescriptor(CFTypeRef value)
{
    CFRelease(((struct __CTFontDescriptor *)value)->attributes);
}

static Boolean equalDescriptors(CFTypeRef a, CFTypeRef b)
{
    return CFEqual(((struct __CTFontDescriptor *)a)->attributes, ((struct __CTFontDescriptor *)b)->attributes);
}

static CFHashCode hashDescriptor(CFTypeRef value)
{
    return CFHash(((struct __CTFontDescriptor *)value)->attributes);
}

static const CFRuntimeClass descriptorClass = {
    0, "CTFontDescriptor", NULL, NULL, finalizeDescriptor, equalDescriptors, hashDescriptor, NULL, NULL,
};
static CFTypeID descriptorType;
static pthread_once_t descriptorTypeOnce = PTHREAD_ONCE_INIT;

static void registerDescriptorType(void)
{
    descriptorType = _CFRuntimeRegisterClass(&descriptorClass);
}

CFTypeID CTFontDescriptorGetTypeID(void)
{
    pthread_once(&descriptorTypeOnce, registerDescriptorType);
    return descriptorType;
}

// Set once, never cleared: a descriptor of a registered class must not outlive the knowledge that it is one.
static Class concreteDescriptorClass;
static pthread_mutex_t concreteDescriptorClassLock = PTHREAD_MUTEX_INITIALIZER;

static Class registeredDescriptorClass(void)
{
    pthread_mutex_lock(&concreteDescriptorClassLock);
    Class registered = concreteDescriptorClass;
    pthread_mutex_unlock(&concreteDescriptorClassLock);
    return registered;
}

// Descriptors made before the registration stay plain CF objects, and CoreText reads both kinds, so registering late
// is not an error. A second, different class is: descriptors must never be of two registered classes.
void _CTFontDescriptorSetConcreteClass(Class newClass)
{
    if (newClass == Nil)
        [NSException raise:NSInvalidArgumentException format:@"_CTFontDescriptorSetConcreteClass(Nil)"];
    pthread_mutex_lock(&concreteDescriptorClassLock);
    Class existing = concreteDescriptorClass;
    if (existing == Nil)
        concreteDescriptorClass = newClass;
    pthread_mutex_unlock(&concreteDescriptorClassLock);
    if (existing != Nil && existing != newClass)
        [NSException raise:NSInternalInconsistencyException
                    format:@"_CTFontDescriptorSetConcreteClass(%@): CoreText already creates %@ descriptors", newClass, existing];
}

// The class CF gave the plain descriptors made by CTFontDescriptorCreateWithAttributes (CF's own, or the cache's bridge
// class). Only an object of exactly this class and of the descriptor CF type has the struct layout: the class alone is
// not enough, CF's own class is shared by every CF type it does not bridge. Whatever type id an object answers, an
// NSFontDescriptor answers the descriptor type id through -_cfTypeID, also while no class is registered or when it is a
// subclass, and its second word is an instance variable, not this struct's attributes.
static Class plainDescriptorClass;

static bool isPlainDescriptor(CFTypeRef object)
{
    pthread_mutex_lock(&concreteDescriptorClassLock);
    Class plain = plainDescriptorClass;
    pthread_mutex_unlock(&concreteDescriptorClassLock);
    return plain != Nil && object_getClass((id)object) == plain && CFGetTypeID(object) == CTFontDescriptorGetTypeID();
}

static pthread_once_t bridgeOnce = PTHREAD_ONCE_INIT;

// Whether a class is defined by an image of the dyld shared cache. A class of that name from anywhere else, such as a
// stand-in framework on disk, does not stand for the cache's bridged type, whatever it answers. The environment
// variable lets a test register its own class, since a test process has no shared cache.
static BOOL classIsFromSharedCache(Class cls)
{
    if (getenv("KT_CORETEXT_BRIDGE_ANY_IMAGE") != NULL)
        return YES;
    size_t length = 0;
    const void *(*cacheRange)(size_t *) = (const void *(*)(size_t *))dlsym(RTLD_DEFAULT, "_dyld_get_shared_cache_range");
    const char *base = cacheRange != NULL ? cacheRange(&length) : NULL;
    uintptr_t address = (uintptr_t)cls & 0x00007fffffffffffUL;
    return base != NULL && address >= (uintptr_t)base && address - (uintptr_t)base < length;
}

// Tells CF that objects of a CF type are instances of the class of that name, as CF does for its own bridged types:
// CF then gives every new object of the type that class as its isa and keeps handling retain, release, equality and
// hash itself. Returns false, quietly, when no class has that name, and false, reporting it, when the class is not the
// shared cache's or CoreFoundation has no registration function.
bool KTCoreTextBridgeType(CFTypeID type, const char *className)
{
    Class cls = objc_getClass(className);
    if (cls == Nil)
        return false;
    if (!classIsFromSharedCache(cls)) {
        NSLog(@"CoreText: class %s is not defined by the shared cache, so it does not stand for the CF type; those objects stay plain CF objects", className);
        return false;
    }
    void (*registerClass)(CFTypeID, const char *) = (void (*)(CFTypeID, const char *))dlsym(RTLD_DEFAULT, "_CFRuntimeBridgeClasses");
    if (registerClass == NULL) {
        NSLog(@"CoreText: class %s exists but CoreFoundation cannot bridge a type to it; those objects stay plain CF objects", className);
        return false;
    }
    registerClass(type, className);
    return true;
}

static void bridgeDescriptorClass(void)
{
    KTCoreTextBridgeType(CTFontDescriptorGetTypeID(), "NSCTFontDescriptor");
}

bool KTCoreTextIsDescriptor(CFTypeRef object)
{
    return object != NULL && CFGetTypeID(object) == CTFontDescriptorGetTypeID();
}

// The class that the shared cache's UIFoundation defines for descriptors toll-free bridged to CF.
static BOOL isCacheDescriptorClass(id object)
{
    for (Class c = object_getClass(object); c != Nil; c = class_getSuperclass(c))
        if (strcmp(class_getName(c), "NSCTFontDescriptor") == 0)
            return YES;
    return NO;
}

// A descriptor made here holds its attributes. A dictionary, or another object that answers -fontAttributes, such as
// Cocotron's NSFontDescriptor, which an app may cast to a CTFontDescriptorRef, is read as they are. An instance of
// the cache's bridge class that this CoreText did not make, which another CoreText made, and any other object stop
// here by class name: the cache's methods call back into these functions with self, so asking one for attributes
// would recurse without end, and an empty answer would hide the cause.
CFDictionaryRef KTCoreTextDescriptorAttributesFrom(CTFontDescriptorRef descriptor, const char *function)
{
    if (descriptor == NULL)
        return NULL;
    id object = (id)descriptor;
    // Only what this file made has the struct; anything else that answers the descriptor type id (an NSFontDescriptor)
    // is read through -fontAttributes below, never from the struct's offset.
    if (isPlainDescriptor(descriptor))
        return ((struct __CTFontDescriptor *)descriptor)->attributes;

    if ([object isKindOfClass:[NSDictionary class]])
        return (CFDictionaryRef)object;
    if (!isCacheDescriptorClass(object) && [object respondsToSelector:@selector(fontAttributes)]) {
        id attributes = [object fontAttributes];
        if ([attributes isKindOfClass:[NSDictionary class]])
            return (CFDictionaryRef)attributes;
    }
    fprintf(stderr, "CoreText: %s was given a font descriptor of class %s that cannot be read here (%s)\n", function,
            object_getClassName(object), isCacheDescriptorClass(object) ? "made by another CoreText" : "not a descriptor");
    abort();
}

CTFontDescriptorRef CTFontDescriptorCreateWithAttributes(CFDictionaryRef attributes)
{
    CFDictionaryRef snapshot = attributes != NULL
            ? CFDictionaryCreateCopy(kCFAllocatorDefault, attributes)
            : CFDictionaryCreate(kCFAllocatorDefault, NULL, NULL, 0, &kCFTypeDictionaryKeyCallBacks,
                                 &kCFTypeDictionaryValueCallBacks);
    Class concrete = registeredDescriptorClass();
    if (concrete != Nil) {
        CTFontDescriptorRef made = (CTFontDescriptorRef)[[concrete alloc] initWithFontAttributes:(NSDictionary *)snapshot];
        CFRelease(snapshot);
        return made;
    }
    pthread_once(&bridgeOnce, bridgeDescriptorClass);
    struct __CTFontDescriptor *descriptor = (struct __CTFontDescriptor *)_CFRuntimeCreateInstance(
            kCFAllocatorDefault, CTFontDescriptorGetTypeID(), sizeof(*descriptor) - sizeof(CFRuntimeBase), NULL);
    if (descriptor == NULL) {
        CFRelease(snapshot);
        return NULL;
    }
    descriptor->attributes = snapshot;
    pthread_mutex_lock(&concreteDescriptorClassLock);
    if (plainDescriptorClass == Nil)
        plainDescriptorClass = object_getClass((id)descriptor);
    pthread_mutex_unlock(&concreteDescriptorClassLock);
    return descriptor;
}

// GUESS (rung 6): no public header or documentation gives the signature of CTFontDescriptorCreateWithAttributesAndOptions. The
// name says it is CTFontDescriptorCreateWithAttributes plus an options word, which is what this assumes; the options are not
// interpreted because nothing is known about them, and a caller that passes none or something else gets the same descriptor.
CTFontDescriptorRef CTFontDescriptorCreateWithAttributesAndOptions(CFDictionaryRef attributes, CFOptionFlags options)
{
    return CTFontDescriptorCreateWithAttributes(attributes);
}

CTFontDescriptorRef CTFontDescriptorCreateWithNameAndSize(CFStringRef name, CGFloat size)
{
    NSMutableDictionary *attributes = [NSMutableDictionary dictionary];
    if (name) {
        attributes[(id)kCTFontNameAttribute] = (id)name;
    }
    if (size > 0.0) {
        attributes[(id)kCTFontSizeAttribute] = [NSNumber numberWithDouble:(double)size];
    }
    return CTFontDescriptorCreateWithAttributes((CFDictionaryRef)attributes);
}

CFDictionaryRef CTFontDescriptorCopyAttributes(CTFontDescriptorRef descriptor)
{
    if (!descriptor) return NULL;
    return (CFDictionaryRef)[(id)KTCoreTextDescriptorAttributes(descriptor) copy];
}

CFTypeRef CTFontDescriptorCopyAttribute(CTFontDescriptorRef descriptor, CFStringRef attribute)
{
    if (!descriptor || !attribute) return nil;
    id val = [(NSDictionary *)KTCoreTextDescriptorAttributes(descriptor) objectForKey:(id)attribute];
    return (CFTypeRef)[val retain];
}

// Only this CoreText's own fonts exist, in no localization but the one the attribute holds, so the language is
// reported as unknown (documented as NULL when the attribute is not localized).
CFTypeRef CTFontDescriptorCopyLocalizedAttribute(CTFontDescriptorRef descriptor, CFStringRef attribute, CFStringRef *language)
{
    if (language != NULL)
        *language = NULL;
    return CTFontDescriptorCopyAttribute(descriptor, attribute);
}

CFArrayRef CTFontDescriptorCreateMatchingFontDescriptorsWithOptions(CTFontDescriptorRef descriptor, CFSetRef mandatoryAttributes, CFDictionaryRef options)
{
    return CTFontDescriptorCreateMatchingFontDescriptors(descriptor, mandatoryAttributes);
}

// The one font this CoreText can match a descriptor to is the one it makes for it. The match carries what the
// descriptor lacks of that font's names (family, PostScript, display), as CoreText's matches do; what the descriptor
// already says is kept. Callers such as the cache's NSCTFont ask a matched descriptor for its family name.
static CTFontDescriptorRef matchedDescriptor(CTFontDescriptorRef descriptor)
{
    CTFontRef font = CTFontCreateWithFontDescriptor(descriptor, 0, NULL);
    if (font == NULL)
        return (CTFontDescriptorRef)CFRetain(descriptor);
    CFMutableDictionaryRef attributes = CFDictionaryCreateMutableCopy(kCFAllocatorDefault, 0, KTCoreTextDescriptorAttributes(descriptor));
    CFStringRef values[] = {CTFontCopyFamilyName(font), CTFontCopyPostScriptName(font), CTFontCopyDisplayName(font)};
    CFStringRef keys[] = {kCTFontFamilyNameAttribute, kCTFontPostScriptNameAttribute, kCTFontDisplayNameAttribute};
    for (int i = 0; i < 3; i++) {
        if (values[i] != NULL) {
            if (!CFDictionaryContainsKey(attributes, keys[i]))
                CFDictionarySetValue(attributes, keys[i], values[i]);
            CFRelease(values[i]);
        }
    }
    CTFontDescriptorRef matched = CTFontDescriptorCreateWithAttributes(attributes);
    CFRelease(attributes);
    CFRelease(font);
    return matched;
}

CFArrayRef CTFontDescriptorCreateMatchingFontDescriptors(CTFontDescriptorRef descriptor, CFSetRef mandatoryAttributes)
{
    if (!descriptor) return CFArrayCreate(kCFAllocatorDefault, NULL, 0, &kCFTypeArrayCallBacks);
    CTFontDescriptorRef matched = matchedDescriptor(descriptor);
    CFArrayRef result = CFArrayCreate(kCFAllocatorDefault, (const void **)&matched, 1, &kCFTypeArrayCallBacks);
    CFRelease(matched);
    return result;
}

CTFontDescriptorRef CTFontDescriptorCreateMatchingFontDescriptor(CTFontDescriptorRef descriptor, CFSetRef mandatoryAttributes)
{
    if (!descriptor) return NULL;
    return matchedDescriptor(descriptor);
}

CTFontDescriptorRef CTFontDescriptorCreateCopyWithAttributes(CTFontDescriptorRef descriptor, CFDictionaryRef attributes)
{
    if (!descriptor) return CTFontDescriptorCreateWithAttributes(attributes);
    NSMutableDictionary *dict = [(NSDictionary *)KTCoreTextDescriptorAttributes(descriptor) mutableCopy];
    if (attributes) {
        [dict addEntriesFromDictionary:(NSDictionary *)attributes];
    }
    CTFontDescriptorRef result = CTFontDescriptorCreateWithAttributes((CFDictionaryRef)dict);
    [dict release];
    return result;
}

CTFontSymbolicTraits CTFontDescriptorGetSymbolicTraits(CTFontDescriptorRef descriptor)
{
    if (!descriptor) return 0;
    NSDictionary *traits = [(NSDictionary *)KTCoreTextDescriptorAttributes(descriptor) objectForKey:(id)kCTFontTraitsAttribute];
    NSNumber *symbolic = [traits objectForKey:(id)kCTFontSymbolicTrait];
    return symbolic ? (CTFontSymbolicTraits)[symbolic unsignedIntValue] : 0;
}

CTFontDescriptorRef CTFontDescriptorCreateCopyWithSymbolicTraits(CTFontDescriptorRef descriptor,
                                                                  CTFontSymbolicTraits value,
                                                                  CTFontSymbolicTraits mask)
{
    if (!descriptor) return NULL;

    NSDictionary *oldTraits = [(NSDictionary *)KTCoreTextDescriptorAttributes(descriptor) objectForKey:(id)kCTFontTraitsAttribute];
    NSMutableDictionary *traits = oldTraits ? [oldTraits mutableCopy] : [[NSMutableDictionary alloc] init];
    CTFontSymbolicTraits oldValue = CTFontDescriptorGetSymbolicTraits(descriptor);
    CTFontSymbolicTraits newValue = (oldValue & ~mask) | (value & mask);
    [traits setObject:[NSNumber numberWithUnsignedInt:newValue] forKey:(id)kCTFontSymbolicTrait];

    NSDictionary *changes = [NSDictionary dictionaryWithObject:traits forKey:(id)kCTFontTraitsAttribute];
    CTFontDescriptorRef result = CTFontDescriptorCreateCopyWithAttributes(descriptor, (CFDictionaryRef)changes);
    [traits release];
    return result;
}

CTFontDescriptorRef CTFontDescriptorCreateCopyWithFeature(CTFontDescriptorRef descriptor,
                                                          CFNumberRef featureTypeIdentifier,
                                                          CFNumberRef featureSelectorIdentifier)
{
    if (!descriptor || !featureTypeIdentifier || !featureSelectorIdentifier) return NULL;

    NSArray *oldSettings = [(NSDictionary *)KTCoreTextDescriptorAttributes(descriptor) objectForKey:(id)kCTFontFeatureSettingsAttribute];
    NSMutableArray *settings = [[NSMutableArray alloc] init];
    for (NSDictionary *setting in oldSettings) {
        NSNumber *type = [setting objectForKey:(id)kCTFontFeatureTypeIdentifierKey];
        if (![type isEqual:(id)featureTypeIdentifier]) {
            [settings addObject:setting];
        }
    }
    NSDictionary *newSetting = [NSDictionary dictionaryWithObjectsAndKeys:
        (id)featureTypeIdentifier, (id)kCTFontFeatureTypeIdentifierKey,
        (id)featureSelectorIdentifier, (id)kCTFontFeatureSelectorIdentifierKey,
        nil];
    [settings addObject:newSetting];

    NSDictionary *changes = [NSDictionary dictionaryWithObject:settings forKey:(id)kCTFontFeatureSettingsAttribute];
    CTFontDescriptorRef result = CTFontDescriptorCreateCopyWithAttributes(descriptor, (CFDictionaryRef)changes);
    [settings release];
    return result;
}

CTFontDescriptorRef CTFontDescriptorCreateCopyWithVariation(CTFontDescriptorRef descriptor,
                                                            CFNumberRef variationIdentifier,
                                                            CGFloat variationValue)
{
    if (!descriptor || !variationIdentifier) return NULL;

    NSDictionary *oldVariations = [(NSDictionary *)KTCoreTextDescriptorAttributes(descriptor) objectForKey:(id)kCTFontVariationAttribute];
    NSMutableDictionary *variations = oldVariations ? [oldVariations mutableCopy] : [[NSMutableDictionary alloc] init];
    [variations setObject:[NSNumber numberWithDouble:variationValue] forKey:(id)variationIdentifier];

    NSDictionary *changes = [NSDictionary dictionaryWithObject:variations forKey:(id)kCTFontVariationAttribute];
    CTFontDescriptorRef result = CTFontDescriptorCreateCopyWithAttributes(descriptor, (CFDictionaryRef)changes);
    [variations release];
    return result;
}

// The descriptor of the UI font of a type: the font CTFontCreateUIFontForLanguage makes for it, described
// by its PostScript name and size. NULL, like that function, for a type it has no font for.
CTFontDescriptorRef CTFontDescriptorCreateForUIType(CTFontUIFontType uiType, CGFloat size, CFStringRef language)
{
    CTFontRef font = CTFontCreateUIFontForLanguage(uiType, size, language);
    if (font == NULL) {
        return NULL;
    }
    CFStringRef name = CTFontCopyPostScriptName(font);
    CTFontDescriptorRef descriptor = CTFontDescriptorCreateWithNameAndSize(name, CTFontGetSize(font));
    if (name != NULL) {
        CFRelease(name);
    }
    CFRelease(font);
    return descriptor;
}
// Questions that the cache's NSCTFont asks of the descriptor of a font. A descriptor made here describes no system UI
// font, no Apple font and no PostScript name alias, and is valid when it is a descriptor of this CoreText; the answers
// follow the font predicates in CTFont.m. Signatures are a GUESS from the names (a descriptor in, a boolean out).
bool CTFontDescriptorIsSystemUIFont(CTFontDescriptorRef descriptor) { return false; }
bool CTFontDescriptorIsAppleFont(CTFontDescriptorRef descriptor) { return false; }
bool CTFontDescriptorHasPostScriptNameAlias(CTFontDescriptorRef descriptor) { return false; }
bool CTFontDescriptorIsValid(CTFontDescriptorRef descriptor) { return KTCoreTextIsDescriptor(descriptor); }

// GUESS (rung 6): no public header or documentation gives the signature of CTFontDescriptorCopyNameForSystemFontOfWeight, and
// none is installed. The name says: copy the name of the system font for a weight. Cocotron has one system font whatever the
// weight (CTFontCreateUIFontForLanguage and +[NSFont systemFontOfSize:] name it "San Francisco"; bold is a trait applied
// afterwards), so that name is the answer for every weight, as a new CFString. Nothing is read from the argument and nothing
// is written through it, so a wrong argument or result type cannot corrupt memory. Tried first: NULL, which makes the cache's
// +[NSFont systemFontOfSize:weight:] stop with a silent SIGTRAP instead of the named abort.
CFStringRef CTFontDescriptorCopyNameForSystemFontOfWeight(CGFloat weight)
{
    return CFStringCreateCopy(kCFAllocatorDefault, CFSTR("San Francisco"));
}

// Ported from upstream darling-cocotron commit 8b2ac25ef (CoreText SwiftUI SPIs), which this base predates; adapted to
// this base's helpers (CTFontCopyTraits instead of fontTraits, no ktFont). Upstream's comments and tests are kept in
// spirit: the values are placeholders, NEEDS-REAL-MAC for each. Test: tests/coretext-swiftui-font-spis.m

CGFloat CTFontDescriptorGetWeight(CTFontDescriptorRef descriptor)
{
    if (descriptor == NULL)
        return 0.0;
    CGFloat weight = 0.0;
    BOOL found = NO;
    CFDictionaryRef traits = CTFontDescriptorCopyAttribute(descriptor, kCTFontTraitsAttribute);
    if (traits != NULL && CFGetTypeID(traits) == CFDictionaryGetTypeID()) {
        CFNumberRef value = CFDictionaryGetValue(traits, kCTFontWeightTrait);
        if (value != NULL && CFGetTypeID(value) == CFNumberGetTypeID())
            found = CFNumberGetValue(value, kCFNumberCGFloatType, &weight);
    }
    if (traits != NULL)
        CFRelease(traits);
    return found ? weight : 0.0; /* kCTFontWeightRegular; upstream also maps bold to kCTFontWeightBold, NEEDS-REAL-MAC */
}
