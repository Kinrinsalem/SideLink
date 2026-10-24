#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import "VirtualDisplay.h"
int main(void) {
    @autoreleasepool {
        SideLinkVirtualDisplayController *display = [SideLinkVirtualDisplayController new];
        NSError *error = nil;
        if (![display startWithWidth:1280 height:720 fps:30 error:&error]) {
            fprintf(stderr, "FAIL: virtual display: %s\n", error.localizedDescription.UTF8String);
            return 1;
        }
        CGDirectDisplayID displayID = display.displayID;
        [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.5]];
        CGRect bounds = CGDisplayBounds(displayID);
        BOOL valid = CGDisplayIsActive(displayID) && bounds.size.width == 1280 && bounds.size.height == 720;
        printf("%s: virtual display registration (%u, %.0f × %.0f)\n", valid ? "PASS" : "FAIL", displayID, bounds.size.width, bounds.size.height);
        [display stop];
        [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.2]];
        printf("%s: virtual display removed\n", CGDisplayIsActive(displayID) ? "FAIL" : "PASS");
        return valid && !CGDisplayIsActive(displayID) ? 0 : 1;
    }
}
