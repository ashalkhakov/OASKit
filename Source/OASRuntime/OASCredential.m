#import "OASCredential.h"
#import "OASCredentialPrivate.h"
#import "OASRuntimePrivate.h"

@implementation OASCredential
{
  NSMutableDictionary *_settings;
}

+ (NSArray *)credentialClasses
{
  return @[ [OASAPIKeyCredential class], [OASBasicCredential class], [OASDigestCredential class],
            [OASBearerCredential class], [OASHeaderCredential class], [OASOAuth2Credential class],
            [OASOpenIDCredential class], [OASOAuth1Credential class], [OASClientCertificateCredential class],
            [OASAWSCredential class], [OASJWTCredential class] ];
}

+ (Class)credentialClassOfType:(NSString *)type
{
  for (Class each in [self credentialClasses])
    if ([[each type] isEqualToString:type])
      return each;
  return Nil;
}

+ (NSString *)type
{
  return @"";
}

+ (NSString *)displayName
{
  return [self type];
}

+ (NSArray *)settingNames
{
  return @[];
}

+ (NSArray *)secretNames
{
  return @[];
}

- (instancetype)initWithName:(NSString *)name
{
  if ((self = [super init]) != nil)
    {
      _identifier = [[[NSUUID UUID] UUIDString] copy];
      _name = [name copy];
      _settings = [NSMutableDictionary dictionary];
      _secretStore = [[OASMemorySecretStore alloc] init];
    }
  return self;
}

- (instancetype)init
{
  return [self initWithName:@""];
}

+ (instancetype)credentialWithPropertyList:(NSDictionary *)propertyList
{
  Class class = [self credentialClassOfType:[propertyList objectForKey:@"type"]];
  OASCredential *credential;
  NSDictionary *settings = [propertyList objectForKey:@"settings"];
  NSString *identifier = [propertyList objectForKey:@"identifier"];

  if (class == Nil || ![class isSubclassOfClass:self])
    return nil;
  credential = [[class alloc] initWithName:[propertyList objectForKey:@"name"] ?: @""];
  if ([identifier isKindOfClass:[NSString class]] && [identifier length] > 0)
    credential->_identifier = [identifier copy];
  if ([settings isKindOfClass:[NSDictionary class]])
    for (NSString *key in settings)
      if ([[settings objectForKey:key] isKindOfClass:[NSString class]])
        [credential->_settings setObject:[settings objectForKey:key] forKey:key];
  return credential;
}

- (NSDictionary *)propertyList
{
  return @{ @"type" : [[self class] type], @"identifier" : _identifier, @"name" : _name ?: @"",
            @"settings" : [self settings] };
}

- (NSDictionary *)settings
{
  @synchronized(self)
    {
      return [_settings copy];
    }
}

- (NSString *)settingNamed:(NSString *)name
{
  NSString *value;

  @synchronized(self)
    {
      value = [_settings objectForKey:name];
    }
  return [value length] > 0 ? value : nil;
}

- (void)setSetting:(NSString *)value named:(NSString *)name
{
  @synchronized(self)
    {
      if (value != nil)
        [_settings setObject:value forKey:name];
      else
        [_settings removeObjectForKey:name];
    }
}

- (NSString *)secretNamed:(NSString *)name
{
  NSString *value = [[_secretStore secretsForAccount:_identifier] objectForKey:name];

  return [value isKindOfClass:[NSString class]] && [value length] > 0 ? value : nil;
}

- (void)setSecret:(NSString *)value named:(NSString *)name
{
  [self setSecrets:@{ name : value ?: [NSNull null] }];
}

- (void)setSecrets:(NSDictionary *)changes
{
  @synchronized(self)
    {
      NSMutableDictionary *secrets = [[_secretStore secretsForAccount:_identifier] mutableCopy] ?: [NSMutableDictionary dictionary];

      for (NSString *key in changes)
        {
          id value = [changes objectForKey:key];

          if ([value isKindOfClass:[NSString class]])
            [secrets setObject:value forKey:key];
          else
            [secrets removeObjectForKey:key];
        }
      [_secretStore setSecrets:[secrets count] > 0 ? secrets : nil forAccount:_identifier];
    }
}

- (void)forgetSecrets
{
  [_secretStore setSecrets:nil forAccount:_identifier];
}

- (BOOL)canServeScheme:(OASAuthScheme *)scheme
{
  return NO;
}

- (BOOL)authorizeRequest:(NSMutableURLRequest *)request scheme:(OASAuthScheme *)scheme
                  scopes:(NSArray *)scopes transport:(id<OASTransport>)transport error:(NSError **)error
{
  if (error != NULL)
    *error = OASRuntimeErrorMake(OASRuntimeErrorCredential, @"%@ cannot sign in that way", _name);
  return NO;
}

- (BOOL)shouldRetryRequest:(NSMutableURLRequest *)request afterResponse:(NSHTTPURLResponse *)response
                    scheme:(OASAuthScheme *)scheme scopes:(NSArray *)scopes transport:(id<OASTransport>)transport
{
  return NO;
}

- (OASClientIdentity *)clientIdentity
{
  return nil;
}

- (BOOL)needsSignIn
{
  return NO;
}

- (void)signInForScheme:(OASAuthScheme *)scheme scopes:(NSArray *)scopes transport:(id<OASTransport>)transport
               delegate:(id<OASSignInDelegate>)delegate done:(void (^)(NSError *))done
{
  dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
    done(nil);
  });
}

- (void)cancelSignIn
{
}

- (NSError *)missing:(NSString *)what
{
  return OASRuntimeErrorMake(OASRuntimeErrorCredential, @"%@ has no %@", _name, what);
}

@end

void OASAddQueryItem(NSMutableURLRequest *request, NSString *name, NSString *value)
{
  NSString *text = [[request URL] absoluteString];
  NSString *pair = [NSString stringWithFormat:@"%@=%@", OASPercentEncode(name, NO), OASPercentEncode(value, NO)];
  NSRange hash = [text rangeOfString:@"#"];
  NSString *fragment = @"";

  if (hash.location != NSNotFound)
    {
      fragment = [text substringFromIndex:hash.location];
      text = [text substringToIndex:hash.location];
    }
  text = [NSString stringWithFormat:@"%@%@%@%@", text, [[request URL] query] != nil ? @"&" : @"?", pair, fragment];
  [request setURL:[NSURL URLWithString:text]];
}

void OASAddCookie(NSMutableURLRequest *request, NSString *name, NSString *value)
{
  NSString *cookie = [request valueForHTTPHeaderField:@"Cookie"];
  NSString *pair = [NSString stringWithFormat:@"%@=%@", name, value];

  [request setValue:cookie ? [NSString stringWithFormat:@"%@; %@", cookie, pair] : pair forHTTPHeaderField:@"Cookie"];
}

@implementation OASAPIKeyCredential

+ (NSString *)type { return @"apiKey"; }
+ (NSString *)displayName { return @"API Key"; }
+ (NSArray *)settingNames { return @[ @"name", @"in" ]; }
+ (NSArray *)secretNames { return @[ @"key" ]; }

- (BOOL)canServeScheme:(OASAuthScheme *)scheme
{
  return scheme == nil || [scheme type] == OASAuthSchemeAPIKey;
}

- (BOOL)authorizeRequest:(NSMutableURLRequest *)request scheme:(OASAuthScheme *)scheme
                  scopes:(NSArray *)scopes transport:(id<OASTransport>)transport error:(NSError **)error
{
  NSString *key = [self secretNamed:@"key"];
  NSString *name = [scheme name] ?: [self settingNamed:@"name"];
  OASParameterLocation location = OASParameterInHeader;

  if (scheme != nil)
    location = [scheme location];
  else if ([self settingNamed:@"in"] != nil && !OASParameterLocationNamed([self settingNamed:@"in"], &location))
    location = OASParameterInHeader;
  if (key == nil || name == nil)
    {
      if (error != NULL)
        *error = [self missing:key == nil ? @"key" : @"name for its key"];
      return NO;
    }
  switch (location)
    {
    case OASParameterInQuery:
      OASAddQueryItem(request, name, key);
      break;
    case OASParameterInCookie:
      OASAddCookie(request, name, key);
      break;
    default:
      [request setValue:key forHTTPHeaderField:name];
      break;
    }
  return YES;
}

@end

@implementation OASBasicCredential

+ (NSString *)type { return @"basic"; }
+ (NSString *)displayName { return @"Basic Auth"; }
+ (NSArray *)settingNames { return @[ @"user" ]; }
+ (NSArray *)secretNames { return @[ @"password" ]; }

- (BOOL)canServeScheme:(OASAuthScheme *)scheme
{
  return scheme == nil || ([scheme type] == OASAuthSchemeHTTP && [[scheme scheme] isEqualToString:@"basic"]);
}

- (BOOL)authorizeRequest:(NSMutableURLRequest *)request scheme:(OASAuthScheme *)scheme
                  scopes:(NSArray *)scopes transport:(id<OASTransport>)transport error:(NSError **)error
{
  NSString *user = [self settingNamed:@"user"];
  NSString *pair = [NSString stringWithFormat:@"%@:%@", user ?: @"", [self secretNamed:@"password"] ?: @""];

  if (user == nil)
    {
      if (error != NULL)
        *error = [self missing:@"user"];
      return NO;
    }
  [request setValue:[@"Basic " stringByAppendingString:[OASUTF8(pair) base64EncodedStringWithOptions:0]]
        forHTTPHeaderField:@"Authorization"];
  return YES;
}

@end

@implementation OASBearerCredential

+ (NSString *)type { return @"bearer"; }
+ (NSString *)displayName { return @"Bearer Token"; }
+ (NSArray *)secretNames { return @[ @"token" ]; }

- (BOOL)canServeScheme:(OASAuthScheme *)scheme
{
  return scheme == nil || ([scheme type] == OASAuthSchemeHTTP && [[scheme scheme] isEqualToString:@"bearer"])
    || [scheme type] == OASAuthSchemeOAuth2 || [scheme type] == OASAuthSchemeOpenIDConnect;
}

- (BOOL)authorizeRequest:(NSMutableURLRequest *)request scheme:(OASAuthScheme *)scheme
                  scopes:(NSArray *)scopes transport:(id<OASTransport>)transport error:(NSError **)error
{
  NSString *token = [self secretNamed:@"token"];

  if (token == nil)
    {
      if (error != NULL)
        *error = [self missing:@"token"];
      return NO;
    }
  [request setValue:[@"Bearer " stringByAppendingString:token] forHTTPHeaderField:@"Authorization"];
  return YES;
}

@end

@implementation OASHeaderCredential

+ (NSString *)type { return @"headers"; }
+ (NSString *)displayName { return @"Custom Headers"; }
+ (NSArray *)settingNames { return @[ @"headers" ]; }

- (NSArray *)headerNames
{
  NSMutableArray *names = [NSMutableArray array];

  for (NSString *line in [[self settingNamed:@"headers"] componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]])
    {
      NSString *name = [line stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];

      if ([name length] > 0)
        [names addObject:name];
    }
  return names;
}

- (BOOL)canServeScheme:(OASAuthScheme *)scheme
{
  if (scheme == nil || [scheme type] == OASAuthSchemeHTTP)
    return YES;
  if ([scheme type] == OASAuthSchemeAPIKey && [scheme location] == OASParameterInHeader)
    for (NSString *name in [self headerNames])
      if ([name caseInsensitiveCompare:[scheme name]] == NSOrderedSame)
        return YES;
  return NO;
}

- (BOOL)authorizeRequest:(NSMutableURLRequest *)request scheme:(OASAuthScheme *)scheme
                  scopes:(NSArray *)scopes transport:(id<OASTransport>)transport error:(NSError **)error
{
  NSArray *names = [self headerNames];

  if ([names count] == 0)
    {
      if (error != NULL)
        *error = [self missing:@"headers"];
      return NO;
    }
  for (NSString *name in names)
    [request setValue:[self secretNamed:name] ?: @"" forHTTPHeaderField:name];
  return YES;
}

@end

@implementation OASClientCertificateCredential

+ (NSString *)type { return @"clientCertificate"; }
+ (NSString *)displayName { return @"Client Certificate"; }
+ (NSArray *)secretNames { return @[ @"pkcs12", @"password" ]; }

- (BOOL)canServeScheme:(OASAuthScheme *)scheme
{
  return scheme == nil || [scheme type] == OASAuthSchemeMutualTLS;
}

- (BOOL)authorizeRequest:(NSMutableURLRequest *)request scheme:(OASAuthScheme *)scheme
                  scopes:(NSArray *)scopes transport:(id<OASTransport>)transport error:(NSError **)error
{
  if ([self clientIdentity] == nil)
    {
      if (error != NULL)
        *error = [self missing:@"certificate (PKCS #12)"];
      return NO;
    }
  return YES;
}

- (OASClientIdentity *)clientIdentity
{
  NSString *encoded = [self secretNamed:@"pkcs12"];
  NSData *data = encoded ? [[NSData alloc] initWithBase64EncodedString:encoded options:NSDataBase64DecodingIgnoreUnknownCharacters] : nil;

  return [data length] > 0 ? [[OASClientIdentity alloc] initWithPKCS12:data password:[self secretNamed:@"password"]] : nil;
}

@end
