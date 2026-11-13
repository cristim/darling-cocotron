// Links AppKit. +[NSTextView stronglyReferencesTextStorage] exists and answers for this implementation, where the view
// does not retain its text storage.
#import <AppKit/AppKit.h>
#include <stdlib.h>

int main(void)
{
    @autoreleasepool
    {
        if ([NSTextView stronglyReferencesTextStorage])
        {
            NSLog(@"FAIL: the view does not retain its text storage here");
            exit(1);
        }
        NSLog(@"appkit-textview-strongly-references-text-storage: ok");
    }
    return 0;
}
