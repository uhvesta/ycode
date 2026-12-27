// Adds a virtual Retina screen of 1728x1117 points and makes it the main one, until it is stopped.
#import <Cocoa/Cocoa.h>
#pragma clang diagnostic ignored "-Wobjc-property-no-attribute"
@interface CGVirtualDisplayMode : NSObject
- (instancetype)initWithWidth:(unsigned)w height:(unsigned)h refreshRate:(double)r;
@end
@interface CGVirtualDisplaySettings : NSObject
@property(nonatomic) unsigned hiDPI;
@property(nonatomic, retain) NSArray *modes;
@end
@interface CGVirtualDisplayDescriptor : NSObject
@property(nonatomic, retain) dispatch_queue_t queue;
@property(nonatomic, retain) NSString *name;
@property(nonatomic) unsigned maxPixelsWide, maxPixelsHigh, productID, vendorID, serialNum;
@property(nonatomic) CGSize sizeInMillimeters;
@end
@interface CGVirtualDisplay : NSObject
- (instancetype)initWithDescriptor:(CGVirtualDisplayDescriptor *)d;
- (BOOL)applySettings:(CGVirtualDisplaySettings *)s;
@property(readonly) CGDirectDisplayID displayID;
@end
int main(void) {
    CGVirtualDisplayDescriptor *d = [NSClassFromString(@"CGVirtualDisplayDescriptor") new];
    d.queue = dispatch_get_main_queue(); d.name = @"Retina";
    d.maxPixelsWide = 3456; d.maxPixelsHigh = 2234; d.sizeInMillimeters = CGSizeMake(345, 223);
    d.productID = 0x1234; d.vendorID = 0x3456; d.serialNum = 1;
    CGVirtualDisplay *v = [[NSClassFromString(@"CGVirtualDisplay") alloc] initWithDescriptor:d];
    CGVirtualDisplaySettings *s = [NSClassFromString(@"CGVirtualDisplaySettings") new];
    s.hiDPI = 1;
    s.modes = @[[[NSClassFromString(@"CGVirtualDisplayMode") alloc] initWithWidth:1728 height:1117 refreshRate:60]];
    BOOL ok = [v applySettings:s];
    CGDirectDisplayID old = CGMainDisplayID();
    CGDisplayConfigRef c;
    CGBeginDisplayConfiguration(&c);
    CGConfigureDisplayOrigin(c, v.displayID, 0, 0);
    CGConfigureDisplayOrigin(c, old, 1728, 0);
    CGError e = CGCompleteDisplayConfiguration(c, kCGConfigureForSession);
    fprintf(stderr, "applied %d id %u, main %u, error %d\n", ok, v.displayID, CGMainDisplayID(), e);
    CFRunLoopRun();
}
