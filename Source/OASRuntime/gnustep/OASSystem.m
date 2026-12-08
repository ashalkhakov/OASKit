#import "OASRuntimePrivate.h"
#import "OASRuntimeDefines.h"
#include <gnutls/gnutls.h>
#include <gnutls/abstract.h>
#include <gnutls/crypto.h>
#include <gnutls/pkcs12.h>
#include <gnutls/x509.h>
#include <curl/curl.h>
#if !defined(_WIN32)
#include <errno.h>
#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>
#endif

static const gnutls_digest_algorithm_t OASDigests[] = { GNUTLS_DIG_MD5, GNUTLS_DIG_SHA1, GNUTLS_DIG_SHA256,
                                                        GNUTLS_DIG_SHA384, GNUTLS_DIG_SHA512 };
static const gnutls_mac_algorithm_t OASMacs[] = { GNUTLS_MAC_MD5, GNUTLS_MAC_SHA1, GNUTLS_MAC_SHA256,
                                                  GNUTLS_MAC_SHA384, GNUTLS_MAC_SHA512 };

NSData *OASSystemDigest(OASDigest digest, NSData *data)
{
  unsigned char out[64];

  gnutls_hash_fast(OASDigests[digest], [data bytes], [data length], out);
  return [NSData dataWithBytes:out length:gnutls_hash_get_len(OASDigests[digest])];
}

NSData *OASSystemHMAC(OASDigest digest, NSData *key, NSData *data)
{
  unsigned char out[64];

  gnutls_hmac_fast(OASMacs[digest], [key bytes], [key length], [data bytes], [data length], out);
  return [NSData dataWithBytes:out length:gnutls_hmac_get_len(OASMacs[digest])];
}

void OASSystemRandomBytes(void *bytes, size_t length)
{
  gnutls_rnd(GNUTLS_RND_KEY, bytes, length);
}

NSData *OASSystemSign(OASDigest digest, NSString *pem, NSData *data, NSError **error)
{
  NSData *text = OASUTF8(pem);
  gnutls_privkey_t key = NULL;
  gnutls_datum_t keyDatum = { (unsigned char *)[text bytes], (unsigned int)[text length] };
  gnutls_datum_t input = { (unsigned char *)[data bytes], (unsigned int)[data length] };
  gnutls_datum_t signature = { NULL, 0 };
  NSData *signed_ = nil;
  int status;

  if (gnutls_privkey_init(&key) < 0)
    return nil;
  status = gnutls_privkey_import_x509_raw(key, &keyDatum, GNUTLS_X509_FMT_PEM, NULL, 0);
  if (status >= 0)
    status = gnutls_privkey_sign_data(key, OASDigests[digest], 0, &input, &signature);
  if (status >= 0)
    signed_ = [NSData dataWithBytes:signature.data length:signature.size];
  else if (error != NULL)
    *error = OASRuntimeErrorMake(OASRuntimeErrorKey, @"the private key could not sign: %s", gnutls_strerror(status));
  gnutls_free(signature.data);
  gnutls_privkey_deinit(key);
  return signed_;
}

/* Written whole: on Linux a new file only the user can read (0600, never
 * through a link), renamed over the old; on Windows in the user's profile,
 * whose permissions it inherits. */
static BOOL OASWritePrivateFile(NSData *data, NSString *path)
{
#if defined(_WIN32)
  return [data writeToFile:path atomically:YES];
#else
  NSString *partial = [path stringByAppendingFormat:@".%@.partial", [[NSUUID UUID] UUIDString]];
  int fd = open([partial fileSystemRepresentation], O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0600);
  const unsigned char *bytes = [data bytes];
  NSUInteger written = 0;

  if (fd < 0)
    return NO;
  fchmod(fd, 0600);
  while (written < [data length])
    {
      ssize_t count = write(fd, bytes + written, [data length] - written);

      if (count < 0 && errno == EINTR)
        continue;
      if (count <= 0)
        {
          close(fd);
          unlink([partial fileSystemRepresentation]);
          return NO;
        }
      written += (NSUInteger)count;
    }
  fsync(fd);
  close(fd);
  if (rename([partial fileSystemRepresentation], [path fileSystemRepresentation]) != 0)
    {
      unlink([partial fileSystemRepresentation]);
      return NO;
    }
  return YES;
#endif
}

static NSString *OASSecretsFile(NSString *service)
{
  NSString *support = [NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES) firstObject];
  NSString *directory = [support stringByAppendingPathComponent:service];

  [[NSFileManager defaultManager] createDirectoryAtPath:directory withIntermediateDirectories:YES
                                             attributes:@{ NSFilePosixPermissions : @0700 } error:NULL];
  return [directory stringByAppendingPathComponent:@"Secrets.plist"];
}

static NSDictionary *OASAllSecrets(NSString *service)
{
  NSData *data = [NSData dataWithContentsOfFile:OASSecretsFile(service)];
  id all = [data length] > 0 ? [NSPropertyListSerialization propertyListWithData:data options:NSPropertyListImmutable
                                                                          format:NULL error:NULL] : nil;

  return [all isKindOfClass:[NSDictionary class]] ? all : @{};
}

NSDictionary *OASSystemSecrets(NSString *service, NSString *account)
{
  @synchronized([NSFileManager class])
    {
      id mine = [OASAllSecrets(service) objectForKey:account];

      return [mine isKindOfClass:[NSDictionary class]] ? mine : nil;
    }
}

BOOL OASSystemSetSecrets(NSDictionary *secrets, NSString *service, NSString *account)
{
  @synchronized([NSFileManager class])
    {
      NSMutableDictionary *all = [OASAllSecrets(service) mutableCopy];
      NSData *data;

      if (secrets != nil)
        [all setObject:secrets forKey:account];
      else
        [all removeObjectForKey:account];
      data = [NSPropertyListSerialization dataWithPropertyList:all format:NSPropertyListXMLFormat_v1_0 options:0 error:NULL];
      return data != nil && OASWritePrivateFile(data, OASSecretsFile(service));
    }
}

#pragma mark libcurl

/* An identity's certificate chain and key as PEM files only the user can
 * read, for libcurl; removed once the exchange is done. */
static BOOL OASIdentityFiles(OASClientIdentity *identity, NSString **certificatePath, NSString **keyPath, NSString **why)
{
  gnutls_pkcs12_t p12 = NULL;
  gnutls_x509_privkey_t key = NULL;
  gnutls_x509_crt_t *chain = NULL;
  unsigned int chainSize = 0, i;
  gnutls_datum_t input = { (unsigned char *)[[identity PKCS12] bytes], (unsigned int)[[identity PKCS12] length] };
  gnutls_datum_t out = { NULL, 0 };
  NSMutableData *certificates = [NSMutableData data];
  NSData *keyData = nil;
  NSString *base = [NSTemporaryDirectory() stringByAppendingPathComponent:[@"oaskit-" stringByAppendingString:[[NSUUID UUID] UUIDString]]];
  int status;

  status = gnutls_pkcs12_init(&p12);
  if (status >= 0)
    status = gnutls_pkcs12_import(p12, &input, GNUTLS_X509_FMT_DER, 0);
  if (status >= 0)
    status = gnutls_pkcs12_simple_parse(p12, [[identity password] UTF8String] ?: "", &key, &chain, &chainSize,
                                        NULL, NULL, NULL, 0);
  if (status >= 0 && gnutls_x509_privkey_export2(key, GNUTLS_X509_FMT_PEM, &out) >= 0)
    {
      keyData = [NSData dataWithBytes:out.data length:out.size];
      gnutls_free(out.data);
    }
  for (i = 0; status >= 0 && i < chainSize; i++)
    if (gnutls_x509_crt_export2(chain[i], GNUTLS_X509_FMT_PEM, &out) >= 0)
      {
        [certificates appendBytes:out.data length:out.size];
        gnutls_free(out.data);
      }
  for (i = 0; i < chainSize; i++)
    gnutls_x509_crt_deinit(chain[i]);
  gnutls_free(chain);
  if (key != NULL)
    gnutls_x509_privkey_deinit(key);
  if (p12 != NULL)
    gnutls_pkcs12_deinit(p12);
  if (status < 0 || keyData == nil || [certificates length] == 0)
    {
      *why = status < 0 ? [NSString stringWithFormat:@"the client certificate cannot be read: %s", gnutls_strerror(status)]
                        : @"the client certificate has no key or no certificate";
      return NO;
    }
  *certificatePath = [base stringByAppendingString:@"-certificate.pem"];
  *keyPath = [base stringByAppendingString:@"-key.pem"];
  if (!OASWritePrivateFile(certificates, *certificatePath) || !OASWritePrivateFile(keyData, *keyPath))
    {
      [[NSFileManager defaultManager] removeItemAtPath:*certificatePath error:NULL];
      [[NSFileManager defaultManager] removeItemAtPath:*keyPath error:NULL];
      *why = @"the client certificate could not be written for libcurl";
      return NO;
    }
  return YES;
}

static size_t OASCurlBody(char *bytes, size_t size, size_t count, void *context)
{
  [(__bridge NSMutableData *)context appendBytes:bytes length:size * count];
  return size * count;
}

/* Header lines, the last response's: a status line begins anew. */
static size_t OASCurlHeader(char *bytes, size_t size, size_t count, void *context)
{
  NSMutableArray *lines = (__bridge NSMutableArray *)context;
  NSString *line = [[NSString alloc] initWithBytes:bytes length:size * count encoding:NSISOLatin1StringEncoding];

  line = [line stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
  if ([line hasPrefix:@"HTTP/"])
    [lines removeAllObjects];
  if ([line length] > 0)
    [lines addObject:line];
  return size * count;
}

@interface OASCurlTransport : NSObject <OASTransport>
@end

@implementation OASCurlTransport

+ (void)initialize
{
  if (self == [OASCurlTransport class])
    curl_global_init(CURL_GLOBAL_DEFAULT);
}

- (void)startExchange:(OASExchange *)exchange
{
  dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
    @autoreleasepool
      {
        [self perform:exchange];
      }
  });
}

- (void)perform:(OASExchange *)exchange
{
  NSURLRequest *request = [exchange request];
  NSMutableData *body = [NSMutableData data];
  NSMutableArray *lines = [NSMutableArray array];
  NSMutableDictionary *headers = [NSMutableDictionary dictionary];
  NSString *certificatePath = nil, *keyPath = nil, *why = nil;
  struct curl_slist *list = NULL;
  char failure[CURL_ERROR_SIZE] = "";
  CURL *curl = curl_easy_init();
  CURLcode code;
  long status = 0;
  char *effective = NULL;
  NSString *method = [request HTTPMethod] ?: @"GET";

  if (curl == NULL || ([exchange identity] != nil && !OASIdentityFiles([exchange identity], &certificatePath, &keyPath, &why)))
    {
      if (curl != NULL)
        curl_easy_cleanup(curl);
      [exchange setError:OASRuntimeErrorMake(OASRuntimeErrorKey, @"%@", why ?: @"libcurl could not start")];
      [exchange finish];
      return;
    }
  curl_easy_setopt(curl, CURLOPT_URL, [[[request URL] absoluteString] UTF8String]);
  curl_easy_setopt(curl, CURLOPT_ERRORBUFFER, failure);
  curl_easy_setopt(curl, CURLOPT_FOLLOWLOCATION, 1L);
  curl_easy_setopt(curl, CURLOPT_NOSIGNAL, 1L);
  curl_easy_setopt(curl, CURLOPT_ACCEPT_ENCODING, "");
  curl_easy_setopt(curl, CURLOPT_TIMEOUT_MS, (long)([request timeoutInterval] > 0 ? [request timeoutInterval] * 1000 : 60000));
  if ([method isEqualToString:@"HEAD"])
    curl_easy_setopt(curl, CURLOPT_NOBODY, 1L);
  else if (![method isEqualToString:@"GET"] || [[request HTTPBody] length] > 0)
    curl_easy_setopt(curl, CURLOPT_CUSTOMREQUEST, [method UTF8String]);
  if ([request HTTPBody] != nil)
    {
      curl_easy_setopt(curl, CURLOPT_POSTFIELDS, [[request HTTPBody] bytes]);
      curl_easy_setopt(curl, CURLOPT_POSTFIELDSIZE_LARGE, (curl_off_t)[[request HTTPBody] length]);
    }
  for (NSString *name in [request allHTTPHeaderFields])
    list = curl_slist_append(list, [[NSString stringWithFormat:@"%@: %@", name, [request valueForHTTPHeaderField:name]] UTF8String]);
  list = curl_slist_append(list, "Expect:");
  curl_easy_setopt(curl, CURLOPT_HTTPHEADER, list);
  curl_easy_setopt(curl, CURLOPT_WRITEFUNCTION, OASCurlBody);
  curl_easy_setopt(curl, CURLOPT_WRITEDATA, (__bridge void *)body);
  curl_easy_setopt(curl, CURLOPT_HEADERFUNCTION, OASCurlHeader);
  curl_easy_setopt(curl, CURLOPT_HEADERDATA, (__bridge void *)lines);
  if (certificatePath != nil)
    {
      curl_easy_setopt(curl, CURLOPT_SSLCERT, [certificatePath fileSystemRepresentation]);
      curl_easy_setopt(curl, CURLOPT_SSLCERTTYPE, "PEM");
      curl_easy_setopt(curl, CURLOPT_SSLKEY, [keyPath fileSystemRepresentation]);
      curl_easy_setopt(curl, CURLOPT_SSLKEYTYPE, "PEM");
    }
  code = curl_easy_perform(curl);
  curl_easy_getinfo(curl, CURLINFO_RESPONSE_CODE, &status);
  curl_easy_getinfo(curl, CURLINFO_EFFECTIVE_URL, &effective);
  if (code != CURLE_OK)
    [exchange setError:[NSError errorWithDomain:NSURLErrorDomain code:NSURLErrorCannotConnectToHost
                                       userInfo:@{ NSLocalizedDescriptionKey :
                                                     [NSString stringWithFormat:@"%@: %s", [[request URL] host],
                                                               failure[0] ? failure : curl_easy_strerror(code)] }]];
  else
    {
      for (NSString *line in lines)
        {
          NSRange colon = [line rangeOfString:@":"];
          NSString *name, *value, *before;

          if (colon.location == NSNotFound)
            continue;
          name = [line substringToIndex:colon.location];
          value = [[line substringFromIndex:NSMaxRange(colon)] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
          before = [headers objectForKey:name];
          [headers setObject:before ? [NSString stringWithFormat:@"%@, %@", before, value] : value forKey:name];
        }
      [exchange setData:body];
      [exchange setURLResponse:[[NSHTTPURLResponse alloc] initWithURL:effective ? [NSURL URLWithString:@(effective)] : [request URL]
                                                           statusCode:status HTTPVersion:@"HTTP/1.1" headerFields:headers]];
    }
  curl_slist_free_all(list);
  curl_easy_cleanup(curl);
  if (certificatePath != nil)
    {
      [[NSFileManager defaultManager] removeItemAtPath:certificatePath error:NULL];
      [[NSFileManager defaultManager] removeItemAtPath:keyPath error:NULL];
    }
  [exchange finish];
}

@end

id<OASTransport> OASSystemTransport(void)
{
  static id<OASTransport> transport;
  static dispatch_once_t once;

  dispatch_once(&once, ^{
    transport = [[OASCurlTransport alloc] init];
  });
  return transport;
}
