// QUIRK test (HOLD, see AppKit/NSApplicationTestProbes.m): a stock application sends isRunningTest and isLaunchedForTesting to its
// NSApplication subclass at launch. A process outside a test harness answers NO to both (inference tier: nothing public
// documents either name); before this the calls were unrecognized selectors.
#import <AppKit/AppKit.h>
#include <stdlib.h>

static void expect(BOOL condition, NSString *message)
{
    if (!condition)
    {
        NSLog(@"FAIL: %@", message);
        exit(1);
    }
}

@interface ProbedApplication : NSApplication
@end

@implementation ProbedApplication
@end

@interface NSApplication (TestProbesUnderTest)
- (BOOL)isRunningTest;
- (BOOL)isLaunchedForTesting;
@end

int main(void)
{
    @autoreleasepool
    {
        // alloc only: the probes touch no state, and an initialized NSApplication needs a window server
        NSApplication *application = [ProbedApplication alloc];
        expect([application respondsToSelector:@selector(isRunningTest)], @"an NSApplication subclass answers isRunningTest");
        expect([application respondsToSelector:@selector(isLaunchedForTesting)], @"an NSApplication subclass answers isLaunchedForTesting");
        BOOL running = YES, launched = YES;
        @try
        {
            running = [application isRunningTest];
            launched = [application isLaunchedForTesting];
        }
        @catch (NSException *exception)
        {
            expect(NO, [NSString stringWithFormat:@"a probe raised %@: %@", [exception name], [exception reason]]);
        }
        expect(!running, @"isRunningTest is NO outside a test harness");
        expect(!launched, @"isLaunchedForTesting is NO outside a test harness");
        NSLog(@"PASS: application test probes");
    }
    return 0;
}
