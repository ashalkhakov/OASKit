#import <Foundation/Foundation.h>
#import <OASRuntime/OASRuntime.h>

NS_ASSUME_NONNULL_BEGIN

/* An answer a fake service gives. */
@interface OASFakeAnswer : NSObject
+ (instancetype)status:(NSInteger)status JSON:(nullable id)JSON;
+ (instancetype)status:(NSInteger)status headers:(NSDictionary<NSString *, NSString *> *)headers body:(nullable NSData *)body;
@property (nonatomic) NSInteger status;
@property (nonatomic, copy) NSDictionary<NSString *, NSString *> *headers;
@property (nonatomic, copy) NSData *body;
@end

/* A transport that answers from a block, and keeps what it was sent. */
@interface OASFakeTransport : NSObject <OASTransport>
- (instancetype)initWithAnswer:(OASFakeAnswer *(^)(NSURLRequest *request, NSUInteger index))answer;
@property (nonatomic, readonly) NSArray<NSURLRequest *> *requests;
@end

/* A form body's fields. */
NSDictionary<NSString *, NSString *> *OASFakeFormFields(NSURLRequest *request);

NS_ASSUME_NONNULL_END
