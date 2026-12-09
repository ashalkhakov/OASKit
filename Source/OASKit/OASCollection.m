#import "OASImport.h"
#import "OASImportPrivate.h"

NSError *OASImportError(NSString *format, ...)
{
  va_list arguments;
  NSString *message;

  va_start(arguments, format);
  message = [[NSString alloc] initWithFormat:format arguments:arguments];
  va_end(arguments);
  return [NSError errorWithDomain:OASErrorDomain code:4 userInfo:@{ NSLocalizedDescriptionKey : message }];
}

NSString *OASImportString(id value)
{
  if ([value isKindOfClass:[NSString class]])
    return value;
  if ([value isKindOfClass:[NSNumber class]])
    return OASNumberIsBool(value) ? ([value boolValue] ? @"true" : @"false") : [value stringValue];
  return nil;
}

NSString *OASImportHeader(NSArray<NSArray<NSString *> *> *pairs, NSString *name)
{
  for (NSArray *pair in pairs)
    if ([[pair firstObject] caseInsensitiveCompare:name] == NSOrderedSame)
      return [pair lastObject];
  return nil;
}

NSArray<NSArray<NSString *> *> *OASImportQueryPairs(NSString *query)
{
  NSMutableArray *pairs = [NSMutableArray array];

  for (NSString *part in [query componentsSeparatedByString:@"&"])
    {
      NSRange equals = [part rangeOfString:@"="];
      NSString *name = equals.location == NSNotFound ? part : [part substringToIndex:equals.location];
      NSString *value = equals.location == NSNotFound ? @"" : [part substringFromIndex:NSMaxRange(equals)];

      if ([name length] > 0)
        [pairs addObject:@[ [name stringByRemovingPercentEncoding] ?: name, [value stringByRemovingPercentEncoding] ?: value ]];
    }
  return pairs;
}

@implementation OASCollectionVariable

- (instancetype)initWithName:(NSString *)name value:(NSString *)value secret:(BOOL)secret
{
  if ((self = [super init]) != nil)
    {
      _name = [name copy];
      _value = [value copy];
      _secret = secret;
    }
  return self;
}

@end

@implementation OASCapturedAuth

- (instancetype)initWithType:(NSString *)type settings:(NSDictionary *)settings
{
  if ((self = [super init]) != nil)
    {
      _type = [type copy];
      _settings = [settings copy];
    }
  return self;
}

@end

@implementation OASCapturedResponse
@end

@implementation OASCapturedRequest

- (instancetype)init
{
  if ((self = [super init]) != nil)
    {
      _name = @"";
      _folders = @[];
      _method = @"GET";
      _url = @"";
      _query = @[];
      _headers = @[];
      _pathVariables = @{};
      _responses = @[];
    }
  return self;
}

@end

@implementation OASNamedRequest
@end

@implementation OASCollection

- (instancetype)init
{
  if ((self = [super init]) != nil)
    {
      _name = @"";
      _requests = @[];
      _variables = @[];
      _folderDescriptions = @{};
    }
  return self;
}

+ (OASCollectionFormat)formatOfData:(NSData *)data
{
  NSString *text = [[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding]
                     stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
  id json, info;

  if ([text hasPrefix:@"curl "] || [text hasPrefix:@"curl\t"] || [text hasPrefix:@"curl\n"])
    return OASCollectionFormatCurl;
  json = [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];
  if (![json isKindOfClass:[NSDictionary class]])
    return OASCollectionFormatUnknown;
  info = [json objectForKey:@"info"];
  if ([info isKindOfClass:[NSDictionary class]] && [[json objectForKey:@"item"] isKindOfClass:[NSArray class]])
    return OASCollectionFormatPostman;
  if ([[json objectForKey:@"values"] isKindOfClass:[NSArray class]] && [json objectForKey:@"item"] == nil)
    return OASCollectionFormatPostmanEnvironment;
  if ([[json objectForKey:@"_type"] isEqual:@"export"] && [[json objectForKey:@"resources"] isKindOfClass:[NSArray class]])
    return OASCollectionFormatInsomnia;
  if ([[[json objectForKey:@"log"] objectForKey:@"entries"] isKindOfClass:[NSArray class]])
    return OASCollectionFormatHAR;
  return OASCollectionFormatUnknown;
}

+ (NSString *)choiceLabelOfData:(NSData *)data
{
  switch ([self formatOfData:data])
    {
    case OASCollectionFormatHAR:
      return @"Host";
    case OASCollectionFormatInsomnia:
      return [[self choicesInData:data] count] > 0 ? @"Environment" : nil;
    default:
      return nil;
    }
}

+ (NSArray *)choicesInData:(NSData *)data
{
  switch ([self formatOfData:data])
    {
    case OASCollectionFormatHAR:
      return OASHARHosts(data);
    case OASCollectionFormatInsomnia:
      return OASInsomniaEnvironments(data);
    default:
      return @[];
    }
}

+ (instancetype)collectionWithData:(NSData *)data choice:(NSString *)choice error:(NSError **)error
{
  switch ([self formatOfData:data])
    {
    case OASCollectionFormatPostman:
      return [self collectionWithPostmanData:data error:error];
    case OASCollectionFormatInsomnia:
      return [self collectionWithInsomniaData:data environment:choice error:error];
    case OASCollectionFormatHAR:
      return [self collectionWithHARData:data host:choice error:error];
    case OASCollectionFormatCurl:
      return [self collectionWithCurlCommand:[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] error:error];
    case OASCollectionFormatPostmanEnvironment:
      if (error != NULL)
        *error = OASImportError(@"This is a Postman environment: import its collection, with it as the environment.");
      return nil;
    default:
      if (error != NULL)
        *error = OASImportError(@"This is not a Postman collection, an Insomnia export, a HAR file or a curl command.");
      return nil;
    }
}

- (void)addVariables:(NSArray<OASCollectionVariable *> *)variables
{
  NSMutableArray *all = [NSMutableArray array];
  NSMutableSet *names = [NSMutableSet set];

  for (OASCollectionVariable *variable in variables)
    [names addObject:[variable name]];
  for (OASCollectionVariable *variable in _variables)
    if (![names containsObject:[variable name]])
      [all addObject:variable];
  [all addObjectsFromArray:variables];
  _variables = all;
}

#pragma mark Postman

static NSString *OASPostmanDescription(id description)
{
  if ([description isKindOfClass:[NSDictionary class]])
    return OASImportString([description objectForKey:@"content"]);
  return OASImportString(description);
}

/* [{key, value, disabled}] as pairs, those disabled left out (Postman does
 * not send them); a v2.0 header string, a line each. */
static NSArray *OASPostmanPairs(id list)
{
  NSMutableArray *pairs = [NSMutableArray array];

  if ([list isKindOfClass:[NSString class]])
    {
      for (NSString *line in [list componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]])
        {
          NSRange colon = [line rangeOfString:@":"];

          if (colon.location != NSNotFound)
            [pairs addObject:@[ [[line substringToIndex:colon.location] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]],
                                [[line substringFromIndex:NSMaxRange(colon)] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]] ]];
        }
      return pairs;
    }
  if (![list isKindOfClass:[NSArray class]])
    return pairs;
  for (NSDictionary *entry in list)
    {
      NSString *key;

      if (![entry isKindOfClass:[NSDictionary class]] || [[entry objectForKey:@"disabled"] boolValue])
        continue;
      key = OASImportString([entry objectForKey:@"key"]);
      if ([key length] > 0)
        [pairs addObject:@[ key, OASImportString([entry objectForKey:@"value"]) ?: @"" ]];
    }
  return pairs;
}

static OASCapturedAuth *OASPostmanAuth(id auth)
{
  NSString *type = [auth isKindOfClass:[NSDictionary class]] ? OASImportString([auth objectForKey:@"type"]) : nil;
  id parameters = type ? [auth objectForKey:type] : nil;
  NSMutableDictionary *settings = [NSMutableDictionary dictionary];

  if (type == nil || [type isEqualToString:@"inherit"])
    return nil;
  if ([parameters isKindOfClass:[NSArray class]])
    {
      for (NSDictionary *entry in parameters)
        if ([entry isKindOfClass:[NSDictionary class]] && OASImportString([entry objectForKey:@"key"]) != nil)
          {
            id value = [entry objectForKey:@"value"];

            if ([value isKindOfClass:[NSDictionary class]] || [value isKindOfClass:[NSArray class]])
              value = [[NSString alloc] initWithData:[NSJSONSerialization dataWithJSONObject:value options:0 error:NULL]
                                            encoding:NSUTF8StringEncoding];
            [settings setObject:OASImportString(value) ?: @"" forKey:OASImportString([entry objectForKey:@"key"])];
          }
    }
  else if ([parameters isKindOfClass:[NSDictionary class]])
    for (NSString *key in parameters)
      if (OASImportString([parameters objectForKey:key]) != nil)
        [settings setObject:OASImportString([parameters objectForKey:key]) forKey:key];
  return [[OASCapturedAuth alloc] initWithType:type settings:settings];
}

static void OASPostmanURL(id url, OASCapturedRequest *request)
{
  NSString *raw = nil;
  NSRange question;

  if ([url isKindOfClass:[NSDictionary class]])
    {
      NSMutableDictionary *variables = [NSMutableDictionary dictionary];

      raw = OASImportString([url objectForKey:@"raw"]);
      if (raw == nil)
        {
          id host = [url objectForKey:@"host"], path = [url objectForKey:@"path"];
          NSString *protocol = OASImportString([url objectForKey:@"protocol"]);

          raw = [NSString stringWithFormat:@"%@%@%@", protocol ? [protocol stringByAppendingString:@"://"] : @"",
                          [host isKindOfClass:[NSArray class]] ? [host componentsJoinedByString:@"."] : OASImportString(host) ?: @"",
                          [path isKindOfClass:[NSArray class]] ? [@"/" stringByAppendingString:[path componentsJoinedByString:@"/"]]
                                                               : OASImportString(path) ?: @""];
        }
      for (NSDictionary *variable in [url objectForKey:@"variable"])
        if ([variable isKindOfClass:[NSDictionary class]] && OASImportString([variable objectForKey:@"key"]) != nil)
          [variables setObject:OASImportString([variable objectForKey:@"value"]) ?: @"" forKey:OASImportString([variable objectForKey:@"key"])];
      [request setPathVariables:variables];
      if ([url objectForKey:@"query"] != nil)
        [request setQuery:OASPostmanPairs([url objectForKey:@"query"])];
    }
  else
    raw = OASImportString(url) ?: @"";
  raw = [[raw componentsSeparatedByString:@"#"] firstObject];
  question = [raw rangeOfString:@"?"];
  if (question.location != NSNotFound)
    {
      if (![url isKindOfClass:[NSDictionary class]] || [url objectForKey:@"query"] == nil)
        [request setQuery:OASImportQueryPairs([raw substringFromIndex:NSMaxRange(question)])];
      raw = [raw substringToIndex:question.location];
    }
  [request setUrl:raw];
}

static NSString *OASPostmanRawMediaType(NSString *language)
{
  NSDictionary *types = @{ @"json" : @"application/json", @"xml" : @"application/xml", @"html" : @"text/html",
                           @"javascript" : @"application/javascript", @"text" : @"text/plain" };

  return [types objectForKey:[language lowercaseString] ?: @""];
}

static BOOL OASPostmanBody(id body, OASCapturedRequest *request, NSError **error)
{
  NSString *mode = [body isKindOfClass:[NSDictionary class]] ? OASImportString([body objectForKey:@"mode"]) : nil;

  if (mode == nil || [[body objectForKey:@"disabled"] boolValue])
    return YES;
  if ([mode isEqualToString:@"raw"])
    {
      NSString *language = OASImportString([[[body objectForKey:@"options"] objectForKey:@"raw"] objectForKey:@"language"]);

      [request setBody:OASImportString([body objectForKey:@"raw"]) ?: @""];
      [request setMediaType:OASPostmanRawMediaType(language)];
    }
  else if ([mode isEqualToString:@"urlencoded"])
    {
      [request setFormFields:OASPostmanPairs([body objectForKey:@"urlencoded"])];
      [request setMediaType:@"application/x-www-form-urlencoded"];
    }
  else if ([mode isEqualToString:@"formdata"])
    {
      for (NSDictionary *field in [body objectForKey:@"formdata"])
        if ([field isKindOfClass:[NSDictionary class]] && ![[field objectForKey:@"disabled"] boolValue]
            && [[field objectForKey:@"type"] isEqual:@"file"])
          {
            if (error != NULL)
              *error = OASImportError(@"%@ sends the file %@ in its field %@: a request file holds no files.", [request name],
                                      OASImportString([field objectForKey:@"src"]) ?: @"", OASImportString([field objectForKey:@"key"]) ?: @"");
            return NO;
          }
      [request setFormFields:OASPostmanPairs([body objectForKey:@"formdata"])];
      [request setMediaType:@"multipart/form-data"];
    }
  else if ([mode isEqualToString:@"graphql"])
    {
      NSDictionary *graphql = [body objectForKey:@"graphql"];
      id variables = [NSJSONSerialization JSONObjectWithData:[OASImportString([graphql objectForKey:@"variables"]) ?: @"{}"
                                                                dataUsingEncoding:NSUTF8StringEncoding]
                                                     options:0 error:NULL];
      NSDictionary *json = @{ @"query" : OASImportString([graphql objectForKey:@"query"]) ?: @"", @"variables" : variables ?: @{} };

      [request setBody:[[NSString alloc] initWithData:[NSJSONSerialization dataWithJSONObject:json options:NSJSONWritingPrettyPrinted error:NULL]
                                             encoding:NSUTF8StringEncoding]];
      [request setMediaType:@"application/json"];
    }
  else
    {
      if (error != NULL)
        *error = OASImportError(@"%@ sends a file as its body: a request file holds no files.", [request name]);
      return NO;
    }
  return YES;
}

static NSArray *OASPostmanResponses(id responses)
{
  NSMutableArray *answers = [NSMutableArray array];

  if (![responses isKindOfClass:[NSArray class]])
    return answers;
  for (NSDictionary *entry in responses)
    {
      OASCapturedResponse *answer = [[OASCapturedResponse alloc] init];
      NSString *type;

      if (![entry isKindOfClass:[NSDictionary class]])
        continue;
      type = OASImportHeader(OASPostmanPairs([entry objectForKey:@"header"]), @"Content-Type");
      if (type == nil && [[entry objectForKey:@"_postman_previewlanguage"] isEqual:@"json"])
        type = @"application/json";
      [answer setStatus:[[entry objectForKey:@"code"] integerValue]];
      [answer setName:OASImportString([entry objectForKey:@"name"]) ?: OASImportString([entry objectForKey:@"status"])];
      [answer setMediaType:type];
      [answer setBody:OASImportString([entry objectForKey:@"body"])];
      [answers addObject:answer];
    }
  return answers;
}

- (BOOL)readPostmanItems:(NSArray *)items folders:(NSArray *)folders auth:(OASCapturedAuth *)inherited
                requests:(NSMutableArray *)requests error:(NSError **)error
{
  for (NSDictionary *item in items)
    {
      NSString *name;
      id requestJSON;
      OASCapturedRequest *request;

      if (![item isKindOfClass:[NSDictionary class]])
        continue;
      name = OASImportString([item objectForKey:@"name"]) ?: @"";
      if ([[item objectForKey:@"item"] isKindOfClass:[NSArray class]])
        {
          NSString *description = OASPostmanDescription([item objectForKey:@"description"]);

          if (description != nil)
            {
              NSMutableDictionary *descriptions = [_folderDescriptions mutableCopy];

              [descriptions setObject:description forKey:name];
              _folderDescriptions = descriptions;
            }
          if (![self readPostmanItems:[item objectForKey:@"item"] folders:[folders arrayByAddingObject:name]
                                 auth:OASPostmanAuth([item objectForKey:@"auth"]) ?: inherited requests:requests error:error])
            return NO;
          continue;
        }
      requestJSON = [item objectForKey:@"request"];
      request = [[OASCapturedRequest alloc] init];
      [request setName:name];
      [request setFolders:folders];
      if ([requestJSON isKindOfClass:[NSString class]])
        OASPostmanURL(requestJSON, request);
      else if ([requestJSON isKindOfClass:[NSDictionary class]])
        {
          [request setMethod:[OASImportString([requestJSON objectForKey:@"method"]) ?: @"GET" uppercaseString]];
          [request setDescriptionText:OASPostmanDescription([requestJSON objectForKey:@"description"])
                                        ?: OASPostmanDescription([item objectForKey:@"description"])];
          [request setHeaders:OASPostmanPairs([requestJSON objectForKey:@"header"])];
          OASPostmanURL([requestJSON objectForKey:@"url"], request);
          if (!OASPostmanBody([requestJSON objectForKey:@"body"], request, error))
            return NO;
          [request setAuth:OASPostmanAuth([requestJSON objectForKey:@"auth"]) ?: inherited];
        }
      else
        continue;
      if ([request auth] == nil)
        [request setAuth:inherited];
      [request setResponses:OASPostmanResponses([item objectForKey:@"response"])];
      [requests addObject:request];
    }
  return YES;
}

static NSArray *OASPostmanVariables(id list)
{
  NSMutableArray *variables = [NSMutableArray array];

  if (![list isKindOfClass:[NSArray class]])
    return variables;
  for (NSDictionary *entry in list)
    {
      NSString *key;

      if (![entry isKindOfClass:[NSDictionary class]] || [[entry objectForKey:@"disabled"] boolValue]
          || ([entry objectForKey:@"enabled"] != nil && ![[entry objectForKey:@"enabled"] boolValue]))
        continue;
      key = OASImportString([entry objectForKey:@"key"]);
      if ([key length] > 0)
        [variables addObject:[[OASCollectionVariable alloc] initWithName:key value:OASImportString([entry objectForKey:@"value"]) ?: @""
                                                                  secret:[[entry objectForKey:@"type"] isEqual:@"secret"]]];
    }
  return variables;
}

+ (instancetype)collectionWithPostmanData:(NSData *)data error:(NSError **)error
{
  id json = [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];
  OASCollection *collection = [[self alloc] init];
  NSMutableArray *requests = [NSMutableArray array];
  NSDictionary *info;

  if ([self formatOfData:data] != OASCollectionFormatPostman)
    {
      if (error != NULL)
        *error = OASImportError(@"This is not a Postman collection.");
      return nil;
    }
  info = [json objectForKey:@"info"];
  [collection setFormat:OASCollectionFormatPostman];
  [collection setName:OASImportString([info objectForKey:@"name"]) ?: @"Imported"];
  [collection setDescriptionText:OASPostmanDescription([info objectForKey:@"description"])];
  [collection setAuth:OASPostmanAuth([json objectForKey:@"auth"])];
  [collection setVariables:OASPostmanVariables([json objectForKey:@"variable"])];
  if (![collection readPostmanItems:[json objectForKey:@"item"] folders:@[] auth:[collection auth] requests:requests error:error])
    return nil;
  [collection setRequests:requests];
  return collection;
}

+ (NSArray *)variablesInPostmanEnvironment:(NSData *)data error:(NSError **)error
{
  id json = [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];

  if ([self formatOfData:data] != OASCollectionFormatPostmanEnvironment)
    {
      if (error != NULL)
        *error = OASImportError(@"This is not a Postman environment.");
      return nil;
    }
  return OASPostmanVariables([json objectForKey:@"values"]);
}

@end
