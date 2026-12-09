#import <OASRuntime/OASRuntimeDefines.h>

NS_ASSUME_NONNULL_BEGIN

/* A service's answer. */
@interface OASHTTPResponse : NSObject
@property (nonatomic) NSInteger status;
@property (nonatomic, copy) NSData *data;
@property (nonatomic, copy) NSDictionary<NSString *, NSString *> *headers;
@property (nonatomic, copy, nullable) NSURL *URL;
/* Header names are case-insensitive (RFC 9110). */
- (nullable NSString *)valueForHeader:(NSString *)name;
@property (nonatomic, readonly, nullable) NSString *contentType;   /* without its parameters, lowercased */
@property (nonatomic, readonly) BOOL isSuccess;                      /* 2xx */
- (nullable id)JSONWithError:(NSError **)error;
/* An error status as an error: its problem+json (RFC 9457) title and
 * detail when it has one, the whole problem under OASProblemKey. Nil for
 * a success. */
- (nullable NSError *)statusError;
@end

OASRUNTIME_EXPORT NSString *const OASResponseKey;   /* an error's OASHTTPResponse */
OASRUNTIME_EXPORT NSString *const OASProblemKey;    /* an error's problem+json object */

/* A client certificate and its key, as a PKCS #12 file (.p12, .pfx). */
@interface OASClientIdentity : NSObject
- (instancetype)initWithPKCS12:(NSData *)data password:(nullable NSString *)password NS_DESIGNATED_INITIALIZER;
- (instancetype)init NS_UNAVAILABLE;
@property (nonatomic, readonly, copy) NSData *PKCS12;
@property (nonatomic, readonly, copy, nullable) NSString *password;
@end

/* One request on its way, and once it is done, how it went. Whoever starts
 * an exchange gives it a target and an action; -finish sends the action to
 * the target, with the exchange as its argument, once:
 *
 *   - (void)exchangeDidFinish:(OASExchange *)exchange;
 */
@interface OASExchange : NSObject
- (instancetype)initWithRequest:(NSURLRequest *)request target:(nullable id)target action:(nullable SEL)action NS_DESIGNATED_INITIALIZER;
- (instancetype)init NS_UNAVAILABLE;
@property (nonatomic, readonly) NSURLRequest *request;
/* The certificate the client presents, when the service asks for one. */
@property (nonatomic, strong, nullable) OASClientIdentity *identity;
@property (nonatomic, strong, nullable) id context;              /* the starter's own, untouched */
@property (nonatomic, readonly) NSDate *started;
/* Set by the transport. */
@property (nonatomic, strong, nullable) NSHTTPURLResponse *URLResponse;
@property (nonatomic, copy, nullable) NSData *data;
@property (nonatomic, strong, nullable) NSError *error;
@property (nonatomic, readonly, nullable) NSDate *ended;
@property (nonatomic, readonly, getter=isFinished) BOOL finished;
- (OASHTTPResponse *)response;
/* The names of headers and query parameters that carry a credential (an
 * API key's), set by the client that sent it. */
@property (nonatomic, copy) NSSet<NSString *> *hiddenNames;
/* The request and the response as they went: their lines, headers and
 * bodies (text as it is, other data as its size), with the values of
 * Authorization, Proxy-Authorization, Cookie and the hidden names hidden. */
- (NSString *)transcript;
/* Sends the action to the target, from the calling thread, the first time
 * it is called; later calls do nothing. */
- (void)finish;
@end

/* How requests reach a service. Send the exchange's request; when it is
 * done, before returning or later on any thread, set URLResponse and data,
 * or error, and call -finish. Never finish by waiting for the thread that
 * started the exchange: it may be waiting for -finish. */
@protocol OASTransport <NSObject>
- (void)startExchange:(OASExchange *)exchange;
@end

/* The system's: NSURLSession on Apple's platforms, libcurl elsewhere; both
 * present an exchange's identity when the service asks for a certificate. */
OASRUNTIME_EXPORT id<OASTransport> OASDefaultTransport(void);

/* An exchange started and waited for, for a thread that may wait. */
OASRUNTIME_EXPORT OASExchange *OASSendAndWait(id<OASTransport> transport, NSURLRequest *request,
                                              OASClientIdentity *_Nullable identity);

NS_ASSUME_NONNULL_END
