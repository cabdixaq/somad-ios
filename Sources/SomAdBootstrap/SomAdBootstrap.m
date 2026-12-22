#import "SomAdBootstrap.h"
#import <objc/message.h>

// Swift has no "run at load" hook, so this class does it: once the app is running, it asks the Swift
// side (SomAdAutoStart, looked up by name so there is no build-time dependency) to read Info.plist.
@interface SomAdBootstrap : NSObject
@end

@implementation SomAdBootstrap
+ (void)load {
    dispatch_async(dispatch_get_main_queue(), ^{
        Class starter = NSClassFromString(@"SomAdAutoStart");
        SEL start = NSSelectorFromString(@"startFromInfoPlist");
        if (starter && [starter respondsToSelector:start]) {
            ((void (*)(id, SEL))objc_msgSend)(starter, start);
        }
    });
}
@end
