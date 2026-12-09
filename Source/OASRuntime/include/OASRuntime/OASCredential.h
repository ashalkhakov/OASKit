#import <OASRuntime/OASAuthScheme.h>
#import <OASRuntime/OASSecretStore.h>
#import <OASRuntime/OASTransport.h>

NS_ASSUME_NONNULL_BEGIN

@class OASCredential;

/* What signing in needs of the app, told on the thread that began it. */
@protocol OASSignInDelegate <NSObject>
@optional
/* The authorization page, to open in the system's browser: it sends the
 * browser back to a page this process serves on the loopback address. */
- (void)credential:(OASCredential *)credential openSignInPage:(NSURL *)page;
/* The device flow: the user to open page (completePage has the code in it)
 * and enter code, in any browser, on any device. */
- (void)credential:(OASCredential *)credential showCode:(NSString *)code page:(NSURL *)page
      completePage:(nullable NSURL *)completePage;
@end

/* What a field of a credential holds, and so how it is entered. */
typedef NS_ENUM(NSInteger, OASCredentialFieldKind) {
  /* A line of text. */
  OASCredentialFieldText,
  /* A line of text, typed hidden. */
  OASCredentialFieldSecret,
  /* One of the field's choices. */
  OASCredentialFieldChoice,
  /* A whole number, in the field's unit. */
  OASCredentialFieldNumber,
  /* An http or https URL. */
  OASCredentialFieldURL,
  /* Several lines of text. */
  OASCredentialFieldLongText,
  /* A file's contents (NSData), kept secret. */
  OASCredentialFieldSecretFile,
  /* Headers: an array of [name, value] pairs, the values kept secret. */
  OASCredentialFieldHeaders,
};

/* One thing a credential of a type is told: its name in the settings or
 * the secrets, how it is entered, and what it means. */
@interface OASCredentialField : NSObject
- (instancetype)initWithName:(NSString *)name label:(NSString *)label kind:(OASCredentialFieldKind)kind
                        hint:(NSString *)hint required:(BOOL)required NS_DESIGNATED_INITIALIZER;
- (instancetype)init NS_UNAVAILABLE;
@property (nonatomic, readonly, copy) NSString *name;
@property (nonatomic, readonly, copy) NSString *label;
@property (nonatomic, readonly) OASCredentialFieldKind kind;
/* What it is for, and what to enter. */
@property (nonatomic, readonly, copy) NSString *hint;
@property (nonatomic, readonly, getter=isRequired) BOOL required;
/* Kept by the secret store, not in the settings. */
@property (nonatomic, readonly, getter=isSecret) BOOL secret;
/* A choice's values and their titles, the first the default. */
@property (nonatomic, copy) NSArray<NSString *> *choices;
@property (nonatomic, copy) NSArray<NSString *> *choiceTitles;
/* A short example of a value, shown in the empty field in place of the
 * hint. */
@property (nonatomic, copy, nullable) NSString *example;
/* A number's unit. */
@property (nonatomic, copy, nullable) NSString *unit;
/* A secret file kept as text (a PEM file), not as base64. */
@property (nonatomic, getter=isTextFile) BOOL textFile;
@end

/* A named, reusable way to sign in to services, chosen per service. Its
 * settings (what is not secret) are a property list kept with the project
 * or the app; its secrets are kept by its secret store, under its
 * identifier, and never in the property list. One subclass per type. */
@interface OASCredential : NSObject

/* Every type, in the order a list of them shows. */
+ (NSArray<Class> *)credentialClasses;
+ (nullable Class)credentialClassOfType:(NSString *)type;
+ (NSString *)type;
+ (NSString *)displayName;
/* What a credential of the type is told, in the order a form asks it. */
+ (NSArray<OASCredentialField *> *)fields;
+ (nullable OASCredentialField *)fieldNamed:(NSString *)name;

- (instancetype)initWithName:(NSString *)name;
/* A credential its property list describes; nil for a type there is none of. */
+ (nullable instancetype)credentialWithPropertyList:(NSDictionary *)propertyList;
/* type, identifier, name, settings. */
- (NSDictionary *)propertyList;

@property (nonatomic, readonly, copy) NSString *identifier;
@property (nonatomic, copy) NSString *name;
@property (nonatomic, readonly, copy) NSDictionary<NSString *, NSString *> *settings;
- (nullable NSString *)settingNamed:(NSString *)name;
- (void)setSetting:(nullable NSString *)value named:(NSString *)name;

/* Where its secrets are; an OASMemorySecretStore until one is given. */
@property (nonatomic, strong) id<OASSecretStoring> secretStore;
- (nullable NSString *)secretNamed:(NSString *)name;
- (void)setSecret:(nullable NSString *)value named:(NSString *)name;
/* Its secrets, and what signing in kept, forgotten. */
- (void)forgetSecrets;

/* A copy to edit: the same identifier, its settings, and its secrets in
 * memory, so that nothing is kept until it is. */
- (instancetype)draft;
/* A draft of another type: the same identifier and name, and the values
 * of the fields both types have. */
- (OASCredential *)draftOfClass:(Class)type;
/* Its secrets kept by store from now on, as they are now: what is not
 * among them is removed from it. */
- (void)moveSecretsToStore:(id<OASSecretStoring>)store;

/* A field's value: a string, NSData for a secret file, an array of
 * [name, value] pairs for headers; nil when it has none. */
- (nullable id)valueOfField:(OASCredentialField *)field;
- (void)setValue:(nullable id)value ofField:(OASCredentialField *)field;
/* What is wrong with a field's value, for its type and the others'; nil
 * when nothing is. */
- (nullable NSString *)problemOfField:(OASCredentialField *)field;
/* Whether no field has a problem. */
- (BOOL)isComplete;

/* Whether it can sign in as the scheme asks. A nil scheme is a request
 * whose description names none: the credential signs in its own way. */
- (BOOL)canServeScheme:(nullable OASAuthScheme *)scheme;
/* The request made ready to send: headers, query, signature. On the
 * sending thread, which may wait: a token is fetched or refreshed over the
 * transport there. */
- (BOOL)authorizeRequest:(NSMutableURLRequest *)request scheme:(nullable OASAuthScheme *)scheme
                  scopes:(NSArray<NSString *> *)scopes transport:(id<OASTransport>)transport error:(NSError **)error;
/* After an answer: YES when it authorized the request anew and it should
 * be sent again (a Digest challenge, an expired token refreshed). */
- (BOOL)shouldRetryRequest:(NSMutableURLRequest *)request afterResponse:(NSHTTPURLResponse *)response
                    scheme:(nullable OASAuthScheme *)scheme scopes:(NSArray<NSString *> *)scopes
                 transport:(id<OASTransport>)transport;
/* The certificate it presents: a client certificate credential's. */
- (nullable OASClientIdentity *)clientIdentity;

/* Whether it must be signed in to interactively before use. */
- (BOOL)needsSignIn;
/* Signs in as the scheme asks; the delegate is told what to show. Done is
 * called once, on a thread of its own, with nil or why it failed. */
- (void)signInForScheme:(nullable OASAuthScheme *)scheme scopes:(NSArray<NSString *> *)scopes
              transport:(id<OASTransport>)transport delegate:(nullable id<OASSignInDelegate>)delegate
                   done:(void (^)(NSError *_Nullable error))done;
- (void)cancelSignIn;
@end

/* An API key, sent where the scheme says.
 * Settings: name, in (header, query, cookie), for a request that has no scheme.
 * Secrets: key. */
@interface OASAPIKeyCredential : OASCredential
@end

/* HTTP Basic (RFC 7617). Settings: user. Secrets: password. */
@interface OASBasicCredential : OASCredential
@end

/* HTTP Digest (RFC 7616): MD5, SHA-256, their -sess forms, qop auth.
 * Settings: user. Secrets: password. */
@interface OASDigestCredential : OASCredential
/* The Authorization header answering a WWW-Authenticate challenge, with
 * this client nonce and count; nil for a challenge it cannot answer. */
- (nullable NSString *)authorizationForRequest:(NSURLRequest *)request challenge:(NSString *)challenge
                                        cnonce:(NSString *)cnonce count:(NSUInteger)count;
@end

/* A bearer token (RFC 6750). Secrets: token. */
@interface OASBearerCredential : OASCredential
@end

/* Headers of one's own: settings header names, secrets their values.
 * Settings: headers (the names, one per line). Secrets: one per name. */
@interface OASHeaderCredential : OASCredential
@end

/* OAuth 1.0a (RFC 5849): HMAC-SHA1, HMAC-SHA256, RSA-SHA1, PLAINTEXT.
 * Settings: consumerKey, signatureMethod, realm.
 * Secrets: consumerSecret, token, tokenSecret, privateKey (PEM, for RSA-SHA1). */
@interface OASOAuth1Credential : OASCredential
/* The request signed with this timestamp and nonce. */
- (BOOL)signRequest:(NSMutableURLRequest *)request timestamp:(NSString *)timestamp nonce:(NSString *)nonce
              error:(NSError **)error;
@end

/* OAuth 2 (RFC 6749): the authorization code flow with PKCE (RFC 7636),
 * client credentials, password, the device flow (RFC 8628), implicit;
 * tokens refreshed when they run out or are refused.
 * Settings: flow (an OASFlow… name; empty: the scheme's first that can
 * be used), clientId, scope (extra, space-separated), clientAuthentication
 * (basic, the default, or body), authorizationURL, tokenURL,
 * deviceAuthorizationURL (for a service without a description, or to
 * override it), audience, user (for the password flow).
 * Secrets: clientSecret, password; kept: accessToken, refreshToken, expires, idToken. */
@interface OASOAuth2Credential : OASCredential
/* The scopes a request asks for: the requirement's, and the setting's. */
- (NSArray<NSString *> *)scopesFor:(NSArray<NSString *> *)required;
@end

/* OpenID Connect: OAuth 2's authorization code flow (or the device flow),
 * its endpoints from the issuer's discovery document, openid always asked.
 * Settings: those of OAuth 2, and issuer (when the scheme has no URL). */
@interface OASOpenIDCredential : OASOAuth2Credential
/* The ID token's claims, read (not verified: it came from the token endpoint over TLS). */
- (nullable NSDictionary *)claims;
@end

/* A client certificate (mutual TLS). Secrets: pkcs12 (base64), password. */
@interface OASClientCertificateCredential : OASCredential
@end

/* AWS Signature Version 4.
 * Settings: accessKeyId, region, service.
 * Secrets: secretAccessKey, sessionToken. */
@interface OASAWSCredential : OASCredential
/* The request signed as at date. */
- (BOOL)signRequest:(NSMutableURLRequest *)request at:(NSDate *)date error:(NSError **)error;
@end

/* A JSON Web Token made and signed for each request, sent as a bearer
 * token: HS256, HS384, HS512 (secret), RS256, RS384, RS512, ES256, ES384
 * (privateKey, PEM).
 * Settings: algorithm, keyId, issuer, subject, audience, lifetime (seconds,
 * 300 by default), claims (more, as a JSON object).
 * Secrets: secret, privateKey. */
@interface OASJWTCredential : OASCredential
/* The token for a moment. */
- (nullable NSString *)tokenAt:(NSDate *)date error:(NSError **)error;
@end

NS_ASSUME_NONNULL_END
