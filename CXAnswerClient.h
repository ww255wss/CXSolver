#import <Foundation/Foundation.h>
#import "CXQuestionParser.h"

NS_ASSUME_NONNULL_BEGIN

@interface CXAnswerClient : NSObject
@property (nonatomic, copy, readonly) NSString *baseURL;
- (instancetype)initWithBaseURL:(NSString *)baseURL;
- (void)searchQuestion:(CXQuestion *)question
            completion:(void (^)(NSDictionary * _Nullable result, NSError * _Nullable error))completion;
@end

NS_ASSUME_NONNULL_END
