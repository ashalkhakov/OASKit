#import "OASImportPrivate.h"
#import "OASObject+Private.h"

static NSString *const OASPostmanSchema = @"https://schema.getpostman.com/json/collection/v2.1.0/collection.json";

/* Postman's order for an object's keys; others after them, sorted. */
static id OASInPostmanOrder(id value)
{
  static NSArray *order;
  NSMutableArray *keys, *values;

  if (order == nil)
    order = @[ @"_postman_id", @"key", @"name", @"value", @"type", @"in", @"description", @"schema", @"info", @"auth",
               @"method", @"header", @"body", @"mode", @"raw", @"urlencoded", @"formdata", @"options", @"language",
               @"url", @"host", @"path", @"query", @"variable", @"request", @"response", @"item" ];
  if ([value isKindOfClass:[NSArray class]])
    {
      values = [NSMutableArray array];
      for (id each in value)
        [values addObject:OASInPostmanOrder(each)];
      return values;
    }
  if (![value isKindOfClass:[NSDictionary class]])
    return value;
  keys = [NSMutableArray array];
  values = [NSMutableArray array];
  for (NSString *key in order)
    if ([value objectForKey:key] != nil)
      [keys addObject:key];
  for (NSString *key in [[value allKeys] sortedArrayUsingSelector:@selector(compare:)])
    if (![order containsObject:key])
      [keys addObject:key];
  for (NSString *key in keys)
    [values addObject:OASInPostmanOrder([value objectForKey:key])];
  return [OASMap mapWithObjects:values forKeys:keys];
}

static NSDictionary *OASPair(NSString *key, NSString *value)
{
  return @{ @"key" : key, @"value" : value ?: @"" };
}

static NSString *OASTextOf(id value)
{
  NSData *data;

  if (value == nil || [value isKindOfClass:[NSString class]])
    return value;
  if ([value isKindOfClass:[NSNumber class]])
    return OASImportString(value);
  if ([value isKindOfClass:[OASMap class]])
    {
      NSMutableDictionary *plain = [NSMutableDictionary dictionary];

      for (NSString *key in [value keys])
        [plain setObject:[value objectForKey:key] forKey:key];
      value = plain;
    }
  data = [NSJSONSerialization isValidJSONObject:value] ? [NSJSONSerialization dataWithJSONObject:value options:0 error:NULL] : nil;
  return data ? [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] : [value description];
}

/* A security scheme as Postman signs in, its secrets variables to fill
 * in; nil for one Postman sets elsewhere (a client certificate). */
static NSDictionary *OASPostmanAuthOf(NSString *name, OASSecurityScheme *scheme, NSArray *scopes, NSMutableOrderedSet *variables)
{
  NSString *type = [scheme type], *httpScheme = [[scheme scheme] lowercaseString];
  NSString *(^variable)(NSString *) = ^NSString *(NSString *suffix) {
    NSString *variableName = [NSString stringWithFormat:@"%@%@", name, suffix];

    [variables addObject:variableName];
    return [NSString stringWithFormat:@"{{%@}}", variableName];
  };

  if ([type isEqualToString:@"apiKey"])
    return @{ @"type" : @"apikey", @"apikey" : @[ OASPair(@"key", [scheme name]), OASPair(@"value", variable(@"")),
                                                  OASPair(@"in", [[scheme location] isEqualToString:@"query"] ? @"query" : @"header") ] };
  if ([type isEqualToString:@"http"] && [httpScheme isEqualToString:@"bearer"])
    return @{ @"type" : @"bearer", @"bearer" : @[ OASPair(@"token", variable(@"Token")) ] };
  if ([type isEqualToString:@"http"] && ([httpScheme isEqualToString:@"basic"] || [httpScheme isEqualToString:@"digest"]))
    return @{ @"type" : httpScheme, httpScheme : @[ OASPair(@"username", variable(@"User")), OASPair(@"password", variable(@"Password")) ] };
  if ([type isEqualToString:@"http"] && [httpScheme isEqualToString:@"oauth"])
    return @{ @"type" : @"oauth1", @"oauth1" : @[ OASPair(@"consumerKey", variable(@"ConsumerKey")),
                                                  OASPair(@"consumerSecret", variable(@"ConsumerSecret")),
                                                  OASPair(@"token", variable(@"Token")), OASPair(@"tokenSecret", variable(@"TokenSecret")),
                                                  OASPair(@"signatureMethod", @"HMAC-SHA1"), OASPair(@"addParamsToHeader", @"true") ] };
  if ([type isEqualToString:@"http"] && [httpScheme isEqualToString:@"aws4-hmac-sha256"])
    return @{ @"type" : @"awsv4", @"awsv4" : @[ OASPair(@"accessKey", variable(@"AccessKey")), OASPair(@"secretKey", variable(@"SecretKey")),
                                                OASPair(@"region", variable(@"Region")), OASPair(@"service", variable(@"Service")) ] };
  if ([type isEqualToString:@"http"])
    return @{ @"type" : @"apikey", @"apikey" : @[ OASPair(@"key", @"Authorization"),
                                                  OASPair(@"value", [NSString stringWithFormat:@"%@ %@", [scheme scheme], variable(@"")]),
                                                  OASPair(@"in", @"header") ] };
  if ([type isEqualToString:@"oauth2"] || [type isEqualToString:@"openIdConnect"])
    {
      OASOAuthFlows *flows = [scheme flows];
      NSString *grant = @"authorization_code_with_pkce";
      OASOAuthFlow *flow = [flows authorizationCode];
      NSMutableArray *settings = [NSMutableArray array];

      if (flow == nil && [flows clientCredentials] != nil)
        {
          grant = @"client_credentials";
          flow = [flows clientCredentials];
        }
      else if (flow == nil && [flows password] != nil)
        {
          grant = @"password_credentials";
          flow = [flows password];
        }
      else if (flow == nil && [flows implicit] != nil)
        {
          grant = @"implicit";
          flow = [flows implicit];
        }
      [settings addObject:OASPair(@"grant_type", grant)];
      [settings addObject:OASPair(@"authUrl", [flow authorizationUrl] ?: [scheme openIdConnectUrl] ?: @"")];
      [settings addObject:OASPair(@"accessTokenUrl", [flow tokenUrl] ?: @"")];
      [settings addObject:OASPair(@"clientId", variable(@"ClientId"))];
      [settings addObject:OASPair(@"clientSecret", variable(@"ClientSecret"))];
      [settings addObject:OASPair(@"scope", [([type isEqualToString:@"openIdConnect"] ? [@[ @"openid" ] arrayByAddingObjectsFromArray:scopes] : scopes)
                                              componentsJoinedByString:@" "])];
      if ([grant isEqualToString:@"password_credentials"])
        {
          [settings addObject:OASPair(@"username", variable(@"User"))];
          [settings addObject:OASPair(@"password", variable(@"Password"))];
        }
      return @{ @"type" : @"oauth2", @"oauth2" : settings };
    }
  return nil;
}

@implementation OASDocument (OASPostman)

/* The first requirement's way of signing in: its first scheme Postman's
 * auth, its other API keys headers or query parameters. */
- (NSDictionary *)postmanAuthFor:(NSArray *)security headers:(NSMutableArray *)headers query:(NSMutableArray *)query
                       variables:(NSMutableOrderedSet *)variables
{
  id requirement = [security firstObject];
  NSArray *names = [requirement isKindOfClass:[OASMap class]] ? [requirement keys]
                 : [requirement isKindOfClass:[NSDictionary class]] ? [[requirement allKeys] sortedArrayUsingSelector:@selector(compare:)] : nil;
  NSDictionary *auth = nil;

  if (security != nil && [security count] == 0)
    return @{ @"type" : @"noauth" };
  for (NSString *name in names)
    {
      OASSecurityScheme *scheme = (OASSecurityScheme *)[self resolve:[[[self components] securitySchemes] objectForKey:name]];
      NSArray *scopes = [[requirement objectForKey:name] isKindOfClass:[NSArray class]] ? [requirement objectForKey:name] : @[];

      if (scheme == nil)
        continue;
      if (auth == nil && ![[scheme location] isEqualToString:@"cookie"])
        {
          auth = OASPostmanAuthOf(name, scheme, scopes, variables);
          if (auth != nil)
            continue;
        }
      if ([[scheme type] isEqualToString:@"apiKey"])
        {
          [variables addObject:name];
          if ([[scheme location] isEqualToString:@"query"])
            [query addObject:OASPair([scheme name], [NSString stringWithFormat:@"{{%@}}", name])];
          else if ([[scheme location] isEqualToString:@"cookie"])
            [headers addObject:OASPair(@"Cookie", [NSString stringWithFormat:@"%@={{%@}}", [scheme name], name])];
          else
            [headers addObject:OASPair([scheme name], [NSString stringWithFormat:@"{{%@}}", name])];
        }
    }
  return auth;
}

- (NSDictionary *)postmanItemNamed:(NSString *)name operation:(OASOperation *)operation file:(OASRequestFile *)file
                           baseURL:(NSString *)baseURL variables:(NSMutableOrderedSet *)variables
{
  NSMutableArray *path = [NSMutableArray array], *query = [NSMutableArray array], *headers = [NSMutableArray array];
  NSMutableArray *pathVariables = [NSMutableArray array], *cookies = [NSMutableArray array];
  NSMutableDictionary *request = [NSMutableDictionary dictionary], *url = [NSMutableDictionary dictionary];
  NSString *server = [[[operation effectiveServers] firstObject] url];
  NSString *host = [operation servers] != nil && server != nil ? server : @"{{baseUrl}}";
  NSDictionary *auth;
  NSString *raw, *type = [file mediaType];

  for (NSString *piece in [[operation path] componentsSeparatedByString:@"/"])
    if ([piece length] > 0)
      [path addObject:[piece hasPrefix:@"{"] && [piece hasSuffix:@"}"]
                        ? [@":" stringByAppendingString:[piece substringWithRange:NSMakeRange(1, [piece length] - 2)]] : piece];
  for (OASParameter *parameter in [operation effectiveParameters])
    {
      NSString *value = [[file values] objectForKey:[parameter name]];

      if ([[parameter location] isEqualToString:@"path"])
        [pathVariables addObject:OASPair([parameter name], value)];
      else if (value == nil)
        continue;
      else if ([[parameter location] isEqualToString:@"query"])
        [query addObject:OASPair([parameter name], value)];
      else if ([[parameter location] isEqualToString:@"header"])
        [headers addObject:OASPair([parameter name], value)];
      else if ([[parameter location] isEqualToString:@"cookie"])
        [cookies addObject:[NSString stringWithFormat:@"%@=%@", [parameter name], value]];
    }
  if ([cookies count] > 0)
    [headers addObject:OASPair(@"Cookie", [cookies componentsJoinedByString:@"; "])];
  auth = [operation security] != nil || [self security] != nil
    ? [self postmanAuthFor:[operation security] ?: [self security] headers:headers query:query variables:variables] : nil;
  if ([[file bodyText] length] > 0)
    {
      NSString *bare = [[[[type ?: @"application/json" componentsSeparatedByString:@";"] firstObject]
                          stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]] lowercaseString];
      id fields = [bare isEqualToString:@"application/x-www-form-urlencoded"] || [bare isEqualToString:@"multipart/form-data"]
        ? OASImportJSONValue([file bodyText]) : nil;

      if ([fields isKindOfClass:[OASMap class]])
        {
          NSMutableArray *pairs = [NSMutableArray array];

          for (NSString *key in [fields keys])
            [pairs addObject:[bare hasPrefix:@"multipart"] ? @{ @"key" : key, @"value" : OASTextOf([fields objectForKey:key]) ?: @"", @"type" : @"text" }
                                                          : OASPair(key, OASTextOf([fields objectForKey:key]))];
          [request setObject:[bare hasPrefix:@"multipart"] ? @{ @"mode" : @"formdata", @"formdata" : pairs }
                                                         : @{ @"mode" : @"urlencoded", @"urlencoded" : pairs }
                      forKey:@"body"];
        }
      else
        {
          [headers addObject:OASPair(@"Content-Type", type ?: @"application/json")];
          [request setObject:@{ @"mode" : @"raw", @"raw" : [file bodyText],
                                @"options" : @{ @"raw" : @{ @"language" : [bare hasSuffix:@"json"] ? @"json"
                                                                            : [bare hasSuffix:@"xml"] ? @"xml" : @"text" } } }
                      forKey:@"body"];
        }
    }
  raw = [NSString stringWithFormat:@"%@/%@", host, [path componentsJoinedByString:@"/"]];
  if ([query count] > 0)
    {
      NSMutableArray *parts = [NSMutableArray array];

      for (NSDictionary *pair in query)
        [parts addObject:[NSString stringWithFormat:@"%@=%@", [pair objectForKey:@"key"], [pair objectForKey:@"value"]]];
      raw = [NSString stringWithFormat:@"%@?%@", raw, [parts componentsJoinedByString:@"&"]];
      [url setObject:query forKey:@"query"];
    }
  [url setObject:raw forKey:@"raw"];
  [url setObject:@[ host ] forKey:@"host"];
  [url setObject:path forKey:@"path"];
  if ([pathVariables count] > 0)
    [url setObject:pathVariables forKey:@"variable"];
  [request setObject:[[operation method] uppercaseString] forKey:@"method"];
  [request setObject:headers forKey:@"header"];
  [request setObject:url forKey:@"url"];
  if ([[operation descriptionText] length] > 0)
    [request setObject:[operation descriptionText] forKey:@"description"];
  if (auth != nil)
    [request setObject:auth forKey:@"auth"];
  return @{ @"name" : name, @"request" : request, @"response" : @[] };
}

- (NSData *)postmanCollectionNamed:(NSString *)name baseURL:(NSURL *)baseURL requests:(NSArray<OASNamedRequest *> *)requests
{
  NSMutableArray *items = [NSMutableArray array], *folders = [NSMutableArray array], *variableList = [NSMutableArray array];
  NSMutableDictionary *folderItems = [NSMutableDictionary dictionary], *root = [NSMutableDictionary dictionary];
  NSMutableOrderedSet *variables = [NSMutableOrderedSet orderedSet];
  NSString *base = [baseURL absoluteString] ?: [[[self servers] firstObject] url] ?: @"";

  while ([base hasSuffix:@"/"])
    base = [base substringToIndex:[base length] - 1];
  for (OASTag *tag in [self tags])
    if ([tag name] != nil && [folderItems objectForKey:[tag name]] == nil)
      {
        [folderItems setObject:[NSMutableArray array] forKey:[tag name]];
        [folders addObject:[tag name]];
      }
  for (OASOperation *operation in [self operations])
    {
      NSString *tag = [[operation tags] firstObject];
      NSMutableArray *into = items;
      BOOL any = NO;

      if (tag != nil)
        {
          if ([folderItems objectForKey:tag] == nil)
            {
              [folderItems setObject:[NSMutableArray array] forKey:tag];
              [folders addObject:tag];
            }
          into = [folderItems objectForKey:tag];
        }
      for (OASNamedRequest *named in requests)
        if ([[[named file] operationId] isEqualToString:[operation operationId]])
          {
            [into addObject:[self postmanItemNamed:[[[named path] lastPathComponent] stringByDeletingPathExtension]
                                         operation:operation file:[named file] baseURL:base variables:variables]];
            any = YES;
          }
      if (!any)
        [into addObject:[self postmanItemNamed:[operation summary] ?: [operation operationId] ?: [NSString stringWithFormat:@"%@ %@", [[operation method] uppercaseString], [operation path]]
                                     operation:operation file:[OASRequestFile fileForOperation:operation service:nil]
                                       baseURL:base variables:variables]];
    }
  for (NSString *folder in [folders reverseObjectEnumerator])
    if ([[folderItems objectForKey:folder] count] > 0)
      {
        NSMutableDictionary *item = [NSMutableDictionary dictionaryWithObjectsAndKeys:folder, @"name", [folderItems objectForKey:folder], @"item", nil];

        for (OASTag *tag in [self tags])
          if ([[tag name] isEqualToString:folder] && [[tag descriptionText] length] > 0)
            [item setObject:[tag descriptionText] forKey:@"description"];
        [items insertObject:item atIndex:0];
      }
  [root setObject:@{ @"_postman_id" : [[[NSUUID UUID] UUIDString] lowercaseString], @"name" : name,
                     @"description" : [[self info] descriptionText] ?: @"", @"schema" : OASPostmanSchema }
           forKey:@"info"];
  [root setObject:items forKey:@"item"];
  [variableList addObject:@{ @"key" : @"baseUrl", @"value" : base, @"type" : @"string" }];
  for (NSString *variable in variables)
    [variableList addObject:@{ @"key" : variable, @"value" : @"", @"type" : @"string" }];
  [root setObject:variableList forKey:@"variable"];
  return [[OASWriter JSONTextOfValue:OASInPostmanOrder(root)] dataUsingEncoding:NSUTF8StringEncoding];
}

@end
