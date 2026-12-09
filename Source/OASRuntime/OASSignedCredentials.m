#import "OASCredentialPrivate.h"

/* key=value and key="quoted value" pairs, as an authentication header has
 * them after its scheme. */
static NSDictionary *OASAuthParameters(NSString *text)
{
  NSMutableDictionary *parameters = [NSMutableDictionary dictionary];
  NSScanner *scanner = [NSScanner scannerWithString:text];
  NSCharacterSet *separators = [NSCharacterSet characterSetWithCharactersInString:@", \t"];

  [scanner setCharactersToBeSkipped:nil];
  while (![scanner isAtEnd])
    {
      NSString *name = nil, *value = nil;

      [scanner scanCharactersFromSet:separators intoString:NULL];
      if (![scanner scanUpToString:@"=" intoString:&name] || ![scanner scanString:@"=" intoString:NULL])
        break;
      name = [[name stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]] lowercaseString];
      if ([scanner scanString:@"\"" intoString:NULL])
        {
          NSMutableString *quoted = [NSMutableString string];
          NSUInteger at = [scanner scanLocation];

          while (at < [text length])
            {
              unichar c = [text characterAtIndex:at++];

              if (c == '\\' && at < [text length])
                c = [text characterAtIndex:at++];
              else if (c == '"')
                break;
              [quoted appendFormat:@"%C", c];
            }
          [scanner setScanLocation:at];
          value = quoted;
        }
      else
        {
          [scanner scanUpToCharactersFromSet:separators intoString:&value];
        }
      if (name != nil)
        [parameters setObject:value ?: @"" forKey:name];
    }
  return parameters;
}

/* Name and value pairs by name, then value, byte for byte. */
static NSInteger OASComparePairs(id a, id b, void *context)
{
  NSComparisonResult byName = [a[0] compare:b[0] options:NSLiteralSearch];

  return byName != NSOrderedSame ? byName : [a[1] compare:b[1] options:NSLiteralSearch];
}

/* The request's path and query, as sent. */
static NSString *OASRequestTarget(NSURLRequest *request)
{
  NSString *text = [[request URL] absoluteString];
  NSRange scheme = [text rangeOfString:@"://"];
  NSRange slash = scheme.location == NSNotFound ? NSMakeRange(NSNotFound, 0)
    : [text rangeOfString:@"/" options:0 range:NSMakeRange(NSMaxRange(scheme), [text length] - NSMaxRange(scheme))];
  NSString *target = slash.location == NSNotFound ? @"/" : [text substringFromIndex:slash.location];
  NSRange hash = [target rangeOfString:@"#"];

  return hash.location == NSNotFound ? target : [target substringToIndex:hash.location];
}

#pragma mark Digest

@implementation OASDigestCredential
{
  NSString *_challenge;
  NSUInteger _count;
}

+ (NSString *)type { return @"digest"; }
+ (NSString *)displayName { return @"Digest Auth"; }
+ (NSArray *)fields { return OASUserAndPasswordFields(); }

- (BOOL)canServeScheme:(OASAuthScheme *)scheme
{
  return scheme == nil || ([scheme type] == OASAuthSchemeHTTP && [[scheme scheme] isEqualToString:@"digest"]);
}

static NSString *OASDigestHex(OASDigest digest, NSString *text)
{
  return OASHex(OASSystemDigest(digest, OASUTF8(text)));
}

- (NSString *)authorizationForRequest:(NSURLRequest *)request challenge:(NSString *)challenge
                               cnonce:(NSString *)cnonce count:(NSUInteger)count
{
  NSRange digestAt = [challenge rangeOfString:@"Digest " options:NSCaseInsensitiveSearch];
  NSDictionary *parameters;
  NSString *algorithm, *realm, *nonce, *qop = nil, *user = [self settingNamed:@"user"], *password = [self secretNamed:@"password"] ?: @"";
  NSString *ha1, *ha2, *response, *uri = OASRequestTarget(request), *nc = [NSString stringWithFormat:@"%08lx", (unsigned long)count];
  NSMutableString *header;
  OASDigest digest;
  BOOL session;

  if (digestAt.location == NSNotFound || user == nil)
    return nil;
  parameters = OASAuthParameters([challenge substringFromIndex:NSMaxRange(digestAt)]);
  algorithm = [[parameters objectForKey:@"algorithm"] uppercaseString] ?: @"MD5";
  realm = [parameters objectForKey:@"realm"] ?: @"";
  nonce = [parameters objectForKey:@"nonce"];
  session = [algorithm hasSuffix:@"-SESS"];
  if ([algorithm hasPrefix:@"SHA-256"])
    digest = OASDigestSHA256;
  else if ([algorithm hasPrefix:@"MD5"])
    digest = OASDigestMD5;
  else
    return nil;
  if (nonce == nil)
    return nil;
  for (NSString *each in [[parameters objectForKey:@"qop"] componentsSeparatedByString:@","])
    if ([[each stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]] isEqualToString:@"auth"])
      qop = @"auth";
  if ([parameters objectForKey:@"qop"] != nil && qop == nil)
    return nil;
  ha1 = OASDigestHex(digest, [NSString stringWithFormat:@"%@:%@:%@", user, realm, password]);
  if (session)
    ha1 = OASDigestHex(digest, [NSString stringWithFormat:@"%@:%@:%@", ha1, nonce, cnonce]);
  ha2 = OASDigestHex(digest, [NSString stringWithFormat:@"%@:%@", [request HTTPMethod] ?: @"GET", uri]);
  response = qop != nil
    ? OASDigestHex(digest, [NSString stringWithFormat:@"%@:%@:%@:%@:%@:%@", ha1, nonce, nc, cnonce, qop, ha2])
    : OASDigestHex(digest, [NSString stringWithFormat:@"%@:%@:%@", ha1, nonce, ha2]);
  if ([[[parameters objectForKey:@"userhash"] lowercaseString] isEqualToString:@"true"])
    user = OASDigestHex(digest, [NSString stringWithFormat:@"%@:%@", user, realm]);
  header = [NSMutableString stringWithFormat:@"Digest username=\"%@\", realm=\"%@\", uri=\"%@\", algorithm=%@, nonce=\"%@\"",
                            user, realm, uri, [parameters objectForKey:@"algorithm"] ?: @"MD5", nonce];
  if (qop != nil)
    [header appendFormat:@", nc=%@, cnonce=\"%@\", qop=%@", nc, cnonce, qop];
  [header appendFormat:@", response=\"%@\"", response];
  if ([parameters objectForKey:@"opaque"] != nil)
    [header appendFormat:@", opaque=\"%@\"", [parameters objectForKey:@"opaque"]];
  if ([[[parameters objectForKey:@"userhash"] lowercaseString] isEqualToString:@"true"])
    [header appendString:@", userhash=true"];
  return header;
}

- (BOOL)answer:(NSMutableURLRequest *)request
{
  NSString *challenge, *header;
  NSUInteger count;

  @synchronized(self)
    {
      challenge = _challenge;
      count = ++_count;
    }
  header = challenge ? [self authorizationForRequest:request challenge:challenge cnonce:OASRandomToken(16) count:count] : nil;
  if (header != nil)
    [request setValue:header forHTTPHeaderField:@"Authorization"];
  return header != nil;
}

- (BOOL)authorizeRequest:(NSMutableURLRequest *)request scheme:(OASAuthScheme *)scheme
                  scopes:(NSArray *)scopes transport:(id<OASTransport>)transport error:(NSError **)error
{
  if ([self settingNamed:@"user"] == nil)
    {
      if (error != NULL)
        *error = [self missing:@"user"];
      return NO;
    }
  [self answer:request];
  return YES;
}

- (BOOL)shouldRetryRequest:(NSMutableURLRequest *)request afterResponse:(NSHTTPURLResponse *)response
                    scheme:(OASAuthScheme *)scheme scopes:(NSArray *)scopes transport:(id<OASTransport>)transport
{
  NSString *challenge = [response statusCode] == 401 ? [[response allHeaderFields] objectForKey:@"WWW-Authenticate"] : nil;

  if (challenge == nil)
    for (id key in [response allHeaderFields])
      if ([response statusCode] == 401 && [[key description] caseInsensitiveCompare:@"WWW-Authenticate"] == NSOrderedSame)
        challenge = [[response allHeaderFields] objectForKey:key];
  if (challenge == nil)
    return NO;
  @synchronized(self)
    {
      _challenge = [challenge copy];
      _count = 0;
    }
  return [self answer:request];
}

@end

#pragma mark OAuth 1.0a

@implementation OASOAuth1Credential

+ (NSString *)type { return @"oauth1"; }
+ (NSString *)displayName { return @"OAuth 1.0a"; }
+ (NSArray *)fields
{
  OASCredentialField *key = OASField(@"privateKey", @"Private key", OASCredentialFieldSecretFile, NO,
                                     @"For RSA-SHA1: the PEM file of the key requests are signed with.");

  [key setTextFile:YES];
  return @[ OASField(@"consumerKey", @"Consumer key", OASCredentialFieldText, YES, @"The app's key, as the service gave it."),
            OASField(@"consumerSecret", @"Consumer secret", OASCredentialFieldSecret, NO,
                     @"The app's secret: HMAC and PLAINTEXT signatures are made with it."),
            OASChoiceField(@"signatureMethod", @"Signature", @"How requests are signed.",
                           @[ @"HMAC-SHA1", @"HMAC-SHA256", @"RSA-SHA1", @"PLAINTEXT" ], nil),
            key,
            OASField(@"token", @"Token", OASCredentialFieldSecret, NO, @"The access token, when requests are made for a user."),
            OASField(@"tokenSecret", @"Token secret", OASCredentialFieldSecret, NO, @"The access token's secret."),
            OASField(@"realm", @"Realm", OASCredentialFieldText, NO, @"Sent in the Authorization header, for a service that asks for one.") ];
}

- (NSString *)problemOfField:(OASCredentialField *)field
{
  BOOL rsa = [[self settingNamed:@"signatureMethod"] isEqualToString:@"RSA-SHA1"];

  if ([[field name] isEqualToString:@"privateKey"] && rsa && [self secretNamed:@"privateKey"] == nil)
    return @"RSA-SHA1 signs with a private key.";
  if ([[field name] isEqualToString:@"consumerSecret"] && !rsa && [self secretNamed:@"consumerSecret"] == nil)
    return [NSString stringWithFormat:@"%@ signs with the consumer secret.", [self settingNamed:@"signatureMethod"] ?: @"HMAC-SHA1"];
  return [super problemOfField:field];
}

- (BOOL)canServeScheme:(OASAuthScheme *)scheme
{
  return scheme == nil || ([scheme type] == OASAuthSchemeHTTP && [[scheme scheme] isEqualToString:@"oauth"]);
}

static NSString *OASOAuthBaseURL(NSURL *URL)
{
  NSString *scheme = [[URL scheme] lowercaseString], *host = [[URL host] lowercaseString];
  NSNumber *port = [URL port];
  NSString *text = [URL absoluteString];
  NSRange start = [text rangeOfString:@"://"];
  NSRange slash = [text rangeOfString:@"/" options:0 range:NSMakeRange(NSMaxRange(start), [text length] - NSMaxRange(start))];
  NSString *path = slash.location == NSNotFound ? @"/" : [text substringFromIndex:slash.location];
  NSRange end = [path rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"?#"]];

  if (end.location != NSNotFound)
    path = [path substringToIndex:end.location];
  if (port != nil && !(([scheme isEqualToString:@"http"] && [port intValue] == 80)
                       || ([scheme isEqualToString:@"https"] && [port intValue] == 443)))
    host = [host stringByAppendingFormat:@":%@", port];
  return [NSString stringWithFormat:@"%@://%@%@", scheme, host, path];
}

- (BOOL)signRequest:(NSMutableURLRequest *)request timestamp:(NSString *)timestamp nonce:(NSString *)nonce error:(NSError **)error
{
  NSString *method = [self settingNamed:@"signatureMethod"] ?: @"HMAC-SHA1";
  NSString *consumerKey = [self settingNamed:@"consumerKey"], *token = [self secretNamed:@"token"];
  NSMutableDictionary *oauth = [NSMutableDictionary dictionary];
  NSMutableArray *pairs = [NSMutableArray array], *encoded = [NSMutableArray array];
  NSString *contentType = [[request valueForHTTPHeaderField:@"Content-Type"] lowercaseString];
  NSString *base, *key, *signature;
  NSMutableString *header;

  if (consumerKey == nil)
    {
      if (error != NULL)
        *error = [self missing:@"consumer key"];
      return NO;
    }
  [oauth setObject:consumerKey forKey:@"oauth_consumer_key"];
  [oauth setObject:nonce forKey:@"oauth_nonce"];
  [oauth setObject:method forKey:@"oauth_signature_method"];
  [oauth setObject:timestamp forKey:@"oauth_timestamp"];
  [oauth setObject:@"1.0" forKey:@"oauth_version"];
  if (token != nil)
    [oauth setObject:token forKey:@"oauth_token"];
  [pairs addObjectsFromArray:OASFormPairs([[request URL] query])];
  if ([contentType hasPrefix:@"application/x-www-form-urlencoded"] && [request HTTPBody] != nil)
    [pairs addObjectsFromArray:OASFormPairs([[NSString alloc] initWithData:[request HTTPBody] encoding:NSUTF8StringEncoding])];
  for (NSString *name in oauth)
    [pairs addObject:@[ name, [oauth objectForKey:name] ]];
  for (NSArray *pair in pairs)
    [encoded addObject:@[ OASPercentEncode(pair[0], NO), OASPercentEncode(pair[1], NO) ]];
  [encoded sortUsingFunction:OASComparePairs context:NULL];
  {
    NSMutableArray *joined = [NSMutableArray array];

    for (NSArray *pair in encoded)
      [joined addObject:[NSString stringWithFormat:@"%@=%@", pair[0], pair[1]]];
    base = [NSString stringWithFormat:@"%@&%@&%@", [[request HTTPMethod] uppercaseString],
                     OASPercentEncode(OASOAuthBaseURL([request URL]), NO),
                     OASPercentEncode([joined componentsJoinedByString:@"&"], NO)];
  }
  key = [NSString stringWithFormat:@"%@&%@", OASPercentEncode([self secretNamed:@"consumerSecret"] ?: @"", NO),
                  OASPercentEncode([self secretNamed:@"tokenSecret"] ?: @"", NO)];
  if ([method isEqualToString:@"HMAC-SHA1"])
    signature = [OASSystemHMAC(OASDigestSHA1, OASUTF8(key), OASUTF8(base)) base64EncodedStringWithOptions:0];
  else if ([method isEqualToString:@"HMAC-SHA256"])
    signature = [OASSystemHMAC(OASDigestSHA256, OASUTF8(key), OASUTF8(base)) base64EncodedStringWithOptions:0];
  else if ([method isEqualToString:@"PLAINTEXT"])
    signature = key;
  else if ([method isEqualToString:@"RSA-SHA1"])
    {
      NSString *pem = [self secretNamed:@"privateKey"];
      NSData *signed_ = pem ? OASSystemSign(OASDigestSHA1, pem, OASUTF8(base), error) : nil;

      if (pem == nil && error != NULL)
        *error = [self missing:@"private key"];
      if (signed_ == nil)
        return NO;
      signature = [signed_ base64EncodedStringWithOptions:0];
    }
  else
    {
      if (error != NULL)
        *error = OASRuntimeErrorMake(OASRuntimeErrorCredential, @"%@ is not an OAuth 1.0a signature method", method);
      return NO;
    }
  [oauth setObject:signature forKey:@"oauth_signature"];
  header = [NSMutableString stringWithString:@"OAuth "];
  if ([self settingNamed:@"realm"] != nil)
    [header appendFormat:@"realm=\"%@\", ", [self settingNamed:@"realm"]];
  {
    NSMutableArray *items = [NSMutableArray array];

    for (NSString *name in [[oauth allKeys] sortedArrayUsingSelector:@selector(compare:)])
      [items addObject:[NSString stringWithFormat:@"%@=\"%@\"", name, OASPercentEncode([oauth objectForKey:name], NO)]];
    [header appendString:[items componentsJoinedByString:@", "]];
  }
  [request setValue:header forHTTPHeaderField:@"Authorization"];
  return YES;
}

- (BOOL)authorizeRequest:(NSMutableURLRequest *)request scheme:(OASAuthScheme *)scheme
                  scopes:(NSArray *)scopes transport:(id<OASTransport>)transport error:(NSError **)error
{
  return [self signRequest:request
                 timestamp:[NSString stringWithFormat:@"%lld", (long long)[[NSDate date] timeIntervalSince1970]]
                     nonce:OASRandomToken(24)
                     error:error];
}

@end

#pragma mark AWS Signature Version 4

@implementation OASAWSCredential

+ (NSString *)type { return @"aws"; }
+ (NSString *)displayName { return @"AWS Signature V4"; }
+ (NSArray *)fields
{
  OASCredentialField *region = OASField(@"region", @"Region", OASCredentialFieldText, NO, @"The region requests are signed for: us-east-1 when empty.");

  [region setExample:@"us-east-1"];
  return @[ OASField(@"accessKeyId", @"Access key ID", OASCredentialFieldText, YES, @"The IAM access key's ID: AKIA…"),
            OASField(@"secretAccessKey", @"Secret access key", OASCredentialFieldSecret, YES, @"The access key's secret."),
            region,
            OASField(@"service", @"Service", OASCredentialFieldText, YES, @"The service's signing name: s3, execute-api, dynamodb…"),
            OASField(@"sessionToken", @"Session token", OASCredentialFieldSecret, NO, @"For temporary credentials (STS).") ];
}

- (BOOL)canServeScheme:(OASAuthScheme *)scheme
{
  return scheme == nil || ([scheme type] == OASAuthSchemeHTTP && [[scheme scheme] isEqualToString:@"aws4-hmac-sha256"])
    || ([scheme type] == OASAuthSchemeAPIKey && [scheme location] == OASParameterInHeader
        && [[scheme name] caseInsensitiveCompare:@"Authorization"] == NSOrderedSame);
}

static NSString *OASAWSStamp(NSDate *date, NSString *format)
{
  NSDateFormatter *formatter = [[NSDateFormatter alloc] init];

  [formatter setLocale:[[NSLocale alloc] initWithLocaleIdentifier:@"en_US_POSIX"]];
  [formatter setTimeZone:[NSTimeZone timeZoneForSecondsFromGMT:0]];
  [formatter setDateFormat:format];
  return [formatter stringFromDate:date];
}

- (BOOL)signRequest:(NSMutableURLRequest *)request at:(NSDate *)date error:(NSError **)error
{
  NSString *accessKey = [self settingNamed:@"accessKeyId"], *secret = [self secretNamed:@"secretAccessKey"];
  NSString *region = [self settingNamed:@"region"] ?: @"us-east-1", *service = [self settingNamed:@"service"];
  NSString *amzDate = OASAWSStamp(date, @"yyyyMMdd'T'HHmmss'Z'"), *day = OASAWSStamp(date, @"yyyyMMdd");
  NSString *payload = OASHex(OASSystemDigest(OASDigestSHA256, [request HTTPBody] ?: [NSData data]));
  NSString *target = OASRequestTarget(request), *path, *query = @"";
  NSRange question = [target rangeOfString:@"?"];
  NSMutableDictionary *headers = [NSMutableDictionary dictionary];
  NSMutableArray *queryPairs = [NSMutableArray array], *canonicalHeaders = [NSMutableArray array];
  NSArray *names;
  NSString *host = [[[request URL] host] lowercaseString], *scope, *canonical, *toSign, *signedNames;
  NSData *key;

  if (accessKey == nil || secret == nil || service == nil)
    {
      if (error != NULL)
        *error = [self missing:accessKey == nil ? @"access key ID" : secret == nil ? @"secret access key" : @"service"];
      return NO;
    }
  if ([[request URL] port] != nil)
    host = [host stringByAppendingFormat:@":%@", [[request URL] port]];
  [request setValue:amzDate forHTTPHeaderField:@"X-Amz-Date"];
  if ([service isEqualToString:@"s3"])
    [request setValue:payload forHTTPHeaderField:@"X-Amz-Content-SHA256"];
  if ([self secretNamed:@"sessionToken"] != nil)
    [request setValue:[self secretNamed:@"sessionToken"] forHTTPHeaderField:@"X-Amz-Security-Token"];
  [headers setObject:host forKey:@"host"];
  for (NSString *name in [request allHTTPHeaderFields])
    {
      NSString *lower = [name lowercaseString];

      if ([lower isEqualToString:@"authorization"] || [lower isEqualToString:@"user-agent"])
        continue;
      [headers setObject:[[request valueForHTTPHeaderField:name] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]]
                  forKey:lower];
    }
  names = [[headers allKeys] sortedArrayUsingSelector:@selector(compare:)];
  for (NSString *name in names)
    [canonicalHeaders addObject:[NSString stringWithFormat:@"%@:%@\n", name, [headers objectForKey:name]]];
  signedNames = [names componentsJoinedByString:@";"];
  path = question.location == NSNotFound ? target : [target substringToIndex:question.location];
  if (![service isEqualToString:@"s3"])
    {
      NSMutableArray *segments = [NSMutableArray array];

      for (NSString *segment in [path componentsSeparatedByString:@"/"])
        [segments addObject:OASPercentEncode(segment, NO)];
      path = [segments componentsJoinedByString:@"/"];
    }
  if (question.location != NSNotFound)
    {
      for (NSArray *pair in OASFormPairs([target substringFromIndex:NSMaxRange(question)]))
        [queryPairs addObject:@[ OASPercentEncode(pair[0], NO), OASPercentEncode(pair[1], NO) ]];
      [queryPairs sortUsingFunction:OASComparePairs context:NULL];
      {
        NSMutableArray *joined = [NSMutableArray array];

        for (NSArray *pair in queryPairs)
          [joined addObject:[NSString stringWithFormat:@"%@=%@", pair[0], pair[1]]];
        query = [joined componentsJoinedByString:@"&"];
      }
    }
  canonical = [NSString stringWithFormat:@"%@\n%@\n%@\n%@\n%@\n%@", [[request HTTPMethod] uppercaseString] ?: @"GET", path, query,
                        [canonicalHeaders componentsJoinedByString:@""], signedNames, payload];
  scope = [NSString stringWithFormat:@"%@/%@/%@/aws4_request", day, region, service];
  toSign = [NSString stringWithFormat:@"AWS4-HMAC-SHA256\n%@\n%@\n%@", amzDate, scope,
                     OASHex(OASSystemDigest(OASDigestSHA256, OASUTF8(canonical)))];
  key = OASSystemHMAC(OASDigestSHA256, OASUTF8([@"AWS4" stringByAppendingString:secret]), OASUTF8(day));
  key = OASSystemHMAC(OASDigestSHA256, key, OASUTF8(region));
  key = OASSystemHMAC(OASDigestSHA256, key, OASUTF8(service));
  key = OASSystemHMAC(OASDigestSHA256, key, OASUTF8(@"aws4_request"));
  [request setValue:[NSString stringWithFormat:@"AWS4-HMAC-SHA256 Credential=%@/%@, SignedHeaders=%@, Signature=%@",
                              accessKey, scope, signedNames, OASHex(OASSystemHMAC(OASDigestSHA256, key, OASUTF8(toSign)))]
 forHTTPHeaderField:@"Authorization"];
  return YES;
}

- (BOOL)authorizeRequest:(NSMutableURLRequest *)request scheme:(OASAuthScheme *)scheme
                  scopes:(NSArray *)scopes transport:(id<OASTransport>)transport error:(NSError **)error
{
  return [self signRequest:request at:[NSDate date] error:error];
}

@end

#pragma mark JSON Web Tokens

/* JSON with its keys sorted, so the same claims are the same bytes. */
static void OASAppendSortedJSON(NSMutableString *text, id value)
{
  if ([value isKindOfClass:[NSDictionary class]])
    {
      BOOL first = YES;

      [text appendString:@"{"];
      for (NSString *key in [[value allKeys] sortedArrayUsingSelector:@selector(compare:)])
        {
          if (!first)
            [text appendString:@","];
          first = NO;
          OASAppendSortedJSON(text, key);
          [text appendString:@":"];
          OASAppendSortedJSON(text, [value objectForKey:key]);
        }
      [text appendString:@"}"];
    }
  else if ([value isKindOfClass:[NSArray class]])
    {
      BOOL first = YES;

      [text appendString:@"["];
      for (id item in value)
        {
          if (!first)
            [text appendString:@","];
          first = NO;
          OASAppendSortedJSON(text, item);
        }
      [text appendString:@"]"];
    }
  else
    {
      NSData *data = [NSJSONSerialization dataWithJSONObject:@[ value ] options:0 error:NULL];
      NSString *item = data ? [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] : @"[null]";

      [text appendString:[item substringWithRange:NSMakeRange(1, [item length] - 2)]];
    }
}

static NSData *OASSortedJSON(id value)
{
  NSMutableString *text = [NSMutableString string];

  OASAppendSortedJSON(text, value);
  return OASUTF8(text);
}

@implementation OASJWTCredential

+ (NSString *)type { return @"jwt"; }
+ (NSString *)displayName { return @"JWT"; }
+ (NSArray *)fields
{
  OASCredentialField *key = OASField(@"privateKey", @"Private key", OASCredentialFieldSecretFile, NO,
                                     @"For RS… and ES…: the PEM file of the key tokens are signed with.");
  OASCredentialField *lifetime = OASField(@"lifetime", @"Lifetime", OASCredentialFieldNumber, NO,
                                          @"How long each token is good for: 300 seconds when empty.");

  [key setTextFile:YES];
  [lifetime setUnit:@"seconds"];
  [lifetime setExample:@"300"];
  return @[ OASChoiceField(@"algorithm", @"Algorithm", @"How tokens are signed.",
                           @[ @"HS256", @"HS384", @"HS512", @"RS256", @"RS384", @"RS512", @"ES256", @"ES384" ], nil),
            OASField(@"secret", @"Secret", OASCredentialFieldSecret, NO, @"For HS…: the secret shared with the service."),
            key,
            OASField(@"keyId", @"Key ID", OASCredentialFieldText, NO, @"Sent in the token's header as kid."),
            OASField(@"issuer", @"Issuer", OASCredentialFieldText, NO, @"The iss claim."),
            OASField(@"subject", @"Subject", OASCredentialFieldText, NO, @"The sub claim."),
            OASField(@"audience", @"Audience", OASCredentialFieldText, NO, @"The aud claim."),
            lifetime,
            OASField(@"claims", @"More claims", OASCredentialFieldLongText, NO, @"Further claims, as a JSON object: {\"scope\": \"read\"}.") ];
}

- (NSString *)problemOfField:(OASCredentialField *)field
{
  BOOL shared = [[self settingNamed:@"algorithm"] ?: @"HS256" hasPrefix:@"HS"];
  NSString *claims = [self settingNamed:@"claims"];

  if ([[field name] isEqualToString:@"secret"] && shared && [self secretNamed:@"secret"] == nil)
    return [NSString stringWithFormat:@"%@ signs with a shared secret.", [self settingNamed:@"algorithm"] ?: @"HS256"];
  if ([[field name] isEqualToString:@"privateKey"] && !shared && [self secretNamed:@"privateKey"] == nil)
    return [NSString stringWithFormat:@"%@ signs with a private key.", [self settingNamed:@"algorithm"]];
  if ([[field name] isEqualToString:@"claims"] && claims != nil
      && ![[NSJSONSerialization JSONObjectWithData:OASUTF8(claims) options:0 error:NULL] isKindOfClass:[NSDictionary class]])
    return @"Claims are a JSON object: {\"name\": value, …}.";
  return [super problemOfField:field];
}

- (BOOL)canServeScheme:(OASAuthScheme *)scheme
{
  return scheme == nil || ([scheme type] == OASAuthSchemeHTTP && [[scheme scheme] isEqualToString:@"bearer"]);
}

- (NSString *)tokenAt:(NSDate *)date error:(NSError **)error
{
  NSString *algorithm = [self settingNamed:@"algorithm"] ?: @"HS256";
  NSMutableDictionary *header = [NSMutableDictionary dictionaryWithObjectsAndKeys:algorithm, @"alg", @"JWT", @"typ", nil];
  NSMutableDictionary *claims = [NSMutableDictionary dictionary];
  long long now = (long long)[date timeIntervalSince1970];
  long long lifetime = [self settingNamed:@"lifetime"] ? [[self settingNamed:@"lifetime"] longLongValue] : 300;
  NSString *input;
  NSData *signature = nil;
  NSDictionary *digests = @{ @"256" : @(OASDigestSHA256), @"384" : @(OASDigestSHA384), @"512" : @(OASDigestSHA512) };
  NSNumber *digest = [algorithm length] == 5 ? [digests objectForKey:[algorithm substringFromIndex:2]] : nil;
  NSString *family = [algorithm length] == 5 ? [algorithm substringToIndex:2] : nil;

  if ([self settingNamed:@"claims"] != nil)
    {
      id more = [NSJSONSerialization JSONObjectWithData:OASUTF8([self settingNamed:@"claims"]) options:0 error:NULL];

      if (![more isKindOfClass:[NSDictionary class]])
        {
          if (error != NULL)
            *error = OASRuntimeErrorMake(OASRuntimeErrorCredential, @"the claims of %@ are not a JSON object", [self name]);
          return nil;
        }
      [claims addEntriesFromDictionary:more];
    }
  if ([self settingNamed:@"keyId"] != nil)
    [header setObject:[self settingNamed:@"keyId"] forKey:@"kid"];
  if ([self settingNamed:@"issuer"] != nil)
    [claims setObject:[self settingNamed:@"issuer"] forKey:@"iss"];
  if ([self settingNamed:@"subject"] != nil)
    [claims setObject:[self settingNamed:@"subject"] forKey:@"sub"];
  if ([self settingNamed:@"audience"] != nil)
    [claims setObject:[self settingNamed:@"audience"] forKey:@"aud"];
  [claims setObject:@(now) forKey:@"iat"];
  [claims setObject:@(now + lifetime) forKey:@"exp"];
  input = [NSString stringWithFormat:@"%@.%@", OASBase64URL(OASSortedJSON(header)), OASBase64URL(OASSortedJSON(claims))];
  if (digest == nil || !([family isEqualToString:@"HS"] || [family isEqualToString:@"RS"] || [family isEqualToString:@"ES"])
      || [algorithm isEqualToString:@"ES512"])
    {
      if (error != NULL)
        *error = OASRuntimeErrorMake(OASRuntimeErrorCredential, @"%@ is not an algorithm %@ signs with", algorithm, [self name]);
      return nil;
    }
  if ([family isEqualToString:@"HS"])
    {
      NSString *secret = [self secretNamed:@"secret"];

      if (secret == nil)
        {
          if (error != NULL)
            *error = [self missing:@"secret"];
          return nil;
        }
      signature = OASSystemHMAC([digest integerValue], OASUTF8(secret), OASUTF8(input));
    }
  else
    {
      NSString *pem = [self secretNamed:@"privateKey"];
      BOOL ec = [family isEqualToString:@"ES"];

      if (pem == nil)
        {
          if (error != NULL)
            *error = [self missing:@"private key"];
          return nil;
        }
      if (OASPrivateKeyIsEC(pem) != ec)
        {
          if (error != NULL)
            *error = OASRuntimeErrorMake(OASRuntimeErrorKey, @"the private key of %@ is not %@ key", [self name], ec ? @"an EC" : @"an RSA");
          return nil;
        }
      NSError *why = nil;

      signature = OASSystemSign([digest integerValue], pem, OASUTF8(input), &why);
      if (signature != nil && ec)
        signature = OASRawECDSASignature(signature, [algorithm isEqualToString:@"ES256"] ? 32 : 48);
      if (signature == nil)
        {
          if (error != NULL)
            *error = why ?: OASRuntimeErrorMake(OASRuntimeErrorKey, @"%@ could not sign", [self name]);
          return nil;
        }
    }
  return [NSString stringWithFormat:@"%@.%@", input, OASBase64URL(signature)];
}

- (BOOL)authorizeRequest:(NSMutableURLRequest *)request scheme:(OASAuthScheme *)scheme
                  scopes:(NSArray *)scopes transport:(id<OASTransport>)transport error:(NSError **)error
{
  NSString *token = [self tokenAt:[NSDate date] error:error];

  if (token == nil)
    return NO;
  [request setValue:[@"Bearer " stringByAppendingString:token] forHTTPHeaderField:@"Authorization"];
  return YES;
}

@end
