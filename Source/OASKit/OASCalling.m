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
      NSArray *parts;

      if (![body isKindOfClass:[NSDictionary class]])
        {
          if (error != NULL)
            *error = OASCallingError(@"a multipart body is a dictionary of its parts");
          return NO;
        }
      parts = [OASBodyPart partsWithFields:body error:error];
      if (parts == nil)
        return NO;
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

@implementation OASSchema (OASCalling)

/* Its types but null; its type through a $ref. */
- (NSArray *)calledTypes
{
  OASSchema *schema = [[self document] resolve:self] ?: self;
  id type = [schema type];
  NSMutableArray *types = [NSMutableArray array];

  if ([type isKindOfClass:[NSString class]])
    [types addObject:type];
  else if ([type isKindOfClass:[NSArray class]])
    [types addObjectsFromArray:type];
  [types removeObject:@"null"];
  return types;
}

- (id)valueOfText:(NSString *)text error:(NSError **)error
{
  OASSchema *schema = [[self document] resolve:self] ?: self;
  NSArray *types = [schema calledTypes];
  NSString *trimmed = [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
  NSScanner *scanner = [NSScanner scannerWithString:trimmed];

  if ([types containsObject:@"integer"])
    {
      long long integer;

      if ([scanner scanLongLong:&integer] && [scanner isAtEnd])
        return [NSNumber numberWithLongLong:integer];
      if (error != NULL)
        *error = OASCallingError(@"%@ is not a whole number", text);
      return nil;
    }
  if ([types containsObject:@"number"])
    {
      double number;

      if ([scanner scanDouble:&number] && [scanner isAtEnd])
        return [NSNumber numberWithDouble:number];
      if (error != NULL)
        *error = OASCallingError(@"%@ is not a number", text);
      return nil;
    }
  if ([types containsObject:@"boolean"])
    {
      if ([trimmed isEqualToString:@"true"] || [trimmed isEqualToString:@"false"])
        return [NSNumber numberWithBool:[trimmed isEqualToString:@"true"]];
      if (error != NULL)
        *error = OASCallingError(@"%@ is not true or false", text);
      return nil;
    }
  if ([types containsObject:@"array"])
    {
      NSMutableArray *items = [NSMutableArray array];

      if ([trimmed length] == 0)
        return items;
      for (NSString *part in [trimmed componentsSeparatedByString:@","])
        {
          id item = [schema items] ? [[schema items] valueOfText:part error:error]
                                   : [part stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];

          if (item == nil)
            return nil;
          [items addObject:item];
        }
      return items;
    }
  if ([types containsObject:@"object"] || ([types count] == 0 && [[[schema properties] keys] count] > 0))
    {
      id object = [NSJSONSerialization JSONObjectWithData:[trimmed dataUsingEncoding:NSUTF8StringEncoding] options:0 error:NULL];

      if ([object isKindOfClass:[NSDictionary class]])
        return object;
      if (error != NULL)
        *error = OASCallingError(@"%@ is not a JSON object", text);
      return nil;
    }
  return text;
}

- (id)sampleValueAtDepth:(NSUInteger)depth
{
  OASSchema *schema = [[self document] resolve:self] ?: self;
  NSArray *types = [schema calledTypes];
  id enumerated = [schema enumValues];
  NSString *format = [schema format];

  if (depth > 6)
    return nil;
  if ([schema example] != nil)
    return OASFoundationValue([schema example]);
  if ([[schema examples] isKindOfClass:[NSArray class]] && [[schema examples] count] > 0)
    return OASFoundationValue([[schema examples] firstObject]);
  if ([schema defaultValue] != nil)
    return OASFoundationValue([schema defaultValue]);
  if ([enumerated isKindOfClass:[NSArray class]] && [enumerated count] > 0)
    return OASFoundationValue([enumerated firstObject]);
  if ([schema constValue] != nil)
    return OASFoundationValue([schema constValue]);
  if ([[schema oneOf] count] > 0 || [[schema anyOf] count] > 0)
    return [[[schema oneOf] ?: [schema anyOf] firstObject] sampleValueAtDepth:depth + 1];
  if ([types containsObject:@"integer"])
    return @0;
  if ([types containsObject:@"number"])
    return @0.0;
  if ([types containsObject:@"boolean"])
    return @NO;
  if ([types containsObject:@"array"])
    {
      id item = [[schema items] sampleValueAtDepth:depth + 1];

      return item ? @[ item ] : @[];
    }
  if ([types containsObject:@"string"])
    {
      if ([format isEqualToString:@"date-time"])
        return @"2026-01-01T00:00:00Z";
      if ([format isEqualToString:@"date"])
        return @"2026-01-01";
      if ([format isEqualToString:@"uuid"])
        return @"00000000-0000-0000-0000-000000000000";
      if ([format isEqualToString:@"email"])
        return @"someone@example.com";
      if ([format isEqualToString:@"uri"] || [format isEqualToString:@"url"])
        return @"https://example.com/";
      return @"text";
    }
  if ([types containsObject:@"object"] || [types count] == 0)
    {
      NSMutableDictionary *object = [NSMutableDictionary dictionary];
      NSMutableArray *parts = [NSMutableArray arrayWithObject:schema];

      NSUInteger i;

      [parts addObjectsFromArray:[schema allOf] ?: @[]];
      for (i = 0; i < [parts count] && i < 32; i++)
        {
          OASSchema *part = parts[i];
          OASSchema *resolved = [[self document] resolve:part] ?: part;

          for (NSString *key in [[resolved properties] keys])
            {
              OASSchema *property = [[resolved properties] objectForKey:key];
              OASSchema *resolvedProperty = [[self document] resolve:property] ?: property;
              id value = [[resolvedProperty readOnly] boolValue] ? nil : [property sampleValueAtDepth:depth + 1];

              if (value != nil)
                [object setObject:value forKey:key];
            }
          if (i > 0 && [resolved allOf] != nil)
            [parts addObjectsFromArray:[resolved allOf]];
        }
      return [types count] == 0 && [object count] == 0 ? nil : object;
    }
  return nil;
}

- (id)sampleValue
{
  return [self sampleValueAtDepth:0];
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
