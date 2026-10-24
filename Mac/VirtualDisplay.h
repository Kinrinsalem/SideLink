#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>

NS_ASSUME_NONNULL_BEGIN
/// The only module that knows about the undocumented virtual-display API.
@interface SideLinkVirtualDisplayController : NSObject
@property(nonatomic, readonly) CGDirectDisplayID displayID;
- (BOOL)startWithWidth:(NSUInteger)width height:(NSUInteger)height fps:(NSUInteger)fps error:(NSError **)error;
- (void)stop;
@end
NS_ASSUME_NONNULL_END
