// CFLAGS: -fno-objc-arc -framework Foundation
// Whether a cancelled timer lets go of what its handler retained.
#import <Foundation/Foundation.h>
#include <stdio.h>
#include <stdlib.h>
static int freed;
@interface Held : NSObject
@end
@implementation Held
- (void) dealloc { freed++; [super dealloc]; }
@end
static void one(const char *name, dispatch_queue_t queue, BOOL fires, BOOL repeats) {
    int before = freed;
    __block int count = 0;
    Held *held = [[Held alloc] init];
    dispatch_source_t timer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, queue);
    dispatch_source_set_timer(timer, dispatch_time(DISPATCH_TIME_NOW, fires ? NSEC_PER_SEC / 5 : 300 * NSEC_PER_SEC),
                              repeats ? 300 * NSEC_PER_SEC : DISPATCH_TIME_FOREVER, 100 * NSEC_PER_MSEC);
    dispatch_source_set_event_handler(timer, ^{ [held self]; count++; });
    dispatch_resume(timer);
    [held release];
    usleep(1000000);
    dispatch_async(queue, ^{ dispatch_source_cancel(timer); });
    for (int i = 0; i < 50 && freed == before; i++)
        usleep(100000);
    printf("%s: fired %d, handler %s\n", name, count, freed > before ? "freed" : "KEPT");
}
int main(void) {
    dispatch_queue_t queue = dispatch_queue_create("test.timer", NULL);
    one("idle", queue, NO, YES);
    one("repeating", queue, YES, YES);
    one("once", queue, YES, NO);
    puts(freed == 3 ? "PASSED" : "FAILED");
    return freed != 3;
}
