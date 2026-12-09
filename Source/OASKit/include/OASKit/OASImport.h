#import <OASKit/OASDocument.h>
#import <OASKit/OASRequestFile.h>
#import <OASRuntime/OASCredential.h>

NS_ASSUME_NONNULL_BEGIN

/* What another tool's file is. */
typedef NS_ENUM(NSInteger, OASCollectionFormat) {
  OASCollectionFormatUnknown,
  /* A Postman collection, v2.0 or v2.1. */
  OASCollectionFormatPostman,
  /* A Postman environment. */
  OASCollectionFormatPostmanEnvironment,
  /* An Insomnia export, v4. */
  OASCollectionFormatInsomnia,
  /* An HTTP Archive (HAR 1.2): a browser's recording. */
  OASCollectionFormatHAR,
  /* A curl command line. */
  OASCollectionFormatCurl,
};

/* A variable of a collection or an environment: its value, and whether it
 * is a secret (it goes to a credential, never to a file). */
@interface OASCollectionVariable : NSObject
- (instancetype)initWithName:(NSString *)name value:(NSString *)value secret:(BOOL)secret NS_DESIGNATED_INITIALIZER;
- (instancetype)init NS_UNAVAILABLE;
@property (nonatomic, readonly, copy) NSString *name;
@property (nonatomic, readonly, copy) NSString *value;
@property (nonatomic, readonly, getter=isSecret) BOOL secret;
@end

/* How a captured request signs in, as its tool has it: Postman's types
 * (apikey, bearer, basic, digest, oauth1, oauth2, awsv4, jwt, noauth) and
 * their settings, their values with variables in them as written. */
@interface OASCapturedAuth : NSObject
- (instancetype)initWithType:(NSString *)type settings:(NSDictionary<NSString *, NSString *> *)settings NS_DESIGNATED_INITIALIZER;
- (instancetype)init NS_UNAVAILABLE;
@property (nonatomic, readonly, copy) NSString *type;
@property (nonatomic, readonly, copy) NSDictionary<NSString *, NSString *> *settings;
@end

/* An answer kept with a captured request: an example of its response. */
@interface OASCapturedResponse : NSObject
@property (nonatomic) NSInteger status;
@property (nonatomic, copy, nullable) NSString *name;
@property (nonatomic, copy, nullable) NSString *mediaType;
@property (nonatomic, copy, nullable) NSString *body;
@end

/* A request as another tool keeps it: where it is in the collection, its
 * method and URL (variables in them as written, {{name}}; a path's :name
 * segments its path variables), its headers, query and body. */
@interface OASCapturedRequest : NSObject
@property (nonatomic, copy) NSString *name;
/* The folders it is in, outermost first. */
@property (nonatomic, copy) NSArray<NSString *> *folders;
@property (nonatomic, copy, nullable) NSString *descriptionText;
@property (nonatomic, copy) NSString *method;
/* Without its query. */
@property (nonatomic, copy) NSString *url;
/* [name, value] pairs, in order. */
@property (nonatomic, copy) NSArray<NSArray<NSString *> *> *query;
@property (nonatomic, copy) NSArray<NSArray<NSString *> *> *headers;
/* Path variables' values, by name. */
@property (nonatomic, copy) NSDictionary<NSString *, NSString *> *pathVariables;
/* The body's media type, and its text; a form's fields as pairs instead. */
@property (nonatomic, copy, nullable) NSString *mediaType;
@property (nonatomic, copy, nullable) NSString *body;
@property (nonatomic, copy, nullable) NSArray<NSArray<NSString *> *> *formFields;
/* nil: its folder's, else the collection's. */
@property (nonatomic, strong, nullable) OASCapturedAuth *auth;
@property (nonatomic, copy) NSArray<OASCapturedResponse *> *responses;
@end

/* What another tool keeps: its requests, its variables, its folders'
 * descriptions; read from its file (making is the class's). */
@interface OASCollection : NSObject

/* What the bytes are; OASCollectionFormatUnknown for none of them. */
+ (OASCollectionFormat)formatOfData:(NSData *)data;
/* What a file asks to choose, and among what: a HAR file's hosts, the
 * most requested first; an Insomnia export's environments. Nil when it
 * asks nothing. */
+ (nullable NSString *)choiceLabelOfData:(NSData *)data;
+ (NSArray<NSString *> *)choicesInData:(NSData *)data;
/* A file of any format but an environment's, with what is chosen (nil:
 * the first choice). Nil, and why, for one that cannot be read. */
+ (nullable instancetype)collectionWithData:(NSData *)data choice:(nullable NSString *)choice error:(NSError **)error;
+ (nullable instancetype)collectionWithPostmanData:(NSData *)data error:(NSError **)error;
/* A Postman environment's variables. */
+ (nullable NSArray<OASCollectionVariable *> *)variablesInPostmanEnvironment:(NSData *)data error:(NSError **)error;

@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy, nullable) NSString *descriptionText;
@property (nonatomic) OASCollectionFormat format;
@property (nonatomic, copy) NSArray<OASCapturedRequest *> *requests;
@property (nonatomic, copy) NSArray<OASCollectionVariable *> *variables;
/* Folders' descriptions, by name. */
@property (nonatomic, copy) NSDictionary<NSString *, NSString *> *folderDescriptions;
@property (nonatomic, strong, nullable) OASCapturedAuth *auth;

/* Its variables with an environment's over them. */
- (void)addVariables:(NSArray<OASCollectionVariable *> *)variables;

@end

@interface OASCollection (OASInsomnia)
/* Its base environment's variables, and the environment chosen's over them. */
+ (nullable instancetype)collectionWithInsomniaData:(NSData *)data environment:(nullable NSString *)environment error:(NSError **)error;
@end

@interface OASCollection (OASHAR)
/* The page's own requests (fetch and XHR) to the host; a request file for
 * each operation, the first of its requests. */
+ (nullable instancetype)collectionWithHARData:(NSData *)data host:(nullable NSString *)host error:(NSError **)error;
@end

@interface OASCollection (OASCurl)
/* The command's request: its method, URL, headers, cookies, data or form,
 * and user (Basic, --digest, --aws-sigv4, --oauth2-bearer). */
+ (nullable instancetype)collectionWithCurlCommand:(NSString *)command error:(NSError **)error;
@end

/* A request file and where it is, under a service's folder
 * ("Pets/List pets.oasreq"). */
@interface OASNamedRequest : NSObject
@property (nonatomic, copy) NSString *path;
@property (nonatomic, strong) OASRequestFile *file;
@end

/* A collection made into a description: the description, the URL its
 * requests go to, a request file each, and a credential for each security
 * scheme its requests sign in with (its secrets in memory, to be moved to
 * a store). */
@interface OASImport : NSObject
@property (nonatomic, readonly) OASDocument *document;
@property (nonatomic, readonly, copy) NSURL *baseURL;
@property (nonatomic, readonly, copy) NSArray<OASNamedRequest *> *requests;
/* By security scheme name. */
@property (nonatomic, readonly, copy) NSDictionary<NSString *, OASCredential *> *credentials;
@end

@interface OASCollection (OASDescribing)
/* Itself as a new description (OpenAPI 3.1): the server its requests go
 * to; a path for each, :name and {{name}} segments its path parameters
 * (and, in a recording, numbers and UUIDs); an operation for each method
 * and path, tagged by its folder, its query, header and cookie
 * parameters, its body's schema from its example, its answers'; a security
 * scheme for each way of signing in, and for a header, query or cookie
 * value that is a secret. Its requests' files are named service's. Nil,
 * and why, when anything it has cannot be: a variable no one gives, a
 * file sent, a way of signing in there is no scheme for. */
- (nullable OASImport *)importAsService:(NSString *)service format:(OASFormat)format error:(NSError **)error;
/* Its requests made of a description: those of its operations that match
 * them (a {name} segment matching any), the others added to it. */
- (nullable OASImport *)importIntoDocument:(OASDocument *)document baseURL:(NSURL *)baseURL
                                   service:(NSString *)service error:(NSError **)error;
@end

@interface OASDocument (OASPostman)
/* It as a Postman collection (v2.1): a folder per tag, an item per request
 * file (else one per operation, its parameters' samples in it), the base
 * URL a variable, its security schemes' ways of signing in, their secrets
 * variables to fill in. */
- (NSData *)postmanCollectionNamed:(NSString *)name baseURL:(nullable NSURL *)baseURL
                          requests:(NSArray<OASNamedRequest *> *)requests;
@end

NS_ASSUME_NONNULL_END
