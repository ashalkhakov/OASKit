#import <OASRuntime/OASParameterStyle.h>

NS_ASSUME_NONNULL_BEGIN

/* One part of a multipart/form-data body. */
@interface OASBodyPart : NSObject
+ (instancetype)partNamed:(NSString *)name text:(NSString *)text;
+ (instancetype)partNamed:(NSString *)name data:(NSData *)data fileName:(nullable NSString *)fileName
              contentType:(nullable NSString *)contentType;
@property (nonatomic, readonly, copy) NSString *name;
@property (nonatomic, readonly, copy) NSData *data;
@property (nonatomic, readonly, copy, nullable) NSString *fileName;
@property (nonatomic, readonly, copy, nullable) NSString *contentType;
@property (nonatomic, copy) NSDictionary<NSString *, NSString *> *headers;
/* A form's fields as parts, by name: data as a file (application/octet-
 * stream), strings and numbers as text, other JSON values as JSON. Nil,
 * and why, for a value none of those. */
+ (nullable NSArray<OASBodyPart *> *)partsWithFields:(NSDictionary<NSString *, id> *)fields error:(NSError **)error;
@end

/* A call of one operation: its method, its path with the parameters in
 * it, its query, headers, cookies and body, and the security it asks for.
 * Built by the generated client, or from a description's operation. */
@interface OASRequest : NSObject <NSCopying>

+ (instancetype)requestWithMethod:(NSString *)method path:(NSString *)path;

@property (nonatomic, readonly, copy) NSString *method;
@property (nonatomic, readonly, copy) NSString *path;        /* the template: /pets/{petId} */
@property (nonatomic, copy, nullable) NSString *operationId;
/* The security requirements, any one of which will do: each the names of
 * the schemes it needs and the scopes it needs of each. Empty: none. */
@property (nonatomic, copy) NSArray<NSDictionary<NSString *, NSArray<NSString *> *> *> *security;
@property (nonatomic, copy, nullable) NSData *body;
@property (nonatomic, copy, nullable) NSString *contentType;
@property (nonatomic) NSTimeInterval timeout;            /* 0: the transport's */

/* NO, with the error, for a value the style cannot carry. */
- (BOOL)setValue:(nullable id)value forPathParameter:(NSString *)name style:(OASParameterStyle)style
         explode:(BOOL)explode error:(NSError **)error;
- (BOOL)addValue:(nullable id)value forQueryParameter:(NSString *)name style:(OASParameterStyle)style
         explode:(BOOL)explode allowReserved:(BOOL)allowReserved error:(NSError **)error;
- (BOOL)setValue:(nullable id)value forHeader:(NSString *)name explode:(BOOL)explode error:(NSError **)error;
- (BOOL)addValue:(nullable id)value forCookie:(NSString *)name explode:(BOOL)explode error:(NSError **)error;
/* A query pair, header or cookie as it is: a credential's. */
- (void)addQueryName:(NSString *)name value:(NSString *)value;
- (void)setHeaderValue:(nullable NSString *)value forName:(NSString *)name;
- (void)addCookieName:(NSString *)name value:(NSString *)value;

- (BOOL)setJSONBody:(id)value error:(NSError **)error;
- (void)setFormBody:(NSDictionary<NSString *, id> *)fields;
- (void)setMultipartBody:(NSArray<OASBodyPart *> *)parts;

@property (nonatomic, readonly) NSArray<NSString *> *queryPairs;
@property (nonatomic, readonly) NSDictionary<NSString *, NSString *> *headers;
- (nullable NSString *)valueForHeader:(NSString *)name;
/* The path with its parameters in; a {name} with no value stays. */
@property (nonatomic, readonly) NSString *resolvedPath;
/* Names in the path with no value. */
@property (nonatomic, readonly) NSArray<NSString *> *missingPathParameters;

/* The request against a server (its URL, which may itself have a path). */
- (NSURL *)URLWithBaseURL:(NSURL *)baseURL;
- (NSMutableURLRequest *)URLRequestWithBaseURL:(NSURL *)baseURL;
@end

@interface NSURLRequest (OASCurl)
/* The request as a curl command line, quoted for a POSIX shell. */
- (NSString *)oas_curlCommand;
@end

NS_ASSUME_NONNULL_END
