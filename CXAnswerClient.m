#import "CXAnswerClient.h"

static NSString *CXDecodeEntities(NSString *input) {
    if (!input.length) return @"";
    NSDictionary<NSString *, NSString *> *map = @{
        @"&nbsp;": @" ", @"&amp;": @"&", @"&lt;": @"<", @"&gt;": @">",
        @"&quot;": @"\"", @"&#39;": @"'", @"&ensp;": @" ", @"&emsp;": @" ",
        @"&ldquo;": @"“", @"&rdquo;": @"”", @"&hellip;": @"…", @"&mdash;": @"—",
    };
    NSString *s = input;
    for (NSString *key in map) {
        s = [s stringByReplacingOccurrencesOfString:key withString:map[key]];
    }
    return s;
}

static NSString *CXStripHTML(NSString *html) {
    if (!html.length) return @"";
    NSMutableString *s = [html mutableCopy];
    NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:@"(?is)<(script|style)[^>]*>.*?</\\1>"
                                                                       options:0 error:nil];
    [re replaceMatchesInString:s options:0 range:NSMakeRange(0, s.length) withTemplate:@" "];
    re = [NSRegularExpression regularExpressionWithPattern:@"(?s)<[^>]+>" options:0 error:nil];
    [re replaceMatchesInString:s options:0 range:NSMakeRange(0, s.length) withTemplate:@" "];
    s = [CXDecodeEntities(s) mutableCopy];
    re = [NSRegularExpression regularExpressionWithPattern:@"[\\s\\u3000]+" options:0 error:nil];
    [re replaceMatchesInString:s options:0 range:NSMakeRange(0, s.length) withTemplate:@" "];
    return [s stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

static NSString *CXNormalizeAnswer(NSString *value, NSString *qtype) {
    if (!value.length) return nil;
    NSString *v = [[value precomposedStringWithCompatibilityMapping] uppercaseString];
    v = [[v componentsSeparatedByCharactersInSet:
          [NSCharacterSet characterSetWithCharactersInString:@",，、 "]] componentsJoinedByString:@""];
    if (!v.length) return nil;
    NSRegularExpression *letters = [NSRegularExpression regularExpressionWithPattern:@"^[A-H]{1,8}$" options:0 error:nil];
    if ([letters firstMatchInString:v options:0 range:NSMakeRange(0, v.length)]) {
        NSMutableArray<NSString *> *chars = [NSMutableArray array];
        for (NSUInteger i = 0; i < v.length; i++) {
            NSString *c = [v substringWithRange:NSMakeRange(i, 1)];
            if (![chars containsObject:c]) [chars addObject:c];
        }
        [chars sortUsingSelector:@selector(compare:)];
        return [chars componentsJoinedByString:@""];
    }
    NSArray<NSString *> *truthy = @[@"对", @"正确", @"√", @"是"];
    NSArray<NSString *> *falsy = @[@"错", @"错误", @"×", @"否"];
    if ([truthy containsObject:v]) return @"正确";
    if ([falsy containsObject:v]) return @"错误";
    return v.length <= 60 ? v : nil;
}

static NSString *CXExtractAnswer(NSString *text, NSString *qtype) {
    if (!text.length) return nil;
    NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:
        @"(?:正确答案|参考答案|标准答案|答案|【答案】)\\s*[：:\\]】]?\\s*([A-HＡ-Ｈ](?:[,，、\\s]*[A-HＡ-Ｈ]){0,7}|正确|错误|对|错|√|×)"
        options:0 error:nil];
    NSTextCheckingResult *m = [re firstMatchInString:text options:0 range:NSMakeRange(0, text.length)];
    if (m) {
        NSString *v = [text substringWithRange:[m rangeAtIndex:1]];
        NSString *n = CXNormalizeAnswer(v, qtype);
        if (n) return n;
    }
    re = [NSRegularExpression regularExpressionWithPattern:@"(?:故选|应选|本题选|选择)\\s*[：:]?\\s*([A-H]{1,8})"
                                                  options:0 error:nil];
    m = [re firstMatchInString:text options:0 range:NSMakeRange(0, text.length)];
    if (m) {
        NSString *n = CXNormalizeAnswer([text substringWithRange:[m rangeAtIndex:1]], qtype);
        if (n) return n;
    }
    return nil;
}

@implementation CXAnswerClient

- (instancetype)initWithBaseURL:(NSString *)baseURL {
    if ((self = [super init])) {
        _baseURL = [(baseURL.length ? baseURL : @"on-device") copy];
    }
    return self;
}

- (void)searchQuestion:(CXQuestion *)question
            completion:(void (^)(NSDictionary *, NSError *))completion {
    NSString *stem = question.stem ?: @"";
    if (!stem.length) {
        if (completion) completion(@{@"answers": @[], @"web": @[]}, nil);
        return;
    }
    NSString *shortStem = stem.length > 80 ? [stem substringToIndex:80] : stem;
    NSString *query = [NSString stringWithFormat:@"%@ 答案", shortStem];

    NSURLComponents *comp = [NSURLComponents componentsWithString:@"https://cn.bing.com/search"];
    comp.queryItems = @[
        [NSURLQueryItem queryItemWithName:@"q" value:query],
        [NSURLQueryItem queryItemWithName:@"setlang" value:@"zh-hans"],
        [NSURLQueryItem queryItemWithName:@"cc" value:@"CN"],
        [NSURLQueryItem queryItemWithName:@"count" value:@"10"],
    ];
    NSURL *url = comp.URL;
    if (!url) {
        if (completion) completion(nil, [NSError errorWithDomain:@"CXSolver" code:-1
                                                        userInfo:@{NSLocalizedDescriptionKey: @"搜索地址无效"}]);
        return;
    }

    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url
                                                       cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                                                   timeoutInterval:12.0];
    req.HTTPMethod = @"GET";
    [req setValue:@"Mozilla/5.0 (iPhone; CPU iPhone OS 16_6 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/16.6 Mobile/15E148 Safari/604.1"
        forHTTPHeaderField:@"User-Agent"];
    [req setValue:@"zh-CN,zh;q=0.9" forHTTPHeaderField:@"Accept-Language"];

    NSURLSessionDataTask *task = [[NSURLSession sharedSession] dataTaskWithRequest:req
        completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
            if (error) {
                if (completion) completion(nil, error);
                return;
            }
            NSString *html = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
            if (!html.length) {
                if (completion) completion(@{@"answers": @[], @"web": @[]}, nil);
                return;
            }

            NSRegularExpression *blockRE = [NSRegularExpression regularExpressionWithPattern:
                @"(?is)<li[^>]*class=\"[^\"]*b_algo[^\"]*\"[^>]*>.*?</li>" options:0 error:nil];
            NSArray<NSTextCheckingResult *> *blocks = [blockRE matchesInString:html options:0
                                                                         range:NSMakeRange(0, html.length)];
            NSMutableArray<NSString *> *texts = [NSMutableArray array];
            if (blocks.count > 0) {
                for (NSTextCheckingResult *m in blocks) {
                    NSString *t = CXStripHTML([html substringWithRange:m.range]);
                    if (t.length) [texts addObject:t];
                }
            } else {
                NSString *t = CXStripHTML(html);
                if (t.length) [texts addObject:t];
            }

            NSCountedSet *counts = [NSCountedSet set];
            NSMutableDictionary<NSString *, NSString *> *evidence = [NSMutableDictionary dictionary];
            NSMutableArray<NSDictionary *> *web = [NSMutableArray array];
            for (NSString *t in texts) {
                NSString *cand = CXExtractAnswer(t, question.typeName ?: @"");
                if (cand) {
                    [counts addObject:cand];
                    if (!evidence[cand]) evidence[cand] = t.length > 120 ? [t substringToIndex:120] : t;
                }
                if (web.count < 8) {
                    NSString *snippet = t.length > 140 ? [t substringToIndex:140] : t;
                    [web addObject:@{@"title": @"", @"snippet": snippet ?: @"", @"url": @""}];
                }
            }

            NSArray<NSString *> *unique = [[counts allObjects] sortedArrayUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
                NSUInteger ca = [counts countForObject:a], cb = [counts countForObject:b];
                if (ca == cb) return [a compare:b];
                return ca > cb ? NSOrderedAscending : NSOrderedDescending;
            }];
            NSMutableArray<NSDictionary *> *answers = [NSMutableArray array];
            for (NSString *cand in unique) {
                NSUInteger c = [counts countForObject:cand];
                [answers addObject:@{
                    @"answer": cand,
                    @"source": @"bing",
                    @"score": @(MIN(95.0, 55.0 + (double)c * 12.0)),
                    @"detail": evidence[cand] ?: @"",
                }];
                if (answers.count >= 3) break;
            }
            if (completion) {
                completion(@{@"normalized": stem, @"answers": answers, @"web": web}, nil);
            }
        }];
    [task resume];
}

@end
