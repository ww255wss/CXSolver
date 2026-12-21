#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, CXQuestionType) {
    CXQuestionTypeUnknown = 0,
    CXQuestionTypeSingle,
    CXQuestionTypeMultiple,
    CXQuestionTypeJudgment,
    CXQuestionTypeFill,
    CXQuestionTypeSubjective,
};

@interface CXQuestion : NSObject
@property (nonatomic, assign) NSInteger number;
@property (nonatomic, copy) NSString *stem;
@property (nonatomic, copy) NSArray<NSString *> *options;
@property (nonatomic, assign) CXQuestionType type;
@property (nonatomic, copy) NSString *typeName;
@property (nonatomic, copy) NSString *cacheKey;
@end

@interface CXQuestionParser : NSObject
+ (NSArray<NSString *> *)recognizeLinesInImage:(UIImage *)image;
+ (NSArray<CXQuestion *> *)parseLines:(NSArray<NSString *> *)lines;
+ (NSString *)normalizedText:(NSString *)text;
@end

NS_ASSUME_NONNULL_END
