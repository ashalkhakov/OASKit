#import <Foundation/Foundation.h>
#import "OASTransport.h"

#if defined(_WIN32)
#define OASRT_PRIVATE
#else
#define OASRT_PRIVATE __attribute__((visibility("hidden")))
#endif

NS_ASSUME_NONNULL_BEGIN

OASRT_PRIVATE BOOL OASIsBoolNumber(id _Nullable value);
OASRT_PRIVATE NSError *OASRuntimeErrorMake(NSInteger code, NSString *format, ...) NS_FORMAT_FUNCTION(2, 3);
OASRT_PRIVATE NSString *OASBase64URL(NSData *data);
OASRT_PRIVATE NSData *_Nullable OASDataFromBase64URL(NSString *text);
OASRT_PRIVATE NSString *OASHex(NSData *data);
OASRT_PRIVATE NSData *OASUTF8(NSString *text);
OASRT_PRIVATE NSString *OASRandomToken(NSUInteger bytes);
/* Signature bytes as JOSE has them: an ECDSA DER signature as R || S, each
 * size bytes. Nil for what is not one. */
OASRT_PRIVATE NSData *_Nullable OASRawECDSASignature(NSData *der, NSUInteger size);

/* What OASRuntime needs of the system it runs on. One implementation for
 * each, in its own directory, which the build picks:
 *
 *   apple/    CommonCrypto, Security, NSURLSession (the Xcode project)
 *   gnustep/  GnuTLS, libcurl (the GNUmakefile; Linux and Windows)
 */
typedef NS_ENUM(NSInteger, OASDigest) {
  OASDigestMD5,
  OASDigestSHA1,
  OASDigestSHA256,
  OASDigestSHA384,
  OASDigestSHA512
};

OASRT_PRIVATE NSData *OASSystemDigest(OASDigest digest, NSData *data);
OASRT_PRIVATE NSData *OASSystemHMAC(OASDigest digest, NSData *key, NSData *data);
OASRT_PRIVATE void OASSystemRandomBytes(void *bytes, size_t length);
/* data signed with a PEM private key (PKCS #1, PKCS #8 or SEC 1): RSA
 * PKCS #1 v1.5 or ECDSA (DER), as the key is. */
OASRT_PRIVATE NSData *_Nullable OASSystemSign(OASDigest digest, NSString *privateKeyPEM, NSData *data, NSError **error);
/* A PEM private key's DER and its label (RSA PRIVATE KEY, EC PRIVATE KEY,
 * PRIVATE KEY); nil for no private key. */
OASRT_PRIVATE NSData *_Nullable OASPEMPrivateKey(NSString *pem, NSString *_Nullable *_Nullable label);
/* Whether a PEM private key is an EC key. */
OASRT_PRIVATE BOOL OASPrivateKeyIsEC(NSString *privateKeyPEM);
/* One DER element at *at: its tag, and its contents' range; *at moved past it. */
OASRT_PRIVATE BOOL OASDERElement(const unsigned char *bytes, NSUInteger length, NSUInteger *at,
                                 unsigned char *tag, NSRange *contents);

OASRT_PRIVATE NSDictionary *_Nullable OASSystemSecrets(NSString *service, NSString *account);
OASRT_PRIVATE BOOL OASSystemSetSecrets(NSDictionary *_Nullable secrets, NSString *service, NSString *account);

/* The system's transport. */
OASRT_PRIVATE id<OASTransport> OASSystemTransport(void);

/* A listener on the loopback address, on a port of the system's choosing,
 * that answers each request: handler gets its path and query and gives the
 * HTML to answer with, and YES when it was the last. */
@interface OASLoopbackListener : NSObject
- (nullable instancetype)initWithHandler:(NSString *(^)(NSString *target, BOOL *last))handler error:(NSError **)error;
@property (nonatomic, readonly) uint16_t port;
- (void)stop;
@end

NS_ASSUME_NONNULL_END
