#import <OASRuntime/OASRequest.h>
#import <OASRuntime/OASCredential.h>

NS_ASSUME_NONNULL_BEGIN

@class OASClient;

/* A service to call: where it is, how it is signed in to, the credential
 * chosen for each of its schemes. */
@interface OASService : NSObject
- (instancetype)initWithBaseURL:(NSURL *)baseURL NS_DESIGNATED_INITIALIZER;
- (instancetype)init NS_UNAVAILABLE;
@property (nonatomic, copy) NSURL *baseURL;
/* The description's security schemes, by name. */
@property (nonatomic, copy) NSDictionary<NSString *, OASAuthScheme *> *schemes;
- (void)setCredential:(nullable OASCredential *)credential forScheme:(NSString *)scheme;
- (nullable OASCredential *)credentialForScheme:(NSString *)scheme;
@property (nonatomic, readonly) NSDictionary<NSString *, OASCredential *> *credentials;
/* For requests whose description names no security. */
@property (nonatomic, strong, nullable) OASCredential *credential;
/* Sent with every request. */
@property (nonatomic, copy) NSDictionary<NSString *, NSString *> *headers;
@property (nonatomic, strong) id<OASTransport> transport;     /* OASDefaultTransport() */
@end

/* Told of every exchange, as it finishes, on the thread that sent it. */
@protocol OASClientObserver <NSObject>
- (void)client:(OASClient *)client didFinishExchange:(OASExchange *)exchange;
@end

/* Sends a service's requests with the credentials their security asks for,
 * sends again what may be (a refused token refreshed, a Digest challenge
 * met, 429 and 503 after Retry-After, a failed connection of an idempotent
 * request), and answers. */
@interface OASClient : NSObject
- (instancetype)initWithService:(OASService *)service NS_DESIGNATED_INITIALIZER;
- (instancetype)init NS_UNAVAILABLE;
@property (nonatomic, readonly) OASService *service;
@property (nonatomic) NSUInteger maxRetries;                 /* 2 */
@property (nonatomic) NSTimeInterval maxRetryDelay;          /* 30 s */
@property (nonatomic, weak, nullable) id<OASClientObserver> observer;

/* The request made ready to send: the service's URL and headers, the
 * credentials of the first security requirement that can be met. */
- (nullable NSMutableURLRequest *)URLRequestFor:(OASRequest *)request identity:(OASClientIdentity *_Nullable *_Nullable)identity
                                          error:(NSError **)error;
/* Done once, on a queue of its own, with the answer (whatever its status)
 * or why there is none. */
- (void)send:(OASRequest *)request done:(void (^)(OASHTTPResponse *_Nullable response, NSError *_Nullable error))done;
/* The same, waited for: never on a thread the transport needs. */
- (nullable OASHTTPResponse *)send:(OASRequest *)request error:(NSError **)error;

/* A generated client's call: the answer, when it is a success, read by
 * decode (nil: the response itself); an error status is an error
 * (-[OASHTTPResponse statusError]). */
- (nullable id)send:(OASRequest *)request
             decode:(nullable id _Nullable (^)(OASHTTPResponse *response, NSError **error))decode
           response:(OASHTTPResponse *_Nullable *_Nullable)response
              error:(NSError **)error;
- (void)send:(OASRequest *)request
      decode:(nullable id _Nullable (^)(OASHTTPResponse *response, NSError **error))decode
        done:(void (^)(id _Nullable result, OASHTTPResponse *_Nullable response, NSError *_Nullable error))done;
/* The same, to a target: the action gets the result, or the error, on the
 * main thread:
 *   - (void)petDidLoad:(id)result error:(NSError *)error; */
- (void)send:(OASRequest *)request
      decode:(nullable id _Nullable (^)(OASHTTPResponse *response, NSError **error))decode
      target:(id)target
      action:(SEL)action;
/* A result, or an error, sent to a target's action on the main thread, as
 * -send:decode:target:action: sends it. */
- (void)sendResult:(nullable id)result error:(nullable NSError *)error toTarget:(id)target action:(SEL)action;
@end

NS_ASSUME_NONNULL_END
