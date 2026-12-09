#import "OASCredential.h"
#import "OASCredentialPrivate.h"
#import "OASRuntimePrivate.h"

@implementation OASCredentialField

- (instancetype)initWithName:(NSString *)name label:(NSString *)label kind:(OASCredentialFieldKind)kind
                        hint:(NSString *)hint required:(BOOL)required
{
  if ((self = [super init]) != nil)
    {
      _name = [name copy];
      _label = [label copy];
      _kind = kind;
      _hint = [hint copy];
      _required = required;
      _secret = kind == OASCredentialFieldSecret || kind == OASCredentialFieldSecretFile;
      _choices = @[];
      _choiceTitles = @[];
    }
  return self;
}

@end

OASCredentialField *OASField(NSString *name, NSString *label, OASCredentialFieldKind kind, BOOL required, NSString *hint)
{
  return [[OASCredentialField alloc] initWithName:name label:label kind:kind hint:hint required:required];
}

OASCredentialField *OASChoiceField(NSString *name, NSString *label, NSString *hint, NSArray *choices, NSArray *titles)
{
  OASCredentialField *field = OASField(name, label, OASCredentialFieldChoice, NO, hint);

  [field setChoices:choices];
  [field setChoiceTitles:titles ?: choices];
  return field;
}

NSArray *OASUserAndPasswordFields(void)
{
  return @[ OASField(@"user", @"User", OASCredentialFieldText, YES, @"The user name to sign in with."),
            OASField(@"password", @"Password", OASCredentialFieldSecret, NO, @"Its password.") ];
}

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

+ (NSArray *)fields
{
  return @[];
}

+ (OASCredentialField *)fieldNamed:(NSString *)name
{
  for (OASCredentialField *field in [self fields])
    if ([[field name] isEqualToString:name])
      return field;
  return nil;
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

- (instancetype)draft
{
  OASCredential *draft = [OASCredential credentialWithPropertyList:[self propertyList]];
  NSDictionary *secrets = [_secretStore secretsForAccount:_identifier];

  [draft->_secretStore setSecrets:[secrets count] > 0 ? secrets : nil forAccount:_identifier];
  return draft;
}

- (OASCredential *)draftOfClass:(Class)type
{
  OASCredential *draft = [OASCredential credentialWithPropertyList:@{ @"type" : [type type], @"identifier" : _identifier,
                                                                      @"name" : _name ?: @"" }];

  for (OASCredentialField *field in [type fields])
    {
      OASCredentialField *mine = [[self class] fieldNamed:[field name]];
      id value = mine != nil && [mine kind] == [field kind] ? [self valueOfField:mine] : nil;

      if (value != nil && ([field kind] != OASCredentialFieldChoice || [[field choices] containsObject:value]))
        [draft setValue:value ofField:field];
    }
  return draft;
}

- (void)moveSecretsToStore:(id<OASSecretStoring>)store
{
  @synchronized(self)
    {
      NSDictionary *secrets = [_secretStore secretsForAccount:_identifier];

      [store setSecrets:[secrets count] > 0 ? secrets : nil forAccount:_identifier];
      _secretStore = store;
    }
}

- (id)valueOfField:(OASCredentialField *)field
{
  NSString *text = [field isSecret] ? [self secretNamed:[field name]] : [self settingNamed:[field name]];

  if ([field kind] != OASCredentialFieldSecretFile || text == nil)
    return text;
  if ([field isTextFile])
    return OASUTF8(text);
  return [[NSData alloc] initWithBase64EncodedString:text options:NSDataBase64DecodingIgnoreUnknownCharacters];
}

- (void)setValue:(id)value ofField:(OASCredentialField *)field
{
  NSString *text = nil;

  if ([value isKindOfClass:[NSData class]])
    {
      if ([value length] > 0)
        text = [field isTextFile] ? [[NSString alloc] initWithData:value encoding:NSUTF8StringEncoding]
                                  : [value base64EncodedStringWithOptions:0];
    }
  else if ([value isKindOfClass:[NSString class]])
    {
      text = value;
      if (![field isSecret] && [field kind] != OASCredentialFieldLongText)
        text = [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    }
  if ([text length] == 0)
    text = nil;
  if ([field isSecret])
    [self setSecret:text named:[field name]];
  else
    [self setSetting:text named:[field name]];
}

- (NSString *)problemOfField:(OASCredentialField *)field
{
  id value = [self valueOfField:field];
  NSURL *url;

  if (value == nil || ([value isKindOfClass:[NSArray class]] && [value count] == 0))
    return [field isRequired] ? @"Needed." : nil;
  switch ([field kind])
    {
    case OASCredentialFieldNumber:
      if ([value rangeOfCharacterFromSet:[[NSCharacterSet decimalDigitCharacterSet] invertedSet]].location != NSNotFound
          || [value longLongValue] <= 0)
        return [NSString stringWithFormat:@"A whole number of %@.", [field unit] ?: @"units"];
      break;
    case OASCredentialFieldURL:
      url = [NSURL URLWithString:value];
      if (url == nil || [url host] == nil
          || !([[[url scheme] lowercaseString] isEqualToString:@"http"] || [[[url scheme] lowercaseString] isEqualToString:@"https"]))
        return @"An http or https URL.";
      break;
    case OASCredentialFieldChoice:
      if (![[field choices] containsObject:value])
        return [NSString stringWithFormat:@"One of %@.", [[field choiceTitles] componentsJoinedByString:@", "]];
      break;
    default:
      break;
    }
  return nil;
}

- (BOOL)isComplete
{
  for (OASCredentialField *field in [[self class] fields])
    if ([self problemOfField:field] != nil)
      return NO;
  return YES;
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
+ (NSArray *)fields
{
  OASCredentialField *name = OASField(@"name", @"Sent as", OASCredentialFieldText, NO,
                                      @"The header or parameter the key is sent in, when the service's description does not name one.");

  [name setExample:@"X-API-Key"];
  return @[ OASField(@"key", @"Key", OASCredentialFieldSecret, YES, @"The API key the service gave you."),
            name,
            OASChoiceField(@"in", @"Sent in", @"Where the key goes, when the service's description does not say.",
                           @[ @"header", @"query", @"cookie" ], @[ @"Header", @"Query parameter", @"Cookie" ]) ];
}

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
+ (NSArray *)fields { return OASUserAndPasswordFields(); }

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
+ (NSArray *)fields
{
  return @[ OASField(@"token", @"Token", OASCredentialFieldSecret, YES, @"Sent as \"Authorization: Bearer\" and the token.") ];
}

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
+ (NSArray *)fields
{
  return @[ OASField(@"headers", @"Headers", OASCredentialFieldHeaders, YES,
                     @"Sent with every request: each header's name, and its value, kept secret.") ];
}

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

- (id)valueOfField:(OASCredentialField *)field
{
  NSMutableArray *pairs = [NSMutableArray array];

  if ([field kind] != OASCredentialFieldHeaders)
    return [super valueOfField:field];
  for (NSString *name in [self headerNames])
    [pairs addObject:@[ name, [self secretNamed:name] ?: @"" ]];
  return [pairs count] > 0 ? pairs : nil;
}

- (void)setValue:(id)value ofField:(OASCredentialField *)field
{
  NSMutableDictionary *secrets = [NSMutableDictionary dictionary];
  NSMutableArray *names = [NSMutableArray array];

  if ([field kind] != OASCredentialFieldHeaders)
    {
      [super setValue:value ofField:field];
      return;
    }
  for (NSString *name in [self headerNames])
    [secrets setObject:[NSNull null] forKey:name];
  for (NSArray *pair in value)
    {
      NSString *name = [[pair firstObject] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];

      if ([name length] == 0)
        continue;
      [names addObject:name];
      [secrets setObject:[pair count] > 1 && [[pair objectAtIndex:1] length] > 0 ? [pair objectAtIndex:1] : [NSNull null]
                  forKey:name];
    }
  [self setSetting:[names count] > 0 ? [names componentsJoinedByString:@"\n"] : nil named:@"headers"];
  [self setSecrets:secrets];
}

- (NSString *)problemOfField:(OASCredentialField *)field
{
  NSCharacterSet *allowed = [NSCharacterSet characterSetWithCharactersInString:
    @"!#$%&'*+-.^_`|~0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz"];

  if ([field kind] == OASCredentialFieldHeaders)
    for (NSString *name in [self headerNames])
      if ([name rangeOfCharacterFromSet:[allowed invertedSet]].location != NSNotFound)
        return [NSString stringWithFormat:@"\u201C%@\u201D is not a header name.", name];
  return [super problemOfField:field];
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
+ (NSArray *)fields
{
  return @[ OASField(@"pkcs12", @"Certificate", OASCredentialFieldSecretFile, YES,
                     @"The PKCS #12 file (.p12, .pfx) with the certificate and its private key."),
            OASField(@"password", @"Password", OASCredentialFieldSecret, NO, @"The file's password.") ];
}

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
