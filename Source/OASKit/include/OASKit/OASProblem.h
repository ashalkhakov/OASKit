#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@class OASObject;

typedef NS_ENUM(NSInteger, OASProblemSeverity) {
  OASProblemError,
  OASProblemWarning
};

/* Something wrong with a description: where it is in the text read (line
 * and column from 1; 0 for what was made since), and the object it is
 * about. */
@interface OASProblem : NSObject

+ (instancetype)problemWithMessage:(NSString *)message
                          severity:(OASProblemSeverity)severity
                              line:(NSUInteger)line
                            column:(NSUInteger)column;
+ (instancetype)problemWithMessage:(NSString *)message
                          severity:(OASProblemSeverity)severity
                            object:(nullable OASObject *)object;

@property (nonatomic, readonly, copy) NSString *message;
@property (nonatomic, readonly) OASProblemSeverity severity;
@property (nonatomic, readonly) NSUInteger line;
@property (nonatomic, readonly) NSUInteger column;
@property (nonatomic, readonly, weak, nullable) OASObject *object;

/* "3:7: error: message", as a compiler says it. */
- (NSString *)description;

@end

NS_ASSUME_NONNULL_END
