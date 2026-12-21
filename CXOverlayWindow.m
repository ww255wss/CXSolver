#import "CXOverlayWindow.h"

@interface CXOverlayWindow ()
@property (nonatomic, strong) UIView *panel;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UITextView *textView;
@property (nonatomic, assign) CGFloat expandedHeight;
@end

@implementation CXOverlayWindow

- (BOOL)canBecomeKeyWindow { return NO; }
- (BOOL)canBecomeMainWindow { return NO; }

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = [UIColor clearColor];
        self.windowLevel = UIWindowLevelAlert + 100.0;
        self.hidden = YES;
        self.expandedHeight = frame.size.height;
        self.rootViewController = [[UIViewController alloc] init];
        self.rootViewController.view.backgroundColor = [UIColor clearColor];
        [self buildUI];
    }
    return self;
}

- (void)buildUI {
    CGFloat w = self.bounds.size.width;
    CGFloat h = self.bounds.size.height;
    self.panel = [[UIView alloc] initWithFrame:CGRectMake(0, 0, w, h)];
    self.panel.backgroundColor = [UIColor colorWithRed:0.06 green:0.07 blue:0.09 alpha:0.88];
    self.panel.layer.cornerRadius = 12.0;
    self.panel.layer.masksToBounds = YES;
    self.panel.layer.borderWidth = 0.5;
    self.panel.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.25].CGColor;
    [self.rootViewController.view addSubview:self.panel];

    self.titleLabel = [[UILabel alloc] initWithFrame:CGRectMake(12.0, 0.0, w - 76.0, 30.0)];
    self.titleLabel.text = @"CXSolver · 搜题（拖此栏移动）";
    self.titleLabel.textColor = [UIColor colorWithWhite:1.0 alpha:0.92];
    self.titleLabel.font = [UIFont systemFontOfSize:12.0 weight:UIFontWeightSemibold];
    self.titleLabel.userInteractionEnabled = YES;
    [self.panel addSubview:self.titleLabel];

    UIButton *collapse = [UIButton buttonWithType:UIButtonTypeSystem];
    collapse.frame = CGRectMake(w - 66.0, 1.0, 32.0, 28.0);
    [collapse setTitle:@"—" forState:UIControlStateNormal];
    collapse.titleLabel.font = [UIFont systemFontOfSize:17.0 weight:UIFontWeightBold];
    [collapse addTarget:self action:@selector(toggleCollapse) forControlEvents:UIControlEventTouchUpInside];
    [self.panel addSubview:collapse];

    UIButton *close = [UIButton buttonWithType:UIButtonTypeSystem];
    close.frame = CGRectMake(w - 34.0, 1.0, 30.0, 28.0);
    [close setTitle:@"×" forState:UIControlStateNormal];
    close.titleLabel.font = [UIFont systemFontOfSize:19.0 weight:UIFontWeightBold];
    [close addTarget:self action:@selector(hideOverlay) forControlEvents:UIControlEventTouchUpInside];
    [self.panel addSubview:close];

    self.textView = [[UITextView alloc] initWithFrame:CGRectMake(0.0, 30.0, w, h - 30.0)];
    self.textView.backgroundColor = [UIColor clearColor];
    self.textView.textColor = [UIColor colorWithWhite:0.96 alpha:1.0];
    self.textView.font = [UIFont systemFontOfSize:13.0];
    self.textView.editable = NO;
    self.textView.selectable = YES;
    self.textView.textContainerInset = UIEdgeInsetsMake(4.0, 10.0, 10.0, 10.0);
    self.textView.indicatorStyle = UIScrollViewIndicatorStyleWhite;
    [self.panel addSubview:self.textView];

    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handlePan:)];
    [self.titleLabel addGestureRecognizer:pan];
}

- (void)handlePan:(UIPanGestureRecognizer *)gesture {
    CGPoint translation = [gesture translationInView:self];
    CGRect frame = self.frame;
    frame.origin.x += translation.x;
    frame.origin.y += translation.y;
    self.frame = frame;
    [gesture setTranslation:CGPointZero inView:self];
}

- (void)toggleCollapse {
    BOOL collapse = !self.textView.hidden;
    CGFloat newHeight = collapse ? 30.0 : self.expandedHeight;
    CGRect frame = self.frame;
    frame.size.height = newHeight;
    self.frame = frame;
    self.panel.frame = CGRectMake(0.0, 0.0, frame.size.width, newHeight);
    self.textView.hidden = collapse;
    if (!collapse) {
        self.textView.frame = CGRectMake(0.0, 30.0, frame.size.width, newHeight - 30.0);
    }
}

- (void)hideOverlay {
    self.hidden = YES;
}

- (void)show {
    if (@available(iOS 13.0, *)) {
        if (!self.windowScene) {
            for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
                if ([scene isKindOfClass:[UIWindowScene class]] &&
                    scene.activationState == UISceneActivationStateForegroundActive) {
                    self.windowScene = (UIWindowScene *)scene;
                    break;
                }
            }
        }
    }
    self.accessibilityElementsHidden = YES;
    self.hidden = NO;
}

- (void)setContent:(NSString *)content {
    self.textView.text = content ?: @"";
    if (!self.textView.hidden) [self.textView scrollRangeToVisible:NSMakeRange(0, 0)];
}

@end
