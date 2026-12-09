#import <OASKit/OASModel.h>
#import <OASKit/OASDocument.h>
#import <OASRuntime/OASRuntime.h>

NS_ASSUME_NONNULL_BEGIN

/* A description's operations called: what the editor's requests and the
 * generator's client are made of. */
@interface OASOperation (OASCalling)
/* Its parameters with the path item's, references resolved, its own over
 * the path item's of the same name and place. */
- (NSArray<OASParameter *> *)effectiveParameters;
/* Its security, else the description's. */
- (NSArray<NSDictionary<NSString *, NSArray<NSString *> *> *> *)effectiveSecurity;
/* The servers it is called on: its own, else its path item's, else the description's. */
- (NSArray<OASServer *> *)effectiveServers;
/* The names of required parameters values has none for, and "body" for a
 * required body there is none of. */
- (NSArray<NSString *> *)missingValuesIn:(NSDictionary<NSString *, id> *)values body:(nullable id)body;
/* A call with these values, by parameter name, and this body (JSON for a
 * JSON media type, a dictionary for a form, NSData or NSString else), in
 * mediaType (nil: the request body's first). Nil, and why, when a value
 * cannot be carried or a required one is missing. */
- (nullable OASRequest *)requestWithValues:(NSDictionary<NSString *, id> *)values body:(nullable id)body
                                 mediaType:(nullable NSString *)mediaType error:(NSError **)error;
@end

@interface OASServer (OASCalling)
/* Its URL with its variables: the values given, else their defaults. */
- (nullable NSURL *)URLWithVariables:(nullable NSDictionary<NSString *, NSString *> *)variables;
@end

@interface OASSecurityScheme (OASCalling)
/* The runtime's form of it; nil for a scheme that names no type the
 * runtime knows. */
- (nullable OASAuthScheme *)authScheme;
@end

@interface OASSchema (OASCalling)
/* A value typed as text, read as the schema's type: a number, true or
 * false, an array's items separated by commas, an object as JSON, else the
 * text. Nil, and why, for text that is not one. */
- (nullable id)valueOfText:(NSString *)text error:(NSError **)error;
/* A value of it to begin with: its example, else its default, its first
 * enumerated value or its constant, else one of its type (an object of its
 * properties' samples, an array of one item's). */
- (nullable id)sampleValue;
@end

@interface OASDocument (OASCalling)
/* Its security schemes in the runtime's form, by name. */
- (NSDictionary<NSString *, OASAuthScheme *> *)authSchemes;
@end

NS_ASSUME_NONNULL_END
