#import "OASCalling.h"
#import "OASObject+Private.h"

/* A description's value as Foundation has it: its maps as dictionaries. */
static id OASFoundationValue(id value)
{
  if ([value isKindOfClass:[OASMap class]])
    {
      NSMutableDictionary *dictionary = [NSMutableDictionary dictionary];

      for (NSString *key in [value keys])
        [dictionary setObject:OASFoundationValue([value objectForKey:key]) forKey:key];
      return dictionary;
    }
  if ([value isKindOfClass:[NSArray class]])
    {
      NSMutableArray *array = [NSMutableArray array];

      for (id item in value)
        [array addObject:OASFoundationValue(item)];
      return array;
    }
  return value;
}

@implementation OASOperation (OASCalling)

- (NSArray *)effectiveParameters
{
  NSMutableArray *parameters = [NSMutableArray array];
  OASDocument *document = [self document];

  for (NSArray *list in @[ [[self pathItem] parameters] ?: @[], [self parameters] ?: @[] ])
    for (OASParameter *each in list)
      {
        OASParameter *parameter = [document resolve:each];
        NSUInteger i;

        if (![parameter isKindOfClass:[OASParameter class]])
          continue;
        for (i = 0; i < [parameters count]; i++)
          {
            OASParameter *other = parameters[i];

            if ([[other name] isEqualToString:[parameter name]] && [[other location] isEqualToString:[parameter location]])
              break;
          }
        if (i < [parameters count])
          [parameters replaceObjectAtIndex:i withObject:parameter];
        else
          [parameters addObject:parameter];
      }
  return parameters;
}

- (NSArray *)effectiveSecurity
{
  id security = OASFoundationValue([self security] ?: [[self document] security]);
  NSMutableArray *requirements = [NSMutableArray array];

  if (![security isKindOfClass:[NSArray class]])
    return @[];
  for (id requirement in security)
    if ([requirement isKindOfClass:[NSDictionary class]])
      [requirements addObject:requirement];
  return requirements;
}

- (NSArray *)effectiveServers
{
  if ([[self servers] count] > 0)
    return [self servers];
  if ([[[self pathItem] servers] count] > 0)
    return [[self pathItem] servers];
  return [[self document] servers] ?: @[];
}

- (OASRequestBody *)resolvedBody
{
  id body = [self requestBody] ? [[self document] resolve:[self requestBody]] : nil;

  return [body isKindOfClass:[OASRequestBody class]] ? body : nil;
}

- (NSArray *)missingValuesIn:(NSDictionary *)values body:(id)body
{
  NSMutableArray *missing = [NSMutableArray array];

  for (OASParameter *parameter in [self effectiveParameters])
    if (([[parameter required] boolValue] || [[parameter location] isEqualToString:@"path"])
        && [values objectForKey:[parameter name]] == nil)
      [missing addObject:[parameter name]];
  if ([[[self resolvedBody] required] boolValue] && body == nil)
    [missing addObject:@"body"];
  return missing;
}

static NSError *OASCallingError(NSString *format, ...)
{
  va_list args;
  NSString *message;

  va_start(args, format);
  message = [[NSString alloc] initWithFormat:format arguments:args];
  va_end(args);
  return [NSError errorWithDomain:OASRuntimeErrorDomain code:OASRuntimeErrorBadValue
                         userInfo:@{ NSLocalizedDescriptionKey : message }];
}

/* A parameter given in content: its value as that media type's text. */
static id OASContentValue(OASParameter *parameter, id value)
{
  NSString *type = [[[parameter content] keys] firstObject];
  NSData *data;

  if (![type hasSuffix:@"json"] || [value isKindOfClass:[NSString class]])
    return value;
  if (![NSJSONSerialization isValidJSONObject:@[ value ]])
    return nil;
  data = [NSJSONSerialization dataWithJSONObject:@[ value ] options:0 error:NULL];
  return [[NSString alloc] initWithData:[data subdataWithRange:NSMakeRange(1, [data length] - 2)] encoding:NSUTF8StringEncoding];
}

- (BOOL)setBody:(id)body mediaType:(NSString *)mediaType of:(OASRequest *)request error:(NSError **)error
{
  OASRequestBody *requestBody = [self resolvedBody];
  NSString *type = mediaType ?: [[[requestBody content] keys] firstObject] ?: @"application/json";
  NSString *bare = [[[type componentsSeparatedByString:@";"] firstObject] lowercaseString];

  if ([bare isEqualToString:@"application/json"] || [bare hasSuffix:@"+json"])
    {
      if (![request setJSONBody:body error:error])
        return NO;
      [request setContentType:type];
      return YES;
    }
  if ([bare isEqualToString:@"application/x-www-form-urlencoded"])
    {
      if (![body isKindOfClass:[NSDictionary class]])
        {
          if (error != NULL)
            *error = OASCallingError(@"a form body is a dictionary of its fields");
          return NO;
        }
      [request setFormBody:body];
      return YES;
    }
  if ([bare isEqualToString:@"multipart/form-data"])
    {
      NSMutableArray *parts = [NSMutableArray array];

      if (![body isKindOfClass:[NSDictionary class]])
        {
          if (error != NULL)
            *error = OASCallingError(@"a multipart body is a dictionary of its parts");
          return NO;
        }
      for (NSString *name in [[body allKeys] sortedArrayUsingSelector:@selector(compare:)])
        {
          id value = [body objectForKey:name];

          if ([value isKindOfClass:[NSData class]])
            [parts addObject:[OASBodyPart partNamed:name data:value fileName:name contentType:@"application/octet-stream"]];
          else if ([value isKindOfClass:[NSString class]] || [value isKindOfClass:[NSNumber class]])
            [parts addObject:[OASBodyPart partNamed:name text:OASParameterScalarText(value)]];
          else if ([NSJSONSerialization isValidJSONObject:value])
            [parts addObject:[OASBodyPart partNamed:name data:[NSJSONSerialization dataWithJSONObject:value options:0 error:NULL]
                                           fileName:nil contentType:@"application/json"]];
          else
            {
              if (error != NULL)
                *error = OASCallingError(@"the part %@ cannot carry %@", name, value);
              return NO;
            }
        }
      [request setMultipartBody:parts];
      return YES;
    }
  if ([body isKindOfClass:[NSString class]])
    body = [body dataUsingEncoding:NSUTF8StringEncoding];
  if (![body isKindOfClass:[NSData class]])
    {
      if (error != NULL)
        *error = OASCallingError(@"a %@ body is data or text", type);
      return NO;
    }
  [request setBody:body];
  [request setContentType:type];
  return YES;
}

- (OASRequest *)requestWithValues:(NSDictionary *)values body:(id)body mediaType:(NSString *)mediaType error:(NSError **)error
{
  OASRequest *request;
  NSArray *missing = [self missingValuesIn:values body:body];

  if ([self method] == nil || [self path] == nil)
    {
      if (error != NULL)
        *error = OASCallingError(@"the operation is not on a path");
      return nil;
    }
  if ([missing count] > 0)
    {
      if (error != NULL)
        *error = OASCallingError(@"%@ needs %@", [self operationId] ?: [self path], [missing componentsJoinedByString:@", "]);
      return nil;
    }
  request = [OASRequest requestWithMethod:[self method] path:[self path]];
  [request setOperationId:[self operationId]];
  [request setSecurity:[self effectiveSecurity]];
  for (OASParameter *parameter in [self effectiveParameters])
    {
      id value = [values objectForKey:[parameter name]];
      OASParameterLocation location = OASParameterInQuery;
      OASParameterStyle style = OASParameterStyleDefault;
      BOOL explode, done;

      if (value == nil)
        continue;
      if (!OASParameterLocationNamed([parameter location], &location) || !OASParameterStyleNamed([parameter style], &style)
          || !OASParameterStyleFits(style, location))
        {
          if (error != NULL)
            *error = OASCallingError(@"the parameter %@ has no style it can be sent in", [parameter name]);
          return nil;
        }
      if ([parameter content] != nil)
        {
          value = OASContentValue(parameter, value);
          if (value == nil)
            {
              if (error != NULL)
                *error = OASCallingError(@"the parameter %@ is not JSON", [parameter name]);
              return nil;
            }
        }
      explode = [parameter explode] ? [[parameter explode] boolValue]
                                    : (style == OASParameterStyleDefault ? (location == OASParameterInQuery || location == OASParameterInCookie)
                                                                         : style == OASParameterStyleForm);
      switch (location)
        {
        case OASParameterInPath:
          done = [request setValue:value forPathParameter:[parameter name] style:style explode:explode error:error];
          break;
        case OASParameterInQuery:
          done = [request addValue:value forQueryParameter:[parameter name] style:style explode:explode
                     allowReserved:[[parameter allowReserved] boolValue] error:error];
          break;
        case OASParameterInHeader:
          done = [request setValue:value forHeader:[parameter name] explode:explode error:error];
          break;
        default:
          done = [request addValue:value forCookie:[parameter name] explode:explode error:error];
          break;
        }
      if (!done)
        return nil;
    }
  if (body != nil && ![self setBody:body mediaType:mediaType of:request error:error])
    return nil;
  return request;
}

@end

@implementation OASServer (OASCalling)

- (NSURL *)URLWithVariables:(NSDictionary *)variables
{
  NSMutableString *text = [[self url] mutableCopy];

  for (NSString *name in [[self variables] keys])
    {
      NSString *value = [variables objectForKey:name] ?: [[[self variables] objectForKey:name] defaultValue] ?: @"";

      [text replaceOccurrencesOfString:[NSString stringWithFormat:@"{%@}", name] withString:value
                               options:0 range:NSMakeRange(0, [text length])];
    }
  return text ? [NSURL URLWithString:text] : nil;
}

@end

@implementation OASSecurityScheme (OASCalling)

static NSURL *OASURL(NSString *text)
{
  return [text length] > 0 ? [NSURL URLWithString:text] : nil;
}

static OASAuthFlow *OASFlowOf(OASOAuthFlow *flow)
{
  NSMutableDictionary *scopes = [NSMutableDictionary dictionary];
  id given = [flow scopes];

  if (flow == nil)
    return nil;
  if ([given isKindOfClass:[OASMap class]])
    for (NSString *key in [given keys])
      [scopes setObject:[[given objectForKey:key] description] forKey:key];
  else if ([given isKindOfClass:[NSDictionary class]])
    for (NSString *key in given)
      [scopes setObject:[[given objectForKey:key] description] forKey:key];
  return [OASAuthFlow flowWithAuthorizationURL:OASURL([flow authorizationUrl]) tokenURL:OASURL([flow tokenUrl])
                                    refreshURL:OASURL([flow refreshUrl]) scopes:scopes];
}

- (OASAuthScheme *)authScheme
{
  OASSecurityScheme *scheme = [[self document] resolve:self];
  NSString *type = [scheme type];

  if ([type isEqualToString:@"apiKey"])
    {
      OASParameterLocation location = OASParameterInHeader;

      if ([scheme name] == nil || !OASParameterLocationNamed([scheme location], &location) || location == OASParameterInPath)
        return nil;
      return [OASAuthScheme APIKeyNamed:[scheme name] in:location];
    }
  if ([type isEqualToString:@"http"])
    return [scheme scheme] ? [OASAuthScheme HTTPWithScheme:[scheme scheme] bearerFormat:[scheme bearerFormat]] : nil;
  if ([type isEqualToString:@"oauth2"])
    {
      NSMutableDictionary *flows = [NSMutableDictionary dictionary];
      OASOAuthFlows *given = [scheme flows];
      NSDictionary *each = @{ OASFlowImplicit : [given implicit] ?: [NSNull null],
                              OASFlowPassword : [given password] ?: [NSNull null],
                              OASFlowClientCredentials : [given clientCredentials] ?: [NSNull null],
                              OASFlowAuthorizationCode : [given authorizationCode] ?: [NSNull null] };

      for (NSString *name in each)
        if ([each objectForKey:name] != [NSNull null])
          [flows setObject:OASFlowOf([each objectForKey:name]) forKey:name];
      return [OASAuthScheme OAuth2WithFlows:flows];
    }
  if ([type isEqualToString:@"openIdConnect"])
    return OASURL([scheme openIdConnectUrl]) ? [OASAuthScheme openIDConnectWithURL:OASURL([scheme openIdConnectUrl])] : nil;
  if ([type isEqualToString:@"mutualTLS"])
    return [OASAuthScheme mutualTLS];
  return nil;
}

@end

@implementation OASDocument (OASCalling)

- (NSDictionary *)authSchemes
{
  NSMutableDictionary *schemes = [NSMutableDictionary dictionary];
  OASMap *given = [[self components] securitySchemes];

  for (NSString *name in [given keys])
    {
      OASAuthScheme *scheme = [[given objectForKey:name] authScheme];

      if (scheme != nil)
        [schemes setObject:scheme forKey:name];
    }
  return schemes;
}

@end
