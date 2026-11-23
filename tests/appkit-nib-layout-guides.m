// The layout guides a nib archives under a view belong to that view once the nib is loaded; the nib's constraints name them, and
// a guide with no owning view cannot take part in a constraint ("no common ancestor"). The nib file is built with
// NSKeyedArchiver from stand-in classes whose class names are then rewritten to the nib classes.
// GUESS: the archive key is NSViewLayoutGuides (taken from a note in NSView.m, not checked against an archive).
//
// Deletion probe: remove the layout guide decode in -[NSView initWithCoder:] and the guide has no owning view.
#import <AppKit/AppKit.h>
#include <stdlib.h>
#include <unistd.h>

static void expect(BOOL condition, NSString *message)
{
    if (!condition)
    {
        NSLog(@"FAIL: %@", message);
        exit(1);
    }
}

@interface TestView : NSView <NSCoding>
@property (retain) NSArray *archivedSubviews;
@property (retain) NSArray *archivedConstraints;
@property (retain) NSArray *archivedGuides;
@end
@implementation TestView
- (void)encodeWithCoder:(NSCoder *)coder
{
    [coder encodeObject:self.archivedSubviews forKey:@"NSSubviews"];
    [coder encodeObject:self.archivedConstraints forKey:@"NSViewConstraints"];
    if (self.archivedGuides)
        [coder encodeObject:self.archivedGuides forKey:@"NSViewLayoutGuides"];
}
- (id)initWithCoder:(NSCoder *)coder { return [super initWithCoder:coder]; }
@end

@interface TestObjectData : NSObject <NSCoding>
@property (retain) id root;
@property (retain) NSArray *objects;
@end
@implementation TestObjectData
- (void)encodeWithCoder:(NSCoder *)coder
{
    NSMutableArray *parents = [NSMutableArray arrayWithObject:self.root];
    for (NSUInteger i = 1; i < self.objects.count; i++)
        [parents addObject:self.objects[0]];
    [coder encodeObject:self.root forKey:@"NSRoot"];
    [coder encodeObject:self.objects forKey:@"NSObjectsKeys"];
    [coder encodeObject:parents forKey:@"NSObjectsValues"];
}
- (id)initWithCoder:(NSCoder *)coder { return [self init]; }
@end

static NSNib *nib(void)
{
    TestView *parent = [[[TestView alloc] initWithFrame:NSMakeRect(0, 0, 100, 100)] autorelease];
    TestView *child = [[[TestView alloc] initWithFrame:NSMakeRect(0, 0, 10, 10)] autorelease];
    [child setTranslatesAutoresizingMaskIntoConstraints:NO];
    NSLayoutGuide *guide = [[[NSLayoutGuide alloc] init] autorelease];
    parent.archivedGuides = @[guide];
    parent.archivedSubviews = @[child];
    TestObjectData *data = [[TestObjectData new] autorelease];
    data.root = [NSMutableArray array];
    data.objects = @[parent, child, guide];

    NSMutableData *archive = [NSMutableData data];
    NSKeyedArchiver *archiver = [[[NSKeyedArchiver alloc] initForWritingWithMutableData:archive] autorelease];
    [archiver encodeObject:data forKey:@"IB.objectdata"];
    [archiver finishEncoding];

    NSMutableDictionary *plist = [NSPropertyListSerialization propertyListWithData:archive
        options:NSPropertyListMutableContainersAndLeaves format:NULL error:NULL];
    NSUInteger renamed = 0;
    for (id object in plist[@"$objects"])
    {
        if (![object isKindOfClass:[NSMutableDictionary class]] || ![object[@"$classname"] isEqualToString:@"TestObjectData"])
            continue;
        object[@"$classes"] = @[@"NSIBObjectData", @"NSObject"];
        object[@"$classname"] = @"NSIBObjectData";
        renamed++;
    }
    expect(renamed == 1, @"archive has the object data stand-in");
    NSData *bytes = [NSPropertyListSerialization dataWithPropertyList:plist format:NSPropertyListBinaryFormat_v1_0 options:0 error:NULL];
    NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"layout-guides-%d.nib", getpid()]];
    expect([bytes writeToFile:path atomically:NO], @"nib written");
    NSNib *result = [[[NSNib alloc] initWithContentsOfURL:[NSURL fileURLWithPath:path]] autorelease];
    [[NSFileManager defaultManager] removeItemAtPath:path error:NULL];
    return result;
}

int main(void)
{
    @autoreleasepool
    {
        NSMutableArray *topLevel = [NSMutableArray array];
        NSNib *loader = [nib() retain];
        NSObject *owner = [[NSObject new] autorelease];
        expect([loader instantiateNibWithExternalNameTable:@{NSNibOwner: owner, NSNibTopLevelObjects: topLevel}], @"the nib loads");
        NSView *parent = nil;
        for (id object in topLevel)
            if ([object isKindOfClass:[TestView class]])
                parent = object;
        expect(parent != nil && [[parent subviews] count] == 1, @"the nib has its parent view with one subview");
        expect([[parent layoutGuides] count] == 1 && [[[parent layoutGuides] objectAtIndex:0] owningView] == parent,
               @"the layout guide archived under the parent belongs to it");
        [loader release];
        NSLog(@"PASS: nib layout guides belong to the view they are archived under");
    }
    return 0;
}
