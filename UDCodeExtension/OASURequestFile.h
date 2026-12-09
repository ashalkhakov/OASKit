#import <Foundation/Foundation.h>
#import <OASKit/OASKit.h>

NS_ASSUME_NONNULL_BEGIN

/* An .oasreq file: a request to one of a description's operations, as the
 * builder edits it. Its text is JSON:
 *
 *   { "service" : "Petstore", "operation" : "listPets",
 *     "values" : { "limit" : "10" }, "mediaType" : "application/json",
 *     "body" : "{ … }" }
 *
 * Values and the body are kept as typed; they are read as their schemas'
 * types when the request is made. */
@interface OASURequestFile : NSObject <NSCopying>

/* The file of data; an empty file is an empty request. Nil, and why, for
 * data that is not one. */
+ (nullable instancetype)fileWithData:(NSData *)data error:(NSError **)error;
/* A request to the operation, set up: its parameters' samples where they
 * have one, its body a sample of its first media type's schema. */
+ (instancetype)fileForOperation:(OASOperation *)operation service:(nullable NSString *)service;

@property (nonatomic, copy, nullable) NSString *serviceName;
@property (nonatomic, copy, nullable) NSString *operationId;
/* Parameters' values as typed, by name. */
@property (nonatomic, copy) NSDictionary<NSString *, NSString *> *values;
@property (nonatomic, copy, nullable) NSString *mediaType;
@property (nonatomic, copy) NSString *bodyText;

/* Its text: JSON, its keys sorted, indented. */
- (NSString *)text;

/* Its operation in the description; nil when there is none of its id. */
- (nullable OASOperation *)operationIn:(OASDocument *)document;
/* The request it makes of the description: its values and body read as
 * their schemas' types. Nil, and why, when its operation is not there, a
 * value does not read, or a required one is missing. */
- (nullable OASRequest *)requestIn:(OASDocument *)document error:(NSError **)error;

@end

NS_ASSUME_NONNULL_END
