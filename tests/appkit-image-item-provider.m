// NSImage as an object that NSItemProvider reads and writes.
//
// Documented: https://developer.apple.com/documentation/foundation/nsitemproviderreading and
// https://developer.apple.com/documentation/foundation/nsitemproviderwriting
// The readable types and the error for unreadable data are black-box observations on macOS 26.7.3.
//
// Build: clang -fobjc-arc -framework AppKit appkit-image-item-provider.m
#import <AppKit/AppKit.h>

static int failures;
#define CHECK(c) do { if (!(c)) { failures++; printf("FAIL line %d: %s\n", __LINE__, #c); } } while (0)

static void await(void (^start)(void (^done)(void)))
{
    dispatch_semaphore_t finished = dispatch_semaphore_create(0);
    start(^{ dispatch_semaphore_signal(finished); });
    CHECK(dispatch_semaphore_wait(finished, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC)) == 0);
}

static NSItemProvider *provider(NSString *type, NSData *data)
{
    NSItemProvider *provider = [NSItemProvider new];
    [provider registerDataRepresentationForTypeIdentifier:type visibility:NSItemProviderRepresentationVisibilityAll
                                              loadHandler:^NSProgress *(void (^done)(NSData *, NSError *)) {
                                                  done(data, nil);
                                                  return nil;
                                              }];
    return provider;
}

static NSImage *load(NSItemProvider *provider, NSInteger *code)
{
    __block NSImage *image = nil;
    await(^(void (^done)(void)) {
        [provider loadObjectOfClass:NSImage.class completionHandler:^(id object, NSError *error) {
            image = object;
            *code = error.code;
            done();
        }];
    });
    return image;
}

int main(void)
{
    @autoreleasepool {
        NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:4 pixelsHigh:3 bitsPerSample:8
            samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
        memset(rep.bitmapData, 0xFF, rep.bytesPerRow * 3);
        NSDictionary *samples = @{@"public.png": [rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}],
                                  @"public.jpeg": [rep representationUsingType:NSBitmapImageFileTypeJPEG properties:@{}],
                                  @"public.tiff": rep.TIFFRepresentation};
        CHECK([NSImage conformsToProtocol:@protocol(NSItemProviderReading)] && [NSImage conformsToProtocol:@protocol(NSItemProviderWriting)]);
        CHECK([NSImage.readableTypeIdentifiersForItemProvider isEqual:NSImage.imageTypes]);
        CHECK(![NSImage.readableTypeIdentifiersForItemProvider containsObject:@"public.image"]);
        NSInteger code = 0;
        for (NSString *type in samples) {
            NSItemProvider *good = provider(type, samples[type]);
            CHECK([good canLoadObjectOfClass:NSImage.class]);
            NSImage *image = load(good, &code);
            CHECK(image.representations.count == 1 && NSEqualSizes(image.size, NSMakeSize(4, 3)));
            CHECK(load(provider(type, [@"text" dataUsingEncoding:NSUTF8StringEncoding]), &code) == nil && code == NSItemProviderUnavailableCoercionError);
        }
        CHECK(![provider(@"public.image", rep.TIFFRepresentation) canLoadObjectOfClass:NSImage.class]);

        NSImage *image = [[NSImage alloc] initWithSize:NSMakeSize(4, 3)];
        [image addRepresentation:rep];
        NSItemProvider *written = [[NSItemProvider alloc] initWithObject:image];
        for (NSString *type in samples) {
            CHECK([written.registeredTypeIdentifiers containsObject:type]);
            __block NSData *data = nil;
            await(^(void (^done)(void)) {
                [written loadDataRepresentationForTypeIdentifier:type completionHandler:^(NSData *loaded, NSError *error) {
                    data = loaded;
                    done();
                }];
            });
            CHECK(NSEqualSizes([[NSImage alloc] initWithData:data].size, NSMakeSize(4, 3)));
        }
        CHECK(NSEqualSizes(load(written, &code).size, NSMakeSize(4, 3)));
    }
    printf("%s\n", failures ? "FAIL" : "PASS");
    return failures != 0;
}
