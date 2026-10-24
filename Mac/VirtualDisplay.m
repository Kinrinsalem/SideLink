#import "VirtualDisplay.h"

// Private API signatures. Resolve classes at runtime and fail closed if absent.
// API provenance: Khaos Tian's virtual-display research and Stengo/DeskPad.
@interface NSObject (SLDisplayAPI)
- (id)initWithDescriptor:(id)descriptor;
- (id)initWithWidth:(NSUInteger)width height:(NSUInteger)height refreshRate:(CGFloat)rate;
- (BOOL)applySettings:(id)settings;
- (CGDirectDisplayID)displayID;
- (void)setQueue:(dispatch_queue_t)queue;
- (void)setName:(NSString *)name;
- (void)setMaxPixelsWide:(unsigned int)value;
- (void)setMaxPixelsHigh:(unsigned int)value;
- (void)setSizeInMillimeters:(CGSize)value;
- (void)setVendorID:(unsigned int)value;
- (void)setProductID:(unsigned int)value;
- (void)setSerialNum:(unsigned int)value;
- (void)setModes:(NSArray *)value;
- (void)setHiDPI:(unsigned int)value;
@end

@implementation SideLinkVirtualDisplayController { id _display; }
- (CGDirectDisplayID)displayID { return _display ? [_display displayID] : 0; }
- (BOOL)startWithWidth:(NSUInteger)width height:(NSUInteger)height fps:(NSUInteger)fps error:(NSError **)error {
    [self stop];
    @try {
        Class displayClass = NSClassFromString(@"CGVirtualDisplay");
        Class descriptorClass = NSClassFromString(@"CGVirtualDisplayDescriptor");
        Class settingsClass = NSClassFromString(@"CGVirtualDisplaySettings");
        Class modeClass = NSClassFromString(@"CGVirtualDisplayMode");
        if (!displayClass || !descriptorClass || !settingsClass || !modeClass) {
            @throw [NSException exceptionWithName:@"Unavailable" reason:@"This macOS version does not expose the required virtual-display API." userInfo:nil];
        }
        id descriptor = [[descriptorClass alloc] init];
        [descriptor setQueue:dispatch_get_main_queue()];
        [descriptor setName:@"SideLink iPad"];
        [descriptor setMaxPixelsWide:(unsigned int)width];
        [descriptor setMaxPixelsHigh:(unsigned int)height];
        [descriptor setSizeInMillimeters:CGSizeMake(width * 25.4 / 110.0, height * 25.4 / 110.0)];
        [descriptor setVendorID:0x534C]; [descriptor setProductID:1]; [descriptor setSerialNum:1];
        _display = [[displayClass alloc] initWithDescriptor:descriptor];
        id mode = [[modeClass alloc] initWithWidth:width height:height refreshRate:fps];
        id settings = [[settingsClass alloc] init];
        [settings setHiDPI:0]; [settings setModes:@[mode]];
        if (!_display || ![_display applySettings:settings] || ![_display displayID]) {
            @throw [NSException exceptionWithName:@"CreationFailed" reason:@"macOS refused to create the extended display." userInfo:nil];
        }
        return YES;
    } @catch (NSException *exception) {
        [self stop];
        if (error) *error = [NSError errorWithDomain:@"SideLink.Display" code:1 userInfo:@{NSLocalizedDescriptionKey:exception.reason ?: @"Virtual display unavailable."}];
        return NO;
    }
}
- (void)stop { _display = nil; }
@end
