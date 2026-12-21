#import "CXQuestionParser.h"
#import <Vision/Vision.h>
#import <CoreGraphics/CoreGraphics.h>

@implementation CXQuestion
@end

static NSString *const kCXTypeKeywords =
    @"单选题|多选题|判断题|填空题|简答题|论述题|名词解释|计算题|分析题|单选|多选|判断|填空|简答|论述";

@implementation CXQuestionParser

+ (NSArray<NSString *> *)recognizeLinesInImage:(UIImage *)image {
    CGImageRef cgImage = image.CGImage;
    if (!cgImage) return @[];

    VNRecognizeTextRequest *request = [[VNRecognizeTextRequest alloc] init];
    request.recognitionLevel = VNRequestTextRecognitionLevelAccurate;
    request.recognitionLanguages = @[@"zh-Hans", @"en-US"];
    request.usesLanguageCorrection = YES;
    request.minimumTextHeight = 0.006f;

    VNImageRequestHandler *handler = [[VNImageRequestHandler alloc] initWithCGImage:cgImage options:@{}];
    NSError *error = nil;
    [handler performRequests:@[request] error:&error];
    if (error) return @[];

    NSMutableArray<NSDictionary *> *items = [NSMutableArray array];
    for (VNRecognizedTextObservation *observation in request.results) {
        VNRecognizedText *candidate = [[observation topCandidates:1] firstObject];
        if (!candidate || candidate.string.length == 0) continue;
        CGRect box = observation.boundingBox;
        [items addObject:@{
            @"text": candidate.string,
            @"y": @(1.0 - CGRectGetMidY(box)),
            @"x": @(CGRectGetMinX(box)),
        }];
    }
    [items sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        double ya = [a[@"y"] doubleValue], yb = [b[@"y"] doubleValue];
        if (fabs(ya - yb) > 0.008) return ya < yb ? NSOrderedAscending : NSOrderedDescending;
        double xa = [a[@"x"] doubleValue], xb = [b[@"x"] doubleValue];
        if (xa == xb) return NSOrderedSame;
        return xa < xb ? NSOrderedAscending : NSOrderedDescending;
    }];

    NSMutableArray<NSString *> *lines = [NSMutableArray array];
    NSMutableString *current = nil;
    double currentY = -100.0;
    for (NSDictionary *item in items) {
        double y = [item[@"y"] doubleValue];
        NSString *text = item[@"text"];
        if (!current || fabs(y - currentY) > 0.011) {
            if (current) [lines addObject:[current copy]];
            current = [NSMutableString stringWithString:text];
            currentY = y;
        } else if (current.length && text.length) {
            unichar last = [current characterAtIndex:current.length - 1];
            unichar first = [text characterAtIndex:0];
            if (last < 0x80 && first < 0x80) [current appendString:@" "];
            [current appendString:text];
        }
    }
    if (current) [lines addObject:[current copy]];
    return lines;
}

+ (BOOL)matchQuestionStart:(NSString *)line number:(NSInteger *)outNumber remainder:(NSString **)outRemainder {
    static NSArray<NSRegularExpression *> *regexes;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSString *types = kCXTypeKeywords;
        NSArray<NSString *> *patterns = @[
            @"^\\s*(\\d{1,3})\\s*[\\.、．。]\\s*(.+)$",
            [NSString stringWithFormat:@"^\\s*(\\d{1,3})\\s*[\\(（]\\s*(?:%@)[^\\)）]*[\\)）]\\s*(.*)$", types],
            [NSString stringWithFormat:@"^\\s*(\\d{1,3})\\s+(?:%@)\\s*(.*)$", types],
        ];
        NSMutableArray *arr = [NSMutableArray array];
        for (NSString *p in patterns) {
            NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:p options:0 error:nil];
            if (re) [arr addObject:re];
        }
        regexes = arr;
    });
    NSString *normalized = [line precomposedStringWithCompatibilityMapping];
    for (NSRegularExpression *re in regexes) {
        NSTextCheckingResult *m = [re firstMatchInString:normalized options:0 range:NSMakeRange(0, normalized.length)];
        if (!m) continue;
        NSInteger num = [[normalized substringWithRange:[m rangeAtIndex:1]] integerValue];
        NSString *rest = @"";
        if (m.numberOfRanges > 2 && [m rangeAtIndex:2].location != NSNotFound) {
            rest = [normalized substringWithRange:[m rangeAtIndex:2]];
        }
        if (outNumber) *outNumber = num;
        if (outRemainder) *outRemainder = rest;
        return YES;
    }
    return NO;
}

+ (NSRegularExpression *)optionRegex {
    static NSRegularExpression *re;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        re = [NSRegularExpression regularExpressionWithPattern:
              @"^\\s*([A-Ha-h])\\s*(?:[\\.、．\\)）:：]|\\s)\\s*(.+)$" options:0 error:nil];
    });
    return re;
}

+ (NSArray<NSString *> *)splitInlineOptions:(NSString *)line {
    NSString *normalized = [line precomposedStringWithCompatibilityMapping];
    static NSRegularExpression *markerRE;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        markerRE = [NSRegularExpression regularExpressionWithPattern:
                    @"(?:^|\\s)([A-Ha-h])\\s*[\\.、．\\)）:：]" options:0 error:nil];
    });
    NSArray<NSTextCheckingResult *> *matches = [markerRE matchesInString:normalized options:0 range:NSMakeRange(0, normalized.length)];
    if (matches.count < 2) return @[normalized];

    NSMutableArray<NSString *> *parts = [NSMutableArray array];
    NSRange firstRange = [matches.firstObject rangeAtIndex:1];
    if (firstRange.location > 0) {
        NSString *prefix = [[normalized substringToIndex:firstRange.location]
                            stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (prefix.length) [parts addObject:prefix];
    }
    for (NSUInteger i = 0; i < matches.count; i++) {
        NSRange letterRange = [matches[i] rangeAtIndex:1];
        NSUInteger end = (i + 1 < matches.count) ? [matches[i + 1] range].location : normalized.length;
        if (end <= letterRange.location) continue;
        NSString *segment = [[normalized substringWithRange:NSMakeRange(letterRange.location, end - letterRange.location)]
                             stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (segment.length) [parts addObject:segment];
    }
    return parts.count >= 2 ? parts : @[normalized];
}

+ (NSString *)cleanStem:(NSString *)stem {
    NSMutableString *s = [[stem precomposedStringWithCompatibilityMapping] mutableCopy];
    NSArray<NSString *> *patterns = @[
        [NSString stringWithFormat:@"[\\[\\(（【][^\\]\\)）】]{0,16}(?:%@)[^\\]\\)）】]{0,16}[\\]\\)）】]", kCXTypeKeywords],
        @"[\\(（]\\s*\\d+(?:\\.\\d+)?\\s*分\\s*[\\)）]",
        [NSString stringWithFormat:@"^\\s*(?:%@)\\s*[:：]?\\s*", kCXTypeKeywords],
    ];
    for (NSString *p in patterns) {
        NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:p options:0 error:nil];
        if (re) [re replaceMatchesInString:s options:0 range:NSMakeRange(0, s.length) withTemplate:@""];
    }
    return [s stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

+ (NSString *)normalizedText:(NSString *)text {
    if (!text.length) return @"";
    NSMutableString *s = [[text precomposedStringWithCompatibilityMapping] mutableCopy];
    NSArray<NSString *> *patterns = @[
        [NSString stringWithFormat:@"[\\[\\(（【][^\\]\\)）】]{0,16}(?:%@)[^\\]\\)）】]{0,16}[\\]\\)）】]", kCXTypeKeywords],
        @"[\\(（]\\s*\\d+(?:\\.\\d+)?\\s*分\\s*[\\)）]",
        @"[\\s\\u3000]+",
    ];
    for (NSString *p in patterns) {
        NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:p options:0 error:nil];
        if (re) [re replaceMatchesInString:s options:0 range:NSMakeRange(0, s.length) withTemplate:@""];
    }
    NSCharacterSet *strip = [NSCharacterSet characterSetWithCharactersInString:
                             @"，。、；：？！,.;:?!\"'“”‘’（）()《》<>【】[]·…—_-"];
    NSMutableString *out = [NSMutableString string];
    for (NSUInteger i = 0; i < s.length; i++) {
        unichar c = [s characterAtIndex:i];
        if ([strip characterIsMember:c]) continue;
        if ([[NSCharacterSet whitespaceAndNewlineCharacterSet] characterIsMember:c]) continue;
        [out appendFormat:@"%C", c];
    }
    return [out copy];
}

+ (CXQuestionType)detectType:(NSString *)rawStem options:(NSArray<NSString *> *)options {
    if ([rawStem rangeOfString:@"多选"].location != NSNotFound) return CXQuestionTypeMultiple;
    if ([rawStem rangeOfString:@"单选"].location != NSNotFound) return CXQuestionTypeSingle;
    if ([rawStem rangeOfString:@"判断"].location != NSNotFound) return CXQuestionTypeJudgment;
    if ([rawStem rangeOfString:@"填空"].location != NSNotFound) return CXQuestionTypeFill;
    for (NSString *kw in @[@"简答", @"论述", @"名词解释", @"计算题", @"分析题", @"问答题"]) {
        if ([rawStem rangeOfString:kw].location != NSNotFound) return CXQuestionTypeSubjective;
    }
    if (options.count >= 2) return CXQuestionTypeSingle;
    if (options.count == 0) return CXQuestionTypeFill;
    return CXQuestionTypeUnknown;
}

+ (NSString *)typeName:(CXQuestionType)type {
    switch (type) {
        case CXQuestionTypeSingle: return @"单选";
        case CXQuestionTypeMultiple: return @"多选";
        case CXQuestionTypeJudgment: return @"判断";
        case CXQuestionTypeFill: return @"填空";
        case CXQuestionTypeSubjective: return @"简答";
        default: return @"未知";
    }
}

+ (NSArray<CXQuestion *> *)parseLines:(NSArray<NSString *> *)rawLines {
    NSMutableArray<NSString *> *lines = [NSMutableArray array];
    for (NSString *raw in rawLines) {
        NSString *trimmed = [raw stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (trimmed.length) [lines addObject:trimmed];
    }

    NSMutableArray<NSMutableArray<NSString *> *> *blocks = [NSMutableArray array];
    NSMutableArray<NSNumber *> *numbers = [NSMutableArray array];
    NSMutableArray<NSString *> *current = nil;
    for (NSString *line in lines) {
        NSInteger number = 0;
        NSString *remainder = nil;
        if ([self matchQuestionStart:line number:&number remainder:&remainder]) {
            if (current) [blocks addObject:current];
            current = [NSMutableArray arrayWithObject:remainder ?: @""];
            [numbers addObject:@(number)];
        } else if (current) {
            [current addObject:line];
        }
    }
    if (current) [blocks addObject:current];

    NSRegularExpression *optRE = [self optionRegex];
    NSMutableArray<CXQuestion *> *questions = [NSMutableArray array];
    for (NSUInteger bi = 0; bi < blocks.count; bi++) {
        NSMutableArray<NSString *> *stemLines = [NSMutableArray array];
        NSMutableArray<NSString *> *options = [NSMutableArray array];
        BOOL inOptions = NO;
        for (NSString *rawLine in blocks[bi]) {
            for (NSString *line in [self splitInlineOptions:rawLine]) {
                NSTextCheckingResult *m = [optRE firstMatchInString:line options:0 range:NSMakeRange(0, line.length)];
                if (m) {
                    inOptions = YES;
                    NSString *letter = [[line substringWithRange:[m rangeAtIndex:1]] uppercaseString];
                    NSString *text = [line substringWithRange:[m rangeAtIndex:2]];
                    [options addObject:[NSString stringWithFormat:@"%@. %@", letter, text]];
                } else if (inOptions && options.count > 0) {
                    NSUInteger lastIndex = options.count - 1;
                    options[lastIndex] = [options[lastIndex] stringByAppendingFormat:@" %@", line];
                } else if (!inOptions) {
                    [stemLines addObject:line];
                }
            }
        }
        NSString *rawStem = [[stemLines componentsJoinedByString:@" "]
                             stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (!rawStem.length && options.count == 0) continue;
        NSString *stem = [self cleanStem:rawStem];
        if (stem.length < 2) continue;

        CXQuestion *q = [[CXQuestion alloc] init];
        q.number = [numbers[bi] integerValue];
        q.stem = stem;
        q.options = [options copy];
        q.type = [self detectType:rawStem options:options];
        q.typeName = [self typeName:q.type];
        q.cacheKey = [self normalizedText:stem];
        if (q.cacheKey.length) [questions addObject:q];
    }
    return questions;
}

@end
