// bgrun-winlist PID: prints "id x y w h layer onscreen" for each window of the process.
#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
int main(int argc, char **argv) {
    if (argc < 2) return 2;
    int pid = atoi(argv[1]);
    CFArrayRef a = CGWindowListCopyWindowInfo(kCGWindowListOptionAll, kCGNullWindowID);
    for (NSDictionary *d in (__bridge NSArray *)a) {
        if ([d[(id)kCGWindowOwnerPID] intValue] != pid) continue;
        CGRect r; CGRectMakeWithDictionaryRepresentation((__bridge CFDictionaryRef)d[(id)kCGWindowBounds], &r);
        printf("%d %d %d %d %d %d %d\n", [d[(id)kCGWindowNumber] intValue], (int)r.origin.x, (int)r.origin.y,
               (int)r.size.width, (int)r.size.height, [d[(id)kCGWindowLayer] intValue], [d[(id)kCGWindowIsOnscreen] intValue]);
    }
    return 0;
}
