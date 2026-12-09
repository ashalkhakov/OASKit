#import <OASRuntime/OASParameterStyle.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, OASAuthSchemeType) {
  OASAuthSchemeAPIKey,
  OASAuthSchemeHTTP,
  OASAuthSchemeOAuth2,
  OASAuthSchemeOpenIDConnect,
  OASAuthSchemeMutualTLS
};

OASRUNTIME_EXPORT NSString *const OASFlowImplicit;              /* "implicit" */
OASRUNTIME_EXPORT NSString *const OASFlowPassword;              /* "password" */
OASRUNTIME_EXPORT NSString *const OASFlowClientCredentials;     /* "clientCredentials" */
OASRUNTIME_EXPORT NSString *const OASFlowAuthorizationCode;     /* "authorizationCode" */
OASRUNTIME_EXPORT NSString *const OASFlowDeviceAuthorization;   /* "deviceAuthorization" */

/* One OAuth 2 flow a service offers. */
@interface OASAuthFlow : NSObject
+ (instancetype)flowWithAuthorizationURL:(nullable NSURL *)authorizationURL tokenURL:(nullable NSURL *)tokenURL
                              refreshURL:(nullable NSURL *)refreshURL scopes:(NSDictionary<NSString *, NSString *> *)scopes;
@property (nonatomic, readonly, copy, nullable) NSURL *authorizationURL;   /* for the device flow, its device authorization URL */
@property (nonatomic, readonly, copy, nullable) NSURL *tokenURL;
@property (nonatomic, readonly, copy, nullable) NSURL *refreshURL;
@property (nonatomic, readonly, copy) NSDictionary<NSString *, NSString *> *scopes;
@end

/* How a service says it is signed in to: a description's security scheme,
 * as the runtime has it. */
@interface OASAuthScheme : NSObject
+ (instancetype)APIKeyNamed:(NSString *)name in:(OASParameterLocation)location;
/* scheme: basic, bearer, digest, or any other HTTP authentication scheme. */
+ (instancetype)HTTPWithScheme:(NSString *)scheme bearerFormat:(nullable NSString *)bearerFormat;
/* flows: by OASFlow… name. */
+ (instancetype)OAuth2WithFlows:(NSDictionary<NSString *, OASAuthFlow *> *)flows;
+ (instancetype)openIDConnectWithURL:(NSURL *)URL;
+ (instancetype)mutualTLS;

@property (nonatomic, readonly) OASAuthSchemeType type;
@property (nonatomic, readonly, copy, nullable) NSString *name;          /* an API key's */
@property (nonatomic, readonly) OASParameterLocation location;           /* an API key's */
@property (nonatomic, readonly, copy, nullable) NSString *scheme;        /* HTTP's, lowercased */
@property (nonatomic, readonly, copy, nullable) NSString *bearerFormat;
@property (nonatomic, readonly, copy) NSDictionary<NSString *, OASAuthFlow *> *flows;
@property (nonatomic, readonly, copy, nullable) NSURL *openIDConnectURL;
@end

NS_ASSUME_NONNULL_END
