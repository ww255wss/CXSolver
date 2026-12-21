#import "CXSolver.h"
#import "CXQuestionParser.h"
#import "CXAnswerClient.h"
#import "CXOverlayWindow.h"

@interface CXSolver ()
@property (nonatomic, strong) CXOverlayWindow *overlay;
@property (nonatomic, strong) CXAnswerClient *client;
@property (nonatomic, strong) NSTimer *timer;
@property (nonatomic, assign) BOOL busy;
@property (nonatomic, copy) NSString *lastSignature;
@property (nonatomic, strong) NSArray<CXQuestion *> *questions;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSDictionary *> *results;
@property (nonatomic, strong) NSMutableSet<NSString *> *pending;
@end

@implementation CXSolver

+ (instancetype)shared {
    static CXSolver *instance;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{ instance = [[CXSolver alloc] init]; });
    return instance;
}

- (void)start {
    self.client = [[CXAnswerClient alloc] initWithBaseURL:@"on-device"];
    self.results = [NSMutableDictionary dictionary];
    self.pending = [NSMutableSet set];
    self.questions = @[];

    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(4.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        CXSolver *s = weakSelf;
        if (!s) return;
        CGFloat width = MIN(360.0, UIScreen.mainScreen.bounds.size.width - 20.0);
        s.overlay = [[CXOverlayWindow alloc] initWithFrame:CGRectMake(10.0, 90.0, width, 320.0)];
        [s.overlay show];
        [s.overlay setContent:@"CXSolver 已启动\n正在等待识别考试题目…"];
        s.timer = [NSTimer scheduledTimerWithTimeInterval:2.5 target:s selector:@selector(tick) userInfo:nil repeats:YES];
        [[NSRunLoop mainRunLoop] addTimer:s.timer forMode:NSRunLoopCommonModes];
    });
}

- (UIWindow *)appWindow {
    UIWindow *best = nil;
    CGFloat bestArea = 0;
    for (UIWindow *w in UIApplication.sharedApplication.windows) {
        if ([w isKindOfClass:[CXOverlayWindow class]] || w.hidden || w.alpha < 0.05) continue;
        CGFloat area = w.bounds.size.width * w.bounds.size.height;
        if (area > bestArea) { bestArea = area; best = w; }
    }
    return best;
}

- (UIImage *)snapshotWindow:(UIWindow *)window {
    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat defaultFormat];
    fmt.scale = 2.0;
    fmt.opaque = YES;
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithBounds:window.bounds format:fmt];
    return [renderer imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        [window drawViewHierarchyInRect:window.bounds afterScreenUpdates:NO];
    }];
}

- (void)tick {
    if (self.busy || !self.overlay || self.overlay.hidden) return;
    UIWindow *window = [self appWindow];
    if (!window) return;
    UIImage *image = [self snapshotWindow:window];
    if (!image) return;
    self.busy = YES;
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSArray<NSString *> *lines = [CXQuestionParser recognizeLinesInImage:image];
        NSArray<CXQuestion *> *qs = [CXQuestionParser parseLines:lines];
        dispatch_async(dispatch_get_main_queue(), ^{
            CXSolver *s = weakSelf;
            if (!s) return;
            s.busy = NO;
            [s handleQuestions:qs];
        });
    });
}

- (void)handleQuestions:(NSArray<CXQuestion *> *)qs {
    if (qs.count == 0) {
        if (self.questions.count == 0) {
            [self.overlay setContent:@"CXSolver 已启动\n未识别到题目，请停留在题目页面…"];
        }
        return;
    }
    NSMutableArray<NSString *> *keys = [NSMutableArray array];
    for (CXQuestion *q in qs) if (q.cacheKey.length) [keys addObject:q.cacheKey];
    NSString *signature = [keys componentsJoinedByString:@"|"];

    if (![signature isEqualToString:self.lastSignature]) {
        self.lastSignature = signature;
        self.questions = qs;
        for (CXQuestion *q in qs) {
            NSString *key = q.cacheKey;
            if (!key.length || self.results[key] || [self.pending containsObject:key]) continue;
            [self.pending addObject:key];
            __weak typeof(self) weakSelf = self;
            [self.client searchQuestion:q completion:^(NSDictionary *result, NSError *error) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    CXSolver *s = weakSelf;
                    if (!s) return;
                    [s.pending removeObject:key];
                    if (result) s.results[key] = @{@"ok": @YES, @"data": result};
                    else s.results[key] = @{@"ok": @NO, @"error": error.localizedDescription ?: @"网络错误"};
                    [s refreshOverlay];
                });
            }];
        }
    }
    [self refreshOverlay];
}

- (void)refreshOverlay {
    if (!self.overlay || self.overlay.hidden) return;
    NSMutableString *out = [NSMutableString stringWithFormat:@"CXSolver · 共 %lu 题\n",
                            (unsigned long)self.questions.count];
    NSInteger idx = 0;
    for (CXQuestion *q in self.questions) {
        idx++;
        NSInteger displayNumber = q.number > 0 ? q.number : idx;
        NSString *stem = q.stem ?: @"";
        NSString *shortStem = stem.length > 26 ? [[stem substringToIndex:26] stringByAppendingString:@"…"] : stem;
        [out appendFormat:@"\n%ld. [%@] %@\n", (long)displayNumber, q.typeName ?: @"未知", shortStem];
        NSDictionary *wrap = self.results[q.cacheKey];
        if (!wrap) {
            [out appendString:@"   ⏳ 搜索中…\n"];
            continue;
        }
        if (![wrap[@"ok"] boolValue]) {
            [out appendFormat:@"   ❌ 搜索失败：%@\n", wrap[@"error"] ?: @"未知错误"];
            continue;
        }
        NSDictionary *data = wrap[@"data"];
        NSArray *answers = [data[@"answers"] isKindOfClass:[NSArray class]] ? data[@"answers"] : @[];
        if (answers.count > 0) {
            NSDictionary *top = answers.firstObject;
            NSNumber *score = [top[@"score"] isKindOfClass:[NSNumber class]] ? top[@"score"] : nil;
            [out appendFormat:@"   ✅ 答案：%@  (%@%@)\n",
             top[@"answer"] ?: @"?", top[@"source"] ?: @"",
             score ? [NSString stringWithFormat:@" %.0f", score.doubleValue] : @""];
            NSUInteger shown = 1;
            for (NSUInteger i = 1; i < answers.count && shown < 2; i++) {
                NSDictionary *alt = answers[i];
                if ([alt[@"answer"] isEqual:top[@"answer"]]) continue;
                [out appendFormat:@"      备选：%@ (%@)\n", alt[@"answer"], alt[@"source"]];
                shown++;
            }
        } else {
            NSArray *web = [data[@"web"] isKindOfClass:[NSArray class]] ? data[@"web"] : @[];
            NSString *snippet = @"";
            if (web.count) {
                NSDictionary *first = web.firstObject;
                snippet = first[@"snippet"] ?: first[@"title"] ?: @"";
            }
            if (snippet.length > 40) snippet = [[snippet substringToIndex:40] stringByAppendingString:@"…"];
            [out appendFormat:@"   ⚠️ 未匹配到答案%@\n",
             snippet.length ? [NSString stringWithFormat:@"，参考：%@", snippet] : @"，可稍后再试"];
        }
    }
    [self.overlay setContent:out];
}

@end
