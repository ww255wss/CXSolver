#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface CXOverlayWindow : UIWindow
- (instancetype)initWithFrame:(CGRect)frame;
- (void)show;
- (void)setContent:(NSString *)content;
@end

NS_ASSUME_NONNULL_END
