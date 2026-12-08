#import "OASValidator.h"

@implementation OASValidator

static void OASAdd(NSMutableArray *problems, OASObject *object, OASProblemSeverity severity, NSString *format, ...)
{
  va_list args;
  NSString *message;

  va_start(args, format);
  message = [[NSString alloc] initWithFormat:format arguments:args];
  va_end(args);
  [problems addObject:[OASProblem problemWithMessage:message severity:severity object:object]];
}

/* The names a path template has in braces. */
static NSArray *OASTemplateNames(NSString *path)
{
  NSMutableArray *names = [NSMutableArray array];
  NSScanner *scanner = [NSScanner scannerWithString:path];

  [scanner setCharactersToBeSkipped:nil];
  while (![scanner isAtEnd])
    {
      NSString *name = nil;

      [scanner scanUpToString:@"{" intoString:NULL];
      if (![scanner scanString:@"{" intoString:NULL])
        break;
      if ([scanner scanUpToString:@"}" intoString:&name] && [scanner scanString:@"}" intoString:NULL])
        [names addObject:name];
    }
  return names;
}

static BOOL OASIsStatusKey(NSString *key)
{
  NSUInteger i;

  if ([key isEqualToString:@"default"])
    return YES;
  if ([key length] != 3 || [key characterAtIndex:0] < '1' || [key characterAtIndex:0] > '5')
    return NO;
  if ([[key substringFromIndex:1] isEqualToString:@"XX"])
    return YES;
  for (i = 1; i < 3; i++)
    if (!isdigit([key characterAtIndex:i]))
      return NO;
  return YES;
}

+ (void)checkSecurity:(NSArray *)security of:(OASObject *)object document:(OASDocument *)document problems:(NSMutableArray *)problems
{
  OASMap *schemes = [[document components] securitySchemes];

  if (security != nil && ![security isKindOfClass:[NSArray class]])
    {
      OASAdd(problems, object, OASProblemError, @"security should be an array of requirements");
      return;
    }
  for (id requirement in security)
    {
      if (![requirement isKindOfClass:[OASMap class]])
        {
          OASAdd(problems, object, OASProblemError, @"a security requirement should be an object");
          continue;
        }
      for (NSString *name in [requirement keys])
        if ([schemes objectForKey:name] == nil)
          OASAdd(problems, object, OASProblemError, @"the security requirement names %@, which is not a security scheme", name);
    }
}

+ (void)checkParameter:(OASParameter *)given document:(OASDocument *)document problems:(NSMutableArray *)problems
{
  OASParameter *parameter = [document resolve:given];
  NSString *location = [parameter location];

  if (parameter == nil || [parameter ref] != nil)
    return;
  if ([parameter name] == nil)
    OASAdd(problems, parameter, OASProblemError, @"a parameter needs a name");
  if (location == nil)
    OASAdd(problems, parameter, OASProblemError, @"the parameter %@ needs 'in'", [parameter name] ?: @"");
  else if (![@[ @"query", @"header", @"path", @"cookie" ] containsObject:location])
    OASAdd(problems, parameter, OASProblemError, @"the parameter %@ is in '%@': it should be query, header, path or cookie",
           [parameter name] ?: @"", location);
  if ([location isEqualToString:@"path"] && ![[parameter required] boolValue])
    OASAdd(problems, parameter, OASProblemError, @"the path parameter %@ should be required: true", [parameter name] ?: @"");
  if (([parameter schema] == nil) == ([parameter content] == nil))
    OASAdd(problems, parameter, OASProblemError, @"the parameter %@ needs either a schema or content, not both", [parameter name] ?: @"");
}

+ (NSArray *)problemsInDocument:(OASDocument *)document
{
  NSMutableArray *problems = [NSMutableArray array];
  NSMutableDictionary *operationIds = [NSMutableDictionary dictionary];
  NSString *openapi = [document openapi];
  BOOL v30 = [document isVersion30];

  if (openapi == nil)
    OASAdd(problems, document, OASProblemError, @"the description needs 'openapi', the version of the specification it follows");
  else if (![openapi hasPrefix:@"3.0."] && ![openapi hasPrefix:@"3.1."])
    OASAdd(problems, document, OASProblemError, @"openapi is %@: only 3.0.x and 3.1.x are read", openapi);
  if ([document info] == nil)
    OASAdd(problems, document, OASProblemError, @"the description needs 'info'");
  else
    {
      if ([[document info] title] == nil)
        OASAdd(problems, [document info], OASProblemError, @"info needs a title");
      if ([[document info] version] == nil)
        OASAdd(problems, [document info], OASProblemError, @"info needs a version");
    }
  if (v30 && [document paths] == nil)
    OASAdd(problems, document, OASProblemError, @"an OpenAPI 3.0 description needs 'paths'");
  [self checkSecurity:[document security] of:document document:document problems:problems];

  [[document paths] enumerateKeysAndObjectsUsingBlock:^(NSString *path, OASPathItem *item, BOOL *stop) {
    if (![path hasPrefix:@"/"])
      OASAdd(problems, item, OASProblemError, @"the path %@ should begin with /", path);
    for (OASOperation *operation in [item operations])
      {
        NSMutableSet *declared = [NSMutableSet set];
        NSString *operationId = [operation operationId];

        if (operationId != nil)
          {
            if ([operationIds objectForKey:operationId] != nil)
              OASAdd(problems, operation, OASProblemError, @"the operation id %@ is used already", operationId);
            else
              [operationIds setObject:operation forKey:operationId];
          }
        for (NSArray *parameters in @[ [item parameters] ?: @[], [operation parameters] ?: @[] ])
          for (OASParameter *given in parameters)
            {
              OASParameter *parameter = [document resolve:given];

              if ([[parameter location] isEqualToString:@"path"] && [parameter name] != nil)
                [declared addObject:[parameter name]];
            }
        for (NSString *name in OASTemplateNames(path))
          if (![declared containsObject:name])
            OASAdd(problems, operation, OASProblemError, @"%@ %@ does not declare the path parameter %@",
                   [[operation method] uppercaseString], path, name);
        if ([operation responses] == nil && v30)
          OASAdd(problems, operation, OASProblemError, @"%@ %@ needs responses", [[operation method] uppercaseString], path);
        for (NSString *status in [[operation responses] keys])
          if (!OASIsStatusKey(status))
            OASAdd(problems, operation, OASProblemError, @"%@ is not a status code, a range (4XX) or default", status);
        [self checkSecurity:[operation security] of:operation document:document problems:problems];
      }
  }];

  for (OASObject *object in [document allObjects])
    {
      NSString *reference = [[object class] fieldNamed:@"ref"] ? [object valueForKey:@"ref"] : nil;

      if ([object isKindOfClass:[OASParameter class]])
        [self checkParameter:(OASParameter *)object document:document problems:problems];
      if ([object isKindOfClass:[OASSecurityScheme class]] && reference == nil)
        {
          OASSecurityScheme *scheme = (OASSecurityScheme *)object;
          NSString *type = [scheme type];

          if (type == nil)
            OASAdd(problems, scheme, OASProblemError, @"a security scheme needs a type");
          else if ([type isEqualToString:@"apiKey"] && ([scheme name] == nil || [scheme location] == nil))
            OASAdd(problems, scheme, OASProblemError, @"an apiKey security scheme needs a name and 'in'");
          else if ([type isEqualToString:@"http"] && [scheme scheme] == nil)
            OASAdd(problems, scheme, OASProblemError, @"an http security scheme needs a scheme (basic, bearer, ...)");
          else if ([type isEqualToString:@"oauth2"] && [scheme flows] == nil)
            OASAdd(problems, scheme, OASProblemError, @"an oauth2 security scheme needs flows");
          else if ([type isEqualToString:@"openIdConnect"] && [scheme openIdConnectUrl] == nil)
            OASAdd(problems, scheme, OASProblemError, @"an openIdConnect security scheme needs openIdConnectUrl");
          else if (![@[ @"apiKey", @"http", @"mutualTLS", @"oauth2", @"openIdConnect" ] containsObject:type])
            OASAdd(problems, scheme, OASProblemError, @"%@ is not a type of security scheme", type);
        }
      if (reference == nil)
        continue;
      if (![reference hasPrefix:@"#"])
        OASAdd(problems, object, OASProblemWarning, @"%@ is in another document, which is not read", reference);
      else if ([document objectForReference:reference] == nil)
        OASAdd(problems, object, OASProblemError, @"%@ names nothing in the description", reference);
      else if ([document resolve:object] == nil)
        OASAdd(problems, object, OASProblemError, @"%@ is a reference to itself", reference);
    }
  return problems;
}

@end
