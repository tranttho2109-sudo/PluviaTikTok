#import <UIKit/UIKit.h>
#import <signal.h>
#import "TC6AppDelegate.h"

static void TC6UncaughtExceptionHandler(NSException *ex) {
    NSString *summary = [NSString stringWithFormat:@"%@: %@",
                         ex.name ? ex.name : @"Exception",
                         ex.reason ? ex.reason : @""];
    [[NSUserDefaults standardUserDefaults] setObject:summary forKey:@"TC6LastCrashLog"];
    [[NSUserDefaults standardUserDefaults] synchronize];
}

int main(int argc, char *argv[]) {
    signal(SIGPIPE, SIG_IGN);
    NSSetUncaughtExceptionHandler(&TC6UncaughtExceptionHandler);
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil, NSStringFromClass([TC6AppDelegate class]));
    }
}
