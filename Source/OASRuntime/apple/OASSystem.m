#import "OASRuntimePrivate.h"
#import "OASRuntimeDefines.h"
#import <CommonCrypto/CommonDigest.h>
#import <CommonCrypto/CommonHMAC.h>
#import <Security/Security.h>
#include <TargetConditionals.h>

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
NSData *OASSystemDigest(OASDigest digest, NSData *data)
{
  unsigned char out[CC_SHA512_DIGEST_LENGTH];
  CC_LONG length = (CC_LONG)[data length];
  NSUInteger size;

  switch (digest)
    {
    case OASDigestMD5:
      CC_MD5([data bytes], length, out);
      size = CC_MD5_DIGEST_LENGTH;
      break;
    case OASDigestSHA1:
      CC_SHA1([data bytes], length, out);
      size = CC_SHA1_DIGEST_LENGTH;
      break;
    case OASDigestSHA256:
      CC_SHA256([data bytes], length, out);
      size = CC_SHA256_DIGEST_LENGTH;
      break;
    case OASDigestSHA384:
      CC_SHA384([data bytes], length, out);
      size = CC_SHA384_DIGEST_LENGTH;
      break;
    default:
      CC_SHA512([data bytes], length, out);
      size = CC_SHA512_DIGEST_LENGTH;
      break;
    }
  return [NSData dataWithBytes:out length:size];
}
#pragma clang diagnostic pop

NSData *OASSystemHMAC(OASDigest digest, NSData *key, NSData *data)
{
  static const CCHmacAlgorithm algorithms[] = { kCCHmacAlgMD5, kCCHmacAlgSHA1, kCCHmacAlgSHA256, kCCHmacAlgSHA384, kCCHmacAlgSHA512 };
  static const NSUInteger sizes[] = { CC_MD5_DIGEST_LENGTH, CC_SHA1_DIGEST_LENGTH, CC_SHA256_DIGEST_LENGTH,
                                      CC_SHA384_DIGEST_LENGTH, CC_SHA512_DIGEST_LENGTH };
  unsigned char out[CC_SHA512_DIGEST_LENGTH];

  CCHmac(algorithms[digest], [key bytes], [key length], [data bytes], [data length], out);
  return [NSData dataWithBytes:out length:sizes[digest]];
}

void OASSystemRandomBytes(void *bytes, size_t length)
{
  if (SecRandomCopyBytes(kSecRandomDefault, length, bytes) != errSecSuccess)
    arc4random_buf(bytes, length);
}

/* PKCS #8's inner key, and whether it is an EC key. */
static NSData *OASPKCS8Inner(NSData *der, BOOL *ec)
{
  const unsigned char *bytes = [der bytes];
  NSUInteger at = 0, inner;
  unsigned char tag;
  NSRange sequence, element;

  if (!OASDERElement(bytes, [der length], &at, &tag, &sequence))
    return nil;
  inner = sequence.location;
  if (!OASDERElement(bytes, NSMaxRange(sequence), &inner, &tag, &element)
      || !OASDERElement(bytes, NSMaxRange(sequence), &inner, &tag, &element)
      || !OASDERElement(bytes, NSMaxRange(sequence), &inner, &tag, &element) || tag != 0x04)
    return nil;
  *ec = OASPrivateKeyIsEC([NSString stringWithFormat:@"-----BEGIN PRIVATE KEY-----\n%@\n-----END PRIVATE KEY-----",
                                    [der base64EncodedStringWithOptions:0]]);
  return [der subdataWithRange:element];
}

/* SEC 1's key as X9.63 (04 || X || Y || D), which Security takes. */
static NSData *OASX963OfSEC1(NSData *der)
{
  const unsigned char *bytes = [der bytes];
  NSUInteger at = 0, inner;
  unsigned char tag;
  NSRange sequence, element, privateKey = { 0, 0 }, publicKey = { 0, 0 };
  NSMutableData *x963;

  if (!OASDERElement(bytes, [der length], &at, &tag, &sequence))
    return nil;
  inner = sequence.location;
  while (inner < NSMaxRange(sequence) && OASDERElement(bytes, NSMaxRange(sequence), &inner, &tag, &element))
    {
      if (tag == 0x04)
        privateKey = element;
      else if (tag == 0xA1)
        {
          NSUInteger bit = element.location;
          NSRange bits;

          if (OASDERElement(bytes, NSMaxRange(element), &bit, &tag, &bits) && tag == 0x03 && bits.length > 1)
            publicKey = NSMakeRange(bits.location + 1, bits.length - 1);
        }
    }
  if (privateKey.length == 0 || publicKey.length == 0)
    return nil;
  x963 = [NSMutableData dataWithBytes:bytes + publicKey.location length:publicKey.length];
  [x963 appendBytes:bytes + privateKey.location length:privateKey.length];
  return x963;
}

NSData *OASSystemSign(OASDigest digest, NSString *pem, NSData *data, NSError **error)
{
  NSString *label = nil;
  NSData *der = OASPEMPrivateKey(pem, &label), *keyData = nil;
  BOOL ec = [label isEqualToString:@"EC PRIVATE KEY"];
  SecKeyRef key;
  SecKeyAlgorithm algorithm;
  CFErrorRef failure = NULL;
  NSData *signature;

  if ([label isEqualToString:@"PRIVATE KEY"])
    der = OASPKCS8Inner(der, &ec);
  if (der != nil)
    keyData = ec ? OASX963OfSEC1(der) : der;
  if (keyData == nil)
    {
      if (error != NULL)
        *error = OASRuntimeErrorMake(OASRuntimeErrorKey, @"the private key cannot be read (PEM: PKCS #1, PKCS #8 or SEC 1 with its public key)");
      return nil;
    }
  key = SecKeyCreateWithData((__bridge CFDataRef)keyData,
                             (__bridge CFDictionaryRef)@{ (__bridge id)kSecAttrKeyType : (__bridge id)(ec ? kSecAttrKeyTypeECSECPrimeRandom : kSecAttrKeyTypeRSA),
                                                          (__bridge id)kSecAttrKeyClass : (__bridge id)kSecAttrKeyClassPrivate },
                             &failure);
  if (key == NULL)
    {
      if (error != NULL)
        *error = OASRuntimeErrorMake(OASRuntimeErrorKey, @"the private key cannot be read: %@", (__bridge_transfer NSError *)failure);
      return nil;
    }
  switch (digest)
    {
    case OASDigestSHA1:
      algorithm = ec ? kSecKeyAlgorithmECDSASignatureMessageX962SHA1 : kSecKeyAlgorithmRSASignatureMessagePKCS1v15SHA1;
      break;
    case OASDigestSHA384:
      algorithm = ec ? kSecKeyAlgorithmECDSASignatureMessageX962SHA384 : kSecKeyAlgorithmRSASignatureMessagePKCS1v15SHA384;
      break;
    case OASDigestSHA512:
      algorithm = ec ? kSecKeyAlgorithmECDSASignatureMessageX962SHA512 : kSecKeyAlgorithmRSASignatureMessagePKCS1v15SHA512;
      break;
    default:
      algorithm = ec ? kSecKeyAlgorithmECDSASignatureMessageX962SHA256 : kSecKeyAlgorithmRSASignatureMessagePKCS1v15SHA256;
      break;
    }
  signature = (__bridge_transfer NSData *)SecKeyCreateSignature(key, algorithm, (__bridge CFDataRef)data, &failure);
  CFRelease(key);
  if (signature == nil && error != NULL)
    *error = OASRuntimeErrorMake(OASRuntimeErrorKey, @"the key could not sign: %@", (__bridge_transfer NSError *)failure);
  return signature;
}

/* The Keychain: a generic password, its data the secrets as a property
 * list; on iOS, this device's only, once it was unlocked. */
static NSDictionary *OASKeychainQuery(NSString *service, NSString *account)
{
  return @{ (__bridge id)kSecClass : (__bridge id)kSecClassGenericPassword, (__bridge id)kSecAttrService : service,
            (__bridge id)kSecAttrAccount : account };
}

NSDictionary *OASSystemSecrets(NSString *service, NSString *account)
{
  NSMutableDictionary *query = [OASKeychainQuery(service, account) mutableCopy];
  CFTypeRef found = NULL;
  id secrets;

  [query setObject:@YES forKey:(__bridge id)kSecReturnData];
  [query setObject:(__bridge id)kSecMatchLimitOne forKey:(__bridge id)kSecMatchLimit];
  if (SecItemCopyMatching((__bridge CFDictionaryRef)query, &found) != errSecSuccess || found == NULL)
    return nil;
  secrets = [NSPropertyListSerialization propertyListWithData:(__bridge_transfer NSData *)found
                                                      options:NSPropertyListImmutable format:NULL error:NULL];
  return [secrets isKindOfClass:[NSDictionary class]] ? secrets : nil;
}

BOOL OASSystemSetSecrets(NSDictionary *secrets, NSString *service, NSString *account)
{
  NSDictionary *query = OASKeychainQuery(service, account);
  NSMutableDictionary *item;
  NSData *data;

  SecItemDelete((__bridge CFDictionaryRef)query);
  if (secrets == nil)
    return YES;
  data = [NSPropertyListSerialization dataWithPropertyList:secrets format:NSPropertyListBinaryFormat_v1_0 options:0 error:NULL];
  if (data == nil)
    return NO;
  item = [query mutableCopy];
  [item setObject:data forKey:(__bridge id)kSecValueData];
#if TARGET_OS_IPHONE
  [item setObject:(__bridge id)kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly forKey:(__bridge id)kSecAttrAccessible];
#endif
  return SecItemAdd((__bridge CFDictionaryRef)item, NULL) == errSecSuccess;
}

/* Answers a session's challenges: a client certificate from the
 * exchange's identity; the rest as the system does. */
@interface OASSessionDelegate : NSObject <NSURLSessionTaskDelegate>
- (instancetype)initWithIdentity:(OASClientIdentity *)identity;
@end

@implementation OASSessionDelegate
{
  OASClientIdentity *_identity;
}

- (instancetype)initWithIdentity:(OASClientIdentity *)identity
{
  if ((self = [super init]) != nil)
    _identity = identity;
  return self;
}

- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task
    didReceiveChallenge:(NSURLAuthenticationChallenge *)challenge
      completionHandler:(void (^)(NSURLSessionAuthChallengeDisposition, NSURLCredential *))completionHandler
{
  CFArrayRef imported = NULL;
  NSArray *items = nil;
  NSDictionary *options;
  NSURLCredential *credential = nil;

  if (![[[challenge protectionSpace] authenticationMethod] isEqualToString:NSURLAuthenticationMethodClientCertificate])
    {
      completionHandler(NSURLSessionAuthChallengePerformDefaultHandling, nil);
      return;
    }
  options = @{ (__bridge id)kSecImportExportPassphrase : [_identity password] ?: @"" };
  if (SecPKCS12Import((__bridge CFDataRef)[_identity PKCS12], (__bridge CFDictionaryRef)options, &imported) == errSecSuccess)
    items = (__bridge_transfer NSArray *)imported;
  if ([items count] > 0)
    {
      NSDictionary *first = [items firstObject];
      SecIdentityRef identity = (__bridge SecIdentityRef)[first objectForKey:(__bridge id)kSecImportItemIdentity];

      if (identity != NULL)
        credential = [NSURLCredential credentialWithIdentity:identity certificates:nil
                                                 persistence:NSURLCredentialPersistenceForSession];
    }
  if (credential != nil)
    completionHandler(NSURLSessionAuthChallengeUseCredential, credential);
  else
    completionHandler(NSURLSessionAuthChallengeCancelAuthenticationChallenge, nil);
}

@end

@interface OASURLSessionTransport : NSObject <OASTransport>
@end

@implementation OASURLSessionTransport

- (void)startExchange:(OASExchange *)exchange
{
  NSURLSession *session;
  NSURLSessionDataTask *task;

  if ([exchange identity] != nil)
    session = [NSURLSession sessionWithConfiguration:[NSURLSessionConfiguration ephemeralSessionConfiguration]
                                            delegate:[[OASSessionDelegate alloc] initWithIdentity:[exchange identity]]
                                       delegateQueue:nil];
  else
    session = [NSURLSession sharedSession];
  task = [session dataTaskWithRequest:[exchange request]
                    completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
                      [exchange setData:data];
                      [exchange setURLResponse:[response isKindOfClass:[NSHTTPURLResponse class]] ? (NSHTTPURLResponse *)response : nil];
                      [exchange setError:error];
                      [exchange finish];
                    }];
  [task resume];
  if (session != [NSURLSession sharedSession])
    [session finishTasksAndInvalidate];
}

@end

id<OASTransport> OASSystemTransport(void)
{
  static id<OASTransport> transport;
  static dispatch_once_t once;

  dispatch_once(&once, ^{
    transport = [[OASURLSessionTransport alloc] init];
  });
  return transport;
}
