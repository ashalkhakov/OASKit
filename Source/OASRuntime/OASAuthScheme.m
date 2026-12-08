#import "OASAuthScheme.h"
#import "OASSecretStore.h"
#import "OASRuntimePrivate.h"

NSString *const OASFlowImplicit = @"implicit";
NSString *const OASFlowPassword = @"password";
NSString *const OASFlowClientCredentials = @"clientCredentials";
NSString *const OASFlowAuthorizationCode = @"authorizationCode";
NSString *const OASFlowDeviceAuthorization = @"deviceAuthorization";

@implementation OASAuthFlow

+ (instancetype)flowWithAuthorizationURL:(NSURL *)authorizationURL tokenURL:(NSURL *)tokenURL
                              refreshURL:(NSURL *)refreshURL scopes:(NSDictionary *)scopes
{
  OASAuthFlow *flow = [[self alloc] init];

  flow->_authorizationURL = [authorizationURL copy];
  flow->_tokenURL = [tokenURL copy];
  flow->_refreshURL = [refreshURL copy];
  flow->_scopes = [scopes copy] ?: @{};
  return flow;
}

@end

@implementation OASAuthScheme

- (instancetype)initWithType:(OASAuthSchemeType)type
{
  if ((self = [super init]) != nil)
    {
      _type = type;
      _flows = @{};
    }
  return self;
}

+ (instancetype)APIKeyNamed:(NSString *)name in:(OASParameterLocation)location
{
  OASAuthScheme *scheme = [[self alloc] initWithType:OASAuthSchemeAPIKey];

  scheme->_name = [name copy];
  scheme->_location = location;
  return scheme;
}

+ (instancetype)HTTPWithScheme:(NSString *)name bearerFormat:(NSString *)bearerFormat
{
  OASAuthScheme *scheme = [[self alloc] initWithType:OASAuthSchemeHTTP];

  scheme->_scheme = [[name lowercaseString] copy];
  scheme->_bearerFormat = [bearerFormat copy];
  return scheme;
}

+ (instancetype)OAuth2WithFlows:(NSDictionary *)flows
{
  OASAuthScheme *scheme = [[self alloc] initWithType:OASAuthSchemeOAuth2];

  scheme->_flows = [flows copy];
  return scheme;
}

+ (instancetype)openIDConnectWithURL:(NSURL *)URL
{
  OASAuthScheme *scheme = [[self alloc] initWithType:OASAuthSchemeOpenIDConnect];

  scheme->_openIDConnectURL = [URL copy];
  return scheme;
}

+ (instancetype)mutualTLS
{
  return [[self alloc] initWithType:OASAuthSchemeMutualTLS];
}

@end

@implementation OASSecretStore

- (instancetype)init
{
  [self doesNotRecognizeSelector:_cmd];
  return [self initWithServiceName:@""];
}

- (instancetype)initWithServiceName:(NSString *)serviceName
{
  if ((self = [super init]) != nil)
    _serviceName = [serviceName copy];
  return self;
}

- (NSDictionary *)secretsForAccount:(NSString *)account
{
  return OASSystemSecrets(_serviceName, account);
}

- (BOOL)setSecrets:(NSDictionary *)secrets forAccount:(NSString *)account
{
  return OASSystemSetSecrets(secrets, _serviceName, account);
}

@end

@implementation OASMemorySecretStore
{
  NSMutableDictionary *_accounts;
}

- (instancetype)init
{
  if ((self = [super init]) != nil)
    _accounts = [NSMutableDictionary dictionary];
  return self;
}

- (NSDictionary *)secretsForAccount:(NSString *)account
{
  @synchronized(self)
    {
      return [_accounts objectForKey:account];
    }
}

- (BOOL)setSecrets:(NSDictionary *)secrets forAccount:(NSString *)account
{
  @synchronized(self)
    {
      if (secrets != nil)
        [_accounts setObject:[secrets copy] forKey:account];
      else
        [_accounts removeObjectForKey:account];
    }
  return YES;
}

@end
