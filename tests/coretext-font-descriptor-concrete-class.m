// Links CoreText without AppKit. _CTFontDescriptorSetConcreteClass makes CoreText create every descriptor from then on
// as an instance of the registered class, the way _CTFontSetConcreteClass does for fonts. A descriptor made before
// the registration stays a plain CF object and is still read. A second, different class raises.
//
// GUESS: that a CTFontDescriptorRef is an NSFontDescriptor is not in the public documentation (needs a real-Mac probe of
// class(CTFontDescriptorRef) and isKindOfClass: NSFontDescriptor); this test pins what this CoreText does, not Apple's.
#import <CoreText/CoreText.h>
#import <CoreText/KTFont.h>
#import <Foundation/Foundation.h>
#include <stdlib.h>
#include <sys/wait.h>
#include <unistd.h>

static void expect(BOOL condition, NSString *message)
{
    if (!condition)
    {
        NSLog(@"FAIL: %@", message);
        exit(1);
    }
}

extern bool CTFontDescriptorIsValid(CTFontDescriptorRef descriptor);

// Stands for NSFontDescriptor. _decoy sits where a plain CF descriptor keeps its attributes (the third word), so a
// CoreText that reads an instance as a plain descriptor gets the wrong name instead of crashing.
@interface ConcreteDescriptor : NSObject
{
    NSDictionary *_attributes;
    NSDictionary *_decoy;
}
@end

@implementation ConcreteDescriptor
- (id)initWithFontAttributes:(NSDictionary *)attributes
{
    _attributes = [attributes copy];
    _decoy = [@{(id)kCTFontNameAttribute: @"Decoy"} retain];
    return self;
}
- (NSDictionary *)fontAttributes { return _attributes; }
- (CFTypeID)_cfTypeID { return CTFontDescriptorGetTypeID(); }
- (BOOL)isEqual:(id)other
{
    return other == self || ([other isKindOfClass:[ConcreteDescriptor class]] && [_attributes isEqual:((ConcreteDescriptor *)other)->_attributes]);
}
- (NSUInteger)hash { return [_attributes hash]; }
@end

// Not a subclass: registering it after ConcreteDescriptor must raise.
@interface OtherDescriptor : NSObject
@end
@implementation OtherDescriptor
@end

// A subclass of the registered class: its instances are not of the registered class itself.
@interface SubDescriptor : ConcreteDescriptor
@end
@implementation SubDescriptor
@end

static BOOL isConcrete(CTFontDescriptorRef descriptor) { return [(id)descriptor isMemberOfClass:[ConcreteDescriptor class]]; }

static BOOL nameIs(CTFontDescriptorRef descriptor, CFStringRef expected)
{
    CFTypeRef name = CTFontDescriptorCopyAttribute(descriptor, kCTFontNameAttribute);
    BOOL same = name != NULL && CFEqual(name, expected);
    if (name != NULL)
        CFRelease(name);
    return same;
}

static BOOL raises(void (^block)(void))
{
    @try { block(); }
    @catch (NSException *e) { return YES; }
    return NO;
}

// Runs the block in a child and reports whether it finished normally: a crash or abort in CoreText is then a FAIL
// line in the parent, not the end of the test.
static BOOL survives(void (^block)(void))
{
    fflush(NULL);
    pid_t child = fork();
    if (child == 0)
    {
        block();
        _exit(0);
    }
    int status = 0;
    waitpid(child, &status, 0);
    return WIFEXITED(status) && WEXITSTATUS(status) == 0;
}

int main(void)
{
    @autoreleasepool
    {
        // A read of a registered-class instance while no plain descriptor exists yet (in a child, so the registration
        // does not reach this process): CoreText must not take the instance for a plain descriptor.
        expect(survives(^{
            _CTFontDescriptorSetConcreteClass([ConcreteDescriptor class]);
            CTFontDescriptorRef first = CTFontDescriptorCreateWithNameAndSize(CFSTR("TestFont"), 14);
            if (!isConcrete(first) || !nameIs(first, CFSTR("TestFont"))) exit(1);
        }), @"a registered-class instance made before any plain descriptor is read through -fontAttributes");

        CTFontDescriptorRef early = CTFontDescriptorCreateWithNameAndSize(CFSTR("TestFont"), 14);
        CTFontDescriptorRef earlyToo = CTFontDescriptorCreateWithNameAndSize(CFSTR("TestFont"), 14);
        expect(!isConcrete(early), @"no class is registered yet, the descriptor is a plain CF object");

        // An instance of the class that is registered later, made while none is: it answers the descriptor CF type
        // but is no plain descriptor, so CoreText must read it through -fontAttributes, not from the struct's offset.
        CTFontDescriptorRef unregistered = (CTFontDescriptorRef)[[ConcreteDescriptor alloc]
                initWithFontAttributes:@{(id)kCTFontNameAttribute: @"TestFont"}];
        expect(survives(^{ if (!nameIs(unregistered, CFSTR("TestFont"))) exit(1); }),
               @"an instance made before the registration is read through -fontAttributes, not as the plain struct");

        expect(raises(^{ _CTFontDescriptorSetConcreteClass(Nil); }), @"registering Nil raises");
        _CTFontDescriptorSetConcreteClass([ConcreteDescriptor class]);
        expect(!raises(^{ _CTFontDescriptorSetConcreteClass([ConcreteDescriptor class]); }), @"registering the same class again is fine");
        expect(raises(^{ _CTFontDescriptorSetConcreteClass([OtherDescriptor class]); }), @"a second, different class raises");

        // Registered late: what was made before keeps working.
        expect(!isConcrete(early) && CFGetTypeID(early) == CTFontDescriptorGetTypeID(), @"the early descriptor is still a plain CF descriptor");
        expect(survives(^{ if (!nameIs(early, CFSTR("TestFont"))) exit(1); }), @"the early descriptor is read");
        expect(CFEqual(early, earlyToo) && CFHash(early) == CFHash(earlyToo), @"early descriptors with equal attributes are equal");
        expect(CTFontDescriptorIsValid(early), @"the early descriptor is valid");

        CTFontDescriptorRef late = CTFontDescriptorCreateWithNameAndSize(CFSTR("TestFont"), 14);
        expect(isConcrete(late), @"a descriptor made after the registration is an instance of the registered class");
        expect(CFGetTypeID(late) == CTFontDescriptorGetTypeID(), @"it has the CF type of descriptors");
        expect(nameIs(late, CFSTR("TestFont")), @"CoreText reads the attributes through the object, not from where a plain descriptor keeps them");
        expect(CTFontDescriptorIsValid(late), @"an instance of the registered class is a valid descriptor");

        // A plain descriptor and an instance of the registered class are never equal, whatever their attributes.
        expect(!CFEqual(early, late) && !CFEqual(late, early), @"an early plain descriptor and a registered-class instance are not equal");

        SubDescriptor *sub = [[SubDescriptor alloc] initWithFontAttributes:@{(id)kCTFontNameAttribute: @"TestFont"}];
        expect(survives(^{ if (!nameIs((CTFontDescriptorRef)sub, CFSTR("TestFont"))) exit(1); }),
               @"an instance of a subclass of the registered class is read through -fontAttributes");
        [sub release];

        CTFontDescriptorRef empty = CTFontDescriptorCreateWithAttributes(NULL);
        expect(survives(^{
            CFDictionaryRef none = CTFontDescriptorCopyAttributes(empty);
            if (none == NULL || CFDictionaryGetCount(none) != 0) exit(1);
            CFRelease(none);
        }), @"no attributes at all make a descriptor with an empty dictionary, not a nil one");
        CFRelease(empty);

        CFDictionaryRef all = CTFontDescriptorCopyAttributes(late);
        expect(all != NULL && CFDictionaryGetCount(all) == 2, @"all attributes read back");
        CFRelease(all);

        CTFontDescriptorRef bold = CTFontDescriptorCreateCopyWithSymbolicTraits(late, kCTFontTraitBold, kCTFontTraitBold);
        expect(isConcrete(bold) && CTFontDescriptorGetSymbolicTraits(bold) == kCTFontTraitBold && nameIs(bold, CFSTR("TestFont")),
               @"a copy of a registered-class descriptor is one too, with the traits and the name");
        __block CTFontDescriptorRef boldFromEarly = NULL;
        expect(survives(^{
            CTFontDescriptorRef copy = CTFontDescriptorCreateCopyWithSymbolicTraits(early, kCTFontTraitBold, kCTFontTraitBold);
            if (!isConcrete(copy) || CTFontDescriptorGetSymbolicTraits(copy) != kCTFontTraitBold || !nameIs(copy, CFSTR("TestFont"))) exit(1);
        }), @"a copy of an early plain descriptor is made after the registration, so it is one too");
        boldFromEarly = CTFontDescriptorCreateCopyWithSymbolicTraits(early, kCTFontTraitBold, kCTFontTraitBold);

        CTFontDescriptorRef lateToo = CTFontDescriptorCreateWithNameAndSize(CFSTR("TestFont"), 14);
        CTFontDescriptorRef other = CTFontDescriptorCreateWithNameAndSize(CFSTR("TestFont"), 15);
        expect(CFEqual(late, lateToo) && CFHash(late) == CFHash(lateToo), @"equal attributes, equal descriptors (-isEqual: and -hash)");
        expect(!CFEqual(late, other), @"different attributes, different descriptors");

        CFRelease(other);
        CFRelease(lateToo);
        CFRelease(boldFromEarly);
        CFRelease(bold);
        CFRelease(late);
        CFRelease(earlyToo);
        CFRelease(early);
        [(id)unregistered release];
        NSLog(@"coretext-font-descriptor-concrete-class: ok");
    }
    return 0;
}
