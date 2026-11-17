#import <Foundation/NSDictionary.h>
#import <Foundation/NSString.h>
#import <Foundation/NSThread.h>

static inline NSMutableDictionary *CocotronThreadSubdict(NSString *key, BOOL create) {
    NSMutableDictionary *td = [[NSThread currentThread] threadDictionary];
    NSMutableDictionary *sub = [td objectForKey: key];
    if (sub == nil && create) {
        sub = [NSMutableDictionary dictionary];
        [td setObject: sub forKey: key];
    }
    return sub;
}

static inline NSMutableDictionary *CocotronThreadSharedDictionary(void) {
    return CocotronThreadSubdict(@"__cocotron_sharedDictionary", YES);
}

static inline id CocotronThreadSharedObject(NSString *className, BOOL create) {
    NSMutableDictionary *objs = CocotronThreadSubdict(@"__cocotron_sharedObjects", create);
    id result = [objs objectForKey: className];
    if (result == nil && create) {
        Class cls = NSClassFromString(className);
        if (cls != Nil) {
            result = [[cls alloc] init];
            if (result != nil) {
                [objs setObject: result forKey: className];
                [result release];
            }
        }
    }
    return result;
}

static inline void CocotronThreadSetSharedObject(NSString *className, id object) {
    NSMutableDictionary *objs = CocotronThreadSubdict(@"__cocotron_sharedObjects", object != nil);
    if (object == nil) {
        [objs removeObjectForKey: className];
    } else {
        [objs setObject: object forKey: className];
    }
}
