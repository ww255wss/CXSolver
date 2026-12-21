#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface CXSolver : NSObject
+ (instancetype)shared;
- (void)start;
@end

NS_ASSUME_NONNULL_END
