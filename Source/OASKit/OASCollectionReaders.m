#import "OASImportPrivate.h"

#pragma mark Insomnia

/* Insomnia's {{ _.name }}, {{ name }} and {{ _.a.b }} as {{name}}. */
static NSString *OASInsomniaVariables(NSString *text)
{
  static NSRegularExpression *expression;

  if (text == nil)
    return nil;
  if (expression == nil)
    expression = [NSRegularExpression regularExpressionWithPattern:@"\\{\\{\\s*(?:_\\.)?([A-Za-z0-9_\\-.]+)\\s*\\}\\}" options:0 error:NULL];
  return [expression stringByReplacingMatchesInString:text options:0 range:NSMakeRange(0, [text length]) withTemplate:@"{{$1}}"];
}

/* Insomnia's template tags ({% response … %}) have a value only in it. */
static BOOL OASInsomniaHasTag(NSString *text, NSString *where, NSError **error)
{
  NSRange tag = text ? [text rangeOfString:@"{%"] : NSMakeRange(NSNotFound, 0);
  NSRange end;

  if (tag.location == NSNotFound)
    return NO;
  end = [text rangeOfString:@"%}" options:0 range:NSMakeRange(tag.location, [text length] - tag.location)];
  if (error != NULL)
    *error = OASImportError(@"%@ uses Insomnia's template tag %@, which has a value only in Insomnia.", where,
                            end.location == NSNotFound ? [text substringFromIndex:tag.location]
                                                       : [text substringWithRange:NSMakeRange(tag.location, NSMaxRange(end) - tag.location)]);
  return YES;
}

static NSArray *OASInsomniaResources(NSData *data)
{
  id json = [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];
  id resources = [json isKindOfClass:[NSDictionary class]] ? [json objectForKey:@"resources"] : nil;

  return [resources isKindOfClass:[NSArray class]] ? resources : @[];
}

static NSArray *OASInsomniaOfType(NSArray *resources, NSString *type)
{
  NSMutableArray *found = [NSMutableArray array];

  for (NSDictionary *resource in resources)
    if ([resource isKindOfClass:[NSDictionary class]] && [[resource objectForKey:@"_type"] isEqual:type])
      [found addObject:resource];
  return found;
}

/* The base environments: those whose parent is a workspace. */
static NSArray *OASInsomniaBaseEnvironments(NSArray *resources)
{
  NSMutableSet *workspaces = [NSMutableSet set];
  NSMutableArray *bases = [NSMutableArray array];

  for (NSDictionary *workspace in OASInsomniaOfType(resources, @"workspace"))
    if ([workspace objectForKey:@"_id"] != nil)
      [workspaces addObject:[workspace objectForKey:@"_id"]];
  for (NSDictionary *environment in OASInsomniaOfType(resources, @"environment"))
    if ([workspaces containsObject:[environment objectForKey:@"parentId"] ?: @""])
      [bases addObject:environment];
  return bases;
}

NSArray *OASInsomniaEnvironments(NSData *data)
{
  NSArray *resources = OASInsomniaResources(data);
  NSMutableSet *bases = [NSMutableSet set];
  NSMutableArray *names = [NSMutableArray array];

  for (NSDictionary *base in OASInsomniaBaseEnvironments(resources))
    if ([base objectForKey:@"_id"] != nil)
      [bases addObject:[base objectForKey:@"_id"]];
  for (NSDictionary *environment in OASInsomniaOfType(resources, @"environment"))
    if ([bases containsObject:[environment objectForKey:@"parentId"] ?: @""] && OASImportString([environment objectForKey:@"name"]) != nil)
      [names addObject:OASImportString([environment objectForKey:@"name"])];
  return names;
}

/* An environment's data, its nested objects' values named with dots. */
static void OASInsomniaFlatten(id data, NSString *prefix, NSMutableArray *variables)
{
  if (![data isKindOfClass:[NSDictionary class]])
    return;
  for (NSString *key in data)
    {
      id value = [data objectForKey:key];
      NSString *name = prefix ? [NSString stringWithFormat:@"%@.%@", prefix, key] : key;

      if ([value isKindOfClass:[NSDictionary class]])
        OASInsomniaFlatten(value, name, variables);
      else if (OASImportString(value) != nil)
        [variables addObject:[[OASCollectionVariable alloc] initWithName:name value:OASInsomniaVariables(OASImportString(value)) secret:NO]];
    }
}

static NSArray *OASInsomniaPairs(id list, NSString *nameKey)
{
  NSMutableArray *pairs = [NSMutableArray array];

  if (![list isKindOfClass:[NSArray class]])
    return pairs;
  for (NSDictionary *entry in list)
    if ([entry isKindOfClass:[NSDictionary class]] && ![[entry objectForKey:@"disabled"] boolValue]
        && [OASImportString([entry objectForKey:nameKey]) length] > 0)
      [pairs addObject:@[ OASInsomniaVariables(OASImportString([entry objectForKey:nameKey])),
                          OASInsomniaVariables(OASImportString([entry objectForKey:@"value"]) ?: @"") ]];
  return pairs;
}

/* Insomnia's way of signing in, named and set as Postman's are. */
static OASCapturedAuth *OASInsomniaAuth(id authentication)
{
  NSString *type = [authentication isKindOfClass:[NSDictionary class]] ? OASImportString([authentication objectForKey:@"type"]) : nil;
  NSMutableDictionary *settings = [NSMutableDictionary dictionary];
  NSDictionary *names = nil;
  NSString *postman = type;

  if (type == nil || [type isEqualToString:@"none"] || [[authentication objectForKey:@"disabled"] boolValue])
    return type ? [[OASCapturedAuth alloc] initWithType:@"noauth" settings:@{}] : nil;
  if ([type isEqualToString:@"inherit"])
    return nil;
  if ([type isEqualToString:@"basic"] || [type isEqualToString:@"digest"])
    names = @{ @"username" : @"username", @"password" : @"password" };
  else if ([type isEqualToString:@"bearer"])
    {
      NSString *prefix = OASImportString([authentication objectForKey:@"prefix"]);

      if ([prefix length] > 0 && [prefix caseInsensitiveCompare:@"Bearer"] != NSOrderedSame)
        return [[OASCapturedAuth alloc] initWithType:@"apikey" settings:@{
          @"key" : @"Authorization", @"in" : @"header",
          @"value" : [NSString stringWithFormat:@"%@ %@", prefix, OASInsomniaVariables(OASImportString([authentication objectForKey:@"token"]) ?: @"")] }];
      names = @{ @"token" : @"token" };
    }
  else if ([type isEqualToString:@"apikey"])
    {
      NSString *where = OASImportString([authentication objectForKey:@"addTo"]);

      [settings setObject:[where isEqualToString:@"queryParams"] ? @"query" : [where isEqualToString:@"cookie"] ? @"cookie" : @"header" forKey:@"in"];
      names = @{ @"key" : @"key", @"value" : @"value" };
    }
  else if ([type isEqualToString:@"oauth2"])
    {
      NSString *grant = OASImportString([authentication objectForKey:@"grantType"]);

      postman = @"oauth2";
      if ([grant isEqualToString:@"authorization_code"])
        grant = [[authentication objectForKey:@"usePkce"] boolValue] ? @"authorization_code_with_pkce" : @"authorization_code";
      else if ([grant isEqualToString:@"password"])
        grant = @"password_credentials";
      if (grant != nil)
        [settings setObject:grant forKey:@"grant_type"];
      [settings setObject:[[authentication objectForKey:@"credentialsInBody"] boolValue] ? @"body" : @"header" forKey:@"client_authentication"];
      names = @{ @"authorizationUrl" : @"authUrl", @"accessTokenUrl" : @"accessTokenUrl", @"clientId" : @"clientId",
                 @"clientSecret" : @"clientSecret", @"scope" : @"scope", @"username" : @"username", @"password" : @"password",
                 @"audience" : @"audience", @"accessToken" : @"accessToken" };
    }
  else if ([type isEqualToString:@"oauth1"])
    names = @{ @"consumerKey" : @"consumerKey", @"consumerSecret" : @"consumerSecret", @"tokenKey" : @"token",
               @"tokenSecret" : @"tokenSecret", @"signatureMethod" : @"signatureMethod", @"privateKey" : @"privateKey",
               @"realm" : @"realm" };
  else if ([type isEqualToString:@"iam"])
    {
      postman = @"awsv4";
      names = @{ @"accessKeyId" : @"accessKey", @"secretAccessKey" : @"secretKey", @"sessionToken" : @"sessionToken",
                 @"region" : @"region", @"service" : @"service" };
    }
  for (NSString *name in names)
    if (OASImportString([authentication objectForKey:name]) != nil)
      [settings setObject:OASInsomniaVariables(OASImportString([authentication objectForKey:name])) forKey:[names objectForKey:name]];
  return [[OASCapturedAuth alloc] initWithType:postman settings:settings];
}

@implementation OASCollection (OASInsomnia)

+ (instancetype)collectionWithInsomniaData:(NSData *)data environment:(NSString *)environment error:(NSError **)error
{
  NSArray *resources = OASInsomniaResources(data);
  NSMutableDictionary *byId = [NSMutableDictionary dictionary];
  NSMutableArray *requests = [NSMutableArray array], *variables = [NSMutableArray array];
  NSMutableDictionary *folderDescriptions = [NSMutableDictionary dictionary];
  NSDictionary *workspace = [OASInsomniaOfType(resources, @"workspace") firstObject];
  NSArray *bases = OASInsomniaBaseEnvironments(resources);
  NSString *chosen = environment ?: [OASInsomniaEnvironments(data) firstObject];
  OASCollection *collection = [[self alloc] init];

  if ([self formatOfData:data] != OASCollectionFormatInsomnia)
    {
      if (error != NULL)
        *error = OASImportError(@"This is not an Insomnia export.");
      return nil;
    }
  for (NSDictionary *resource in resources)
    if ([resource isKindOfClass:[NSDictionary class]] && [resource objectForKey:@"_id"] != nil)
      [byId setObject:resource forKey:[resource objectForKey:@"_id"]];
  for (NSDictionary *base in bases)
    {
      OASInsomniaFlatten([base objectForKey:@"data"], nil, variables);
      for (NSDictionary *each in OASInsomniaOfType(resources, @"environment"))
        if ([[each objectForKey:@"parentId"] isEqual:[base objectForKey:@"_id"]] && [OASImportString([each objectForKey:@"name"]) isEqualToString:chosen])
          {
            NSMutableArray *over = [NSMutableArray array];

            OASInsomniaFlatten([each objectForKey:@"data"], nil, over);
            [collection setVariables:variables];
            [collection addVariables:over];
            variables = [[collection variables] mutableCopy];
          }
    }
  for (NSDictionary *resource in OASInsomniaOfType(resources, @"request"))
    {
      OASCapturedRequest *request = [[OASCapturedRequest alloc] init];
      NSMutableArray *folders = [NSMutableArray array];
      NSDictionary *body = [resource objectForKey:@"body"];
      NSString *url = OASInsomniaVariables(OASImportString([resource objectForKey:@"url"]) ?: @""), *mediaType;
      NSDictionary *parent = [byId objectForKey:[resource objectForKey:@"parentId"] ?: @""];
      OASCapturedAuth *auth = OASInsomniaAuth([resource objectForKey:@"authentication"]);
      NSRange question;

      [request setName:OASImportString([resource objectForKey:@"name"]) ?: @""];
      while ([[parent objectForKey:@"_type"] isEqual:@"request_group"])
        {
          NSString *name = OASImportString([parent objectForKey:@"name"]) ?: @"";

          [folders insertObject:name atIndex:0];
          if ([OASImportString([parent objectForKey:@"description"]) length] > 0)
            [folderDescriptions setObject:OASImportString([parent objectForKey:@"description"]) forKey:name];
          if (auth == nil && [[resource objectForKey:@"authentication"] isKindOfClass:[NSDictionary class]]
              && [[[resource objectForKey:@"authentication"] objectForKey:@"type"] isEqual:@"inherit"])
            auth = OASInsomniaAuth([parent objectForKey:@"authentication"]);
          parent = [byId objectForKey:[parent objectForKey:@"parentId"] ?: @""];
        }
      [request setFolders:folders];
      [request setMethod:[OASImportString([resource objectForKey:@"method"]) ?: @"GET" uppercaseString]];
      [request setDescriptionText:[OASImportString([resource objectForKey:@"description"]) length] > 0
                                    ? OASImportString([resource objectForKey:@"description"]) : nil];
      question = [url rangeOfString:@"?"];
      if (question.location != NSNotFound)
        {
          [request setQuery:OASImportQueryPairs([url substringFromIndex:NSMaxRange(question)])];
          url = [url substringToIndex:question.location];
        }
      [request setUrl:url];
      [request setQuery:[[request query] arrayByAddingObjectsFromArray:OASInsomniaPairs([resource objectForKey:@"parameters"], @"name")]];
      [request setHeaders:OASInsomniaPairs([resource objectForKey:@"headers"], @"name")];
      [request setAuth:auth];
      mediaType = [body isKindOfClass:[NSDictionary class]] ? OASImportString([body objectForKey:@"mimeType"]) : nil;
      if ([mediaType isEqualToString:@"application/x-www-form-urlencoded"] || [mediaType isEqualToString:@"multipart/form-data"])
        {
          for (NSDictionary *param in [body objectForKey:@"params"])
            if ([param isKindOfClass:[NSDictionary class]] && ![[param objectForKey:@"disabled"] boolValue]
                && [[param objectForKey:@"type"] isEqual:@"file"])
              {
                if (error != NULL)
                  *error = OASImportError(@"%@ sends the file %@ in its field %@: a request file holds no files.", [request name],
                                          OASImportString([param objectForKey:@"fileName"]) ?: @"", OASImportString([param objectForKey:@"name"]) ?: @"");
                return nil;
              }
          [request setFormFields:OASInsomniaPairs([body objectForKey:@"params"], @"name")];
          [request setMediaType:mediaType];
        }
      else if ([mediaType isEqualToString:@"application/graphql"])
        {
          [request setBody:OASInsomniaVariables(OASImportString([body objectForKey:@"text"]))];
          [request setMediaType:@"application/json"];
        }
      else if ([body isKindOfClass:[NSDictionary class]] && [body objectForKey:@"fileName"] != nil)
        {
          if (error != NULL)
            *error = OASImportError(@"%@ sends a file as its body: a request file holds no files.", [request name]);
          return nil;
        }
      else if (OASImportString([body objectForKey:@"text"]) != nil)
        {
          [request setBody:OASInsomniaVariables(OASImportString([body objectForKey:@"text"]))];
          [request setMediaType:mediaType];
        }
      if (OASInsomniaHasTag([request url], [request name], error) || OASInsomniaHasTag([request body], [request name], error))
        return nil;
      for (NSArray *pair in [[request headers] arrayByAddingObjectsFromArray:[request query]])
        if (OASInsomniaHasTag([pair lastObject], [request name], error))
          return nil;
      for (NSString *value in [[[request auth] settings] allValues])
        if (OASInsomniaHasTag(value, [request name], error))
          return nil;
      [requests addObject:request];
    }
  [collection setFormat:OASCollectionFormatInsomnia];
  [collection setName:OASImportString([workspace objectForKey:@"name"]) ?: @"Imported"];
  [collection setDescriptionText:[OASImportString([workspace objectForKey:@"description"]) length] > 0
                                   ? OASImportString([workspace objectForKey:@"description"]) : nil];
  [collection setVariables:variables];
  [collection setFolderDescriptions:folderDescriptions];
  [collection setRequests:requests];
  return collection;
}

@end

#pragma mark HAR

static NSArray *OASHAREntries(NSData *data)
{
  id json = [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];
  id entries = [json isKindOfClass:[NSDictionary class]] ? [[json objectForKey:@"log"] objectForKey:@"entries"] : nil;

  return [entries isKindOfClass:[NSArray class]] ? entries : @[];
}

/* A page's own request (fetch, XHR), not its documents, scripts, styles,
 * images or fonts; a recording that does not say is taken as it is. */
static BOOL OASHARIsCall(NSDictionary *entry)
{
  NSString *kind = OASImportString([entry objectForKey:@"_resourceType"]);

  return kind == nil || [kind isEqualToString:@"xhr"] || [kind isEqualToString:@"fetch"];
}

NSArray *OASHARHosts(NSData *data)
{
  NSCountedSet *hosts = [NSCountedSet set];
  NSMutableArray *ordered = [NSMutableArray array];

  for (NSDictionary *entry in OASHAREntries(data))
    {
      NSString *host;

      if (![entry isKindOfClass:[NSDictionary class]] || !OASHARIsCall(entry))
        continue;
      host = [[NSURL URLWithString:OASImportString([[entry objectForKey:@"request"] objectForKey:@"url"]) ?: @""] host];
      if (host != nil)
        {
          if ([hosts countForObject:host] == 0)
            [ordered addObject:host];
          [hosts addObject:host];
        }
    }
  return [ordered sortedArrayWithOptions:NSSortStable usingComparator:^NSComparisonResult(id a, id b) {
    NSUInteger countA = [hosts countForObject:a], countB = [hosts countForObject:b];

    return countA > countB ? NSOrderedAscending : countA < countB ? NSOrderedDescending : NSOrderedSame;
  }];
}

/* What a browser or an HTTP library sends of itself: not the API's. */
static BOOL OASIsTransportHeader(NSString *name)
{
  NSString *lower = [name lowercaseString];

  return [lower hasPrefix:@":"] || [lower hasPrefix:@"sec-"]
    || [@[ @"host", @"connection", @"content-length", @"accept-encoding", @"user-agent", @"accept-language", @"referer",
           @"origin", @"cache-control", @"pragma", @"dnt", @"upgrade-insecure-requests", @"priority", @"te",
           @"if-none-match", @"if-modified-since", @"keep-alive", @"proxy-connection", @"accept" ] containsObject:lower];
}

static NSArray *OASHARPairs(id list)
{
  NSMutableArray *pairs = [NSMutableArray array];

  if ([list isKindOfClass:[NSArray class]])
    for (NSDictionary *entry in list)
      if ([entry isKindOfClass:[NSDictionary class]] && [OASImportString([entry objectForKey:@"name"]) length] > 0)
        [pairs addObject:@[ OASImportString([entry objectForKey:@"name"]), OASImportString([entry objectForKey:@"value"]) ?: @"" ]];
  return pairs;
}

@implementation OASCollection (OASHAR)

+ (instancetype)collectionWithHARData:(NSData *)data host:(NSString *)host error:(NSError **)error
{
  NSString *chosen = host ?: [OASHARHosts(data) firstObject];
  NSMutableArray *requests = [NSMutableArray array];
  OASCollection *collection = [[self alloc] init];

  if ([self formatOfData:data] != OASCollectionFormatHAR)
    {
      if (error != NULL)
        *error = OASImportError(@"This is not a HAR file.");
      return nil;
    }
  for (NSDictionary *entry in OASHAREntries(data))
    {
      NSDictionary *requestJSON = [entry isKindOfClass:[NSDictionary class]] ? [entry objectForKey:@"request"] : nil;
      NSDictionary *responseJSON = [entry objectForKey:@"response"];
      NSDictionary *post = [requestJSON objectForKey:@"postData"];
      NSURL *url = [NSURL URLWithString:OASImportString([requestJSON objectForKey:@"url"]) ?: @""];
      OASCapturedRequest *request;
      NSMutableArray *headers = [NSMutableArray array];
      NSString *text, *raw;
      NSRange question;

      if (![requestJSON isKindOfClass:[NSDictionary class]] || !OASHARIsCall(entry) || ![[url host] isEqualToString:chosen])
        continue;
      request = [[OASCapturedRequest alloc] init];
      [request setMethod:[OASImportString([requestJSON objectForKey:@"method"]) ?: @"GET" uppercaseString]];
      raw = OASImportString([requestJSON objectForKey:@"url"]);
      raw = [[raw componentsSeparatedByString:@"#"] firstObject];
      question = [raw rangeOfString:@"?"];
      [request setUrl:question.location == NSNotFound ? raw : [raw substringToIndex:question.location]];
      [request setName:[NSString stringWithFormat:@"%@ %@", [request method], [url path] ?: @"/"]];
      [request setQuery:[requestJSON objectForKey:@"queryString"] ? OASHARPairs([requestJSON objectForKey:@"queryString"])
                         : question.location == NSNotFound ? @[] : OASImportQueryPairs([raw substringFromIndex:NSMaxRange(question)])];
      for (NSArray *pair in OASHARPairs([requestJSON objectForKey:@"headers"]))
        if (!OASIsTransportHeader([pair firstObject]))
          [headers addObject:pair];
      [request setHeaders:headers];
      if ([post isKindOfClass:[NSDictionary class]])
        {
          NSString *type = OASImportString([post objectForKey:@"mimeType"]);
          NSArray *params = [post objectForKey:@"params"];

          for (NSDictionary *param in params)
            if ([param isKindOfClass:[NSDictionary class]] && [param objectForKey:@"fileName"] != nil)
              {
                if (error != NULL)
                  *error = OASImportError(@"%@ sends the file %@: a request file holds no files.", [request name],
                                          OASImportString([param objectForKey:@"fileName"]));
                return nil;
              }
          [request setMediaType:[[[type componentsSeparatedByString:@";"] firstObject] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]]];
          if ([params isKindOfClass:[NSArray class]] && [params count] > 0)
            [request setFormFields:OASHARPairs(params)];
          else
            [request setBody:OASImportString([post objectForKey:@"text"])];
        }
      if ([responseJSON isKindOfClass:[NSDictionary class]])
        {
          OASCapturedResponse *answer = [[OASCapturedResponse alloc] init];
          NSDictionary *content = [responseJSON objectForKey:@"content"];

          text = OASImportString([content objectForKey:@"text"]);
          if ([[content objectForKey:@"encoding"] isEqual:@"base64"] && text != nil)
            text = [[NSString alloc] initWithData:[[NSData alloc] initWithBase64EncodedString:text options:NSDataBase64DecodingIgnoreUnknownCharacters]
                                         encoding:NSUTF8StringEncoding];
          [answer setStatus:[[responseJSON objectForKey:@"status"] integerValue]];
          [answer setName:OASImportString([responseJSON objectForKey:@"statusText"])];
          [answer setMediaType:OASImportString([content objectForKey:@"mimeType"])];
          [answer setBody:text];
          if ([answer status] > 0)
            [request setResponses:@[ answer ]];
        }
      [requests addObject:request];
    }
  if ([requests count] == 0)
    {
      if (error != NULL)
        *error = OASImportError(@"The recording has no requests of a page's own to %@.", chosen ?: @"any host");
      return nil;
    }
  [collection setFormat:OASCollectionFormatHAR];
  [collection setName:chosen];
  [collection setRequests:requests];
  return collection;
}

@end

#pragma mark curl

/* A command line's words, as a POSIX shell splits them: quotes, $'…',
 * backslashes, lines continued with a backslash. */
static NSArray *OASShellWords(NSString *line, NSError **error)
{
  NSMutableArray *words = [NSMutableArray array];
  NSMutableString *word = nil;
  NSUInteger i = 0, length = [line length];

  while (i < length)
    {
      unichar c = [line characterAtIndex:i];

      if (c == '\\' && i + 1 < length && ([line characterAtIndex:i + 1] == '\n' || [line characterAtIndex:i + 1] == '\r'))
        {
          i += 2;
          if (i < length && [line characterAtIndex:i - 1] == '\r' && [line characterAtIndex:i] == '\n')
            i++;
          continue;
        }
      if (c == ' ' || c == '\t' || c == '\n' || c == '\r')
        {
          if (word != nil)
            [words addObject:word];
          word = nil;
          i++;
          continue;
        }
      if (word == nil)
        word = [NSMutableString string];
      if (c == '\'')
        {
          NSRange end = [line rangeOfString:@"'" options:0 range:NSMakeRange(i + 1, length - i - 1)];

          if (end.location == NSNotFound)
            break;
          [word appendString:[line substringWithRange:NSMakeRange(i + 1, end.location - i - 1)]];
          i = NSMaxRange(end);
        }
      else if (c == '$' && i + 1 < length && [line characterAtIndex:i + 1] == '\'')
        {
          i += 2;
          while (i < length && [line characterAtIndex:i] != '\'')
            {
              unichar d = [line characterAtIndex:i];

              if (d == '\\' && i + 1 < length)
                {
                  unichar e = [line characterAtIndex:++i];

                  [word appendString:e == 'n' ? @"\n" : e == 't' ? @"\t" : e == 'r' ? @"\r" : [NSString stringWithCharacters:&e length:1]];
                }
              else
                [word appendString:[NSString stringWithCharacters:&d length:1]];
              i++;
            }
          i++;
        }
      else if (c == '"')
        {
          i++;
          while (i < length && [line characterAtIndex:i] != '"')
            {
              unichar d = [line characterAtIndex:i];

              if (d == '\\' && i + 1 < length && [@"\"\\$`\n" rangeOfString:[line substringWithRange:NSMakeRange(i + 1, 1)]].location != NSNotFound)
                {
                  i++;
                  if ([line characterAtIndex:i] != '\n')
                    [word appendString:[line substringWithRange:NSMakeRange(i, 1)]];
                }
              else
                [word appendString:[NSString stringWithCharacters:&d length:1]];
              i++;
            }
          if (i >= length)
            break;
          i++;
        }
      else if (c == '\\' && i + 1 < length)
        {
          [word appendString:[line substringWithRange:NSMakeRange(i + 1, 1)]];
          i += 2;
        }
      else
        {
          [word appendString:[NSString stringWithCharacters:&c length:1]];
          i++;
        }
      continue;
    }
  if (i < length)
    {
      if (error != NULL)
        *error = OASImportError(@"The command has a quote that is not closed.");
      return nil;
    }
  if (word != nil)
    [words addObject:word];
  return words;
}

@implementation OASCollection (OASCurl)

+ (instancetype)collectionWithCurlCommand:(NSString *)command error:(NSError **)error
{
  NSArray *words = OASShellWords([command stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]], error);
  NSDictionary *valued = @{ @"-X" : @"--request", @"-H" : @"--header", @"-d" : @"--data", @"-F" : @"--form", @"-u" : @"--user",
                            @"-b" : @"--cookie", @"-A" : @"--user-agent", @"-e" : @"--referer", @"-o" : @"--output",
                            @"-m" : @"--max-time", @"-w" : @"--write-out", @"-x" : @"--proxy", @"-T" : @"--upload-file",
                            @"-E" : @"--cert", @"-r" : @"--range" };
  NSSet *takesValue = [NSSet setWithArray:@[ @"--request", @"--header", @"--data", @"--data-ascii", @"--data-raw", @"--data-binary",
                                             @"--data-urlencode", @"--json", @"--form", @"--form-string", @"--user", @"--cookie",
                                             @"--user-agent", @"--referer", @"--url", @"--output", @"--max-time", @"--connect-timeout",
                                             @"--retry", @"--write-out", @"--proxy", @"--upload-file", @"--cert", @"--key",
                                             @"--cacert", @"--range", @"--aws-sigv4", @"--oauth2-bearer", @"--resolve",
                                             @"--limit-rate", @"--retry-delay", @"--retry-max-time", @"--max-redirs" ]];
  NSSet *ignored = [NSSet setWithArray:@[ @"--output", @"--max-time", @"--connect-timeout", @"--retry", @"--write-out", @"--proxy",
                                          @"--cacert", @"--resolve", @"--limit-rate", @"--retry-delay", @"--retry-max-time",
                                          @"--max-redirs" ]];
  NSSet *flags = [NSSet setWithArray:@[ @"-s", @"-S", @"-L", @"-k", @"-v", @"-i", @"-f", @"-N", @"-#", @"-g", @"-G", @"-I",
                                        @"--silent", @"--show-error", @"--location", @"--insecure", @"--verbose", @"--include",
                                        @"--fail", @"--compressed", @"--http1.1", @"--http2", @"--no-buffer", @"--progress-bar",
                                        @"--globoff", @"--get", @"--head", @"--digest", @"--basic", @"--location-trusted" ]];
  NSMutableArray *headers = [NSMutableArray array], *data = [NSMutableArray array], *form = [NSMutableArray array];
  NSString *method = nil, *url = nil, *user = nil, *sigv4 = nil, *bearer = nil, *mediaType = nil;
  BOOL get = NO, head = NO, digest = NO, json = NO, urlencoded = YES;
  OASCapturedRequest *request = [[OASCapturedRequest alloc] init];
  OASCollection *collection = [[self alloc] init];
  NSURL *parsed;
  NSRange question;
  NSUInteger i;

  if (words == nil)
    return nil;
  if (![[words firstObject] isEqualToString:@"curl"])
    {
      if (error != NULL)
        *error = OASImportError(@"A curl command begins with curl.");
      return nil;
    }
  for (i = 1; i < [words count]; i++)
    {
      NSString *word = [words objectAtIndex:i], *option = word, *value = nil;
      NSRange equals;

      if (![word hasPrefix:@"-"] || [word isEqualToString:@"-"])
        {
          url = word;
          continue;
        }
      if ([word hasPrefix:@"--"])
        {
          equals = [word rangeOfString:@"="];
          if (equals.location != NSNotFound)
            {
              option = [word substringToIndex:equals.location];
              value = [word substringFromIndex:NSMaxRange(equals)];
            }
        }
      else if ([word length] > 2)
        {
          NSString *first = [word substringToIndex:2];

          if ([valued objectForKey:first] != nil)
            {
              option = first;
              value = [word substringFromIndex:2];
            }
          else
            {
              NSUInteger j;

              for (j = 1; j < [word length]; j++)
                if (![flags containsObject:[@"-" stringByAppendingString:[word substringWithRange:NSMakeRange(j, 1)]]])
                  {
                    if (error != NULL)
                      *error = OASImportError(@"curl's option %@ is not one API Workbench reads.", word);
                    return nil;
                  }
              if ([word rangeOfString:@"G"].location != NSNotFound)
                get = YES;
              if ([word rangeOfString:@"I"].location != NSNotFound)
                head = YES;
              continue;
            }
        }
      option = [valued objectForKey:option] ?: option;
      if ([flags containsObject:option])
        {
          get = get || [option isEqualToString:@"-G"] || [option isEqualToString:@"--get"];
          head = head || [option isEqualToString:@"-I"] || [option isEqualToString:@"--head"];
          digest = digest || [option isEqualToString:@"--digest"];
          continue;
        }
      if (![takesValue containsObject:option])
        {
          if (error != NULL)
            *error = OASImportError(@"curl's option %@ is not one API Workbench reads.", word);
          return nil;
        }
      if (value == nil)
        {
          if (++i >= [words count])
            {
              if (error != NULL)
                *error = OASImportError(@"curl's option %@ has no value.", word);
              return nil;
            }
          value = [words objectAtIndex:i];
        }
      if ([ignored containsObject:option])
        continue;
      if ([option isEqualToString:@"--request"])
        method = [value uppercaseString];
      else if ([option isEqualToString:@"--header"])
        {
          NSRange colon = [value rangeOfString:@":"];

          if (colon.location != NSNotFound)
            [headers addObject:@[ [[value substringToIndex:colon.location] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]],
                                  [[value substringFromIndex:NSMaxRange(colon)] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]] ]];
        }
      else if ([option hasPrefix:@"--data"] || [option isEqualToString:@"--json"])
        {
          if ([value hasPrefix:@"@"] && ![option isEqualToString:@"--data-raw"])
            {
              if (error != NULL)
                *error = OASImportError(@"The command reads its body from the file %@: a request file holds no files.", [value substringFromIndex:1]);
              return nil;
            }
          if ([option isEqualToString:@"--data-urlencode"])
            {
              NSRange equals2 = [value rangeOfString:@"="];

              value = equals2.location == NSNotFound
                ? [value stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLQueryAllowedCharacterSet]]
                : [NSString stringWithFormat:@"%@=%@", [value substringToIndex:equals2.location],
                            [[value substringFromIndex:NSMaxRange(equals2)] stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet alphanumericCharacterSet]]];
            }
          json = json || [option isEqualToString:@"--json"];
          [data addObject:value];
        }
      else if ([option isEqualToString:@"--form"] || [option isEqualToString:@"--form-string"])
        {
          NSRange equals2 = [value rangeOfString:@"="];
          NSString *fieldValue = equals2.location == NSNotFound ? @"" : [value substringFromIndex:NSMaxRange(equals2)];

          if ([option isEqualToString:@"--form"] && ([fieldValue hasPrefix:@"@"] || [fieldValue hasPrefix:@"<"]))
            {
              if (error != NULL)
                *error = OASImportError(@"The command sends the file %@: a request file holds no files.", [fieldValue substringFromIndex:1]);
              return nil;
            }
          urlencoded = NO;
          [form addObject:@[ equals2.location == NSNotFound ? value : [value substringToIndex:equals2.location], fieldValue ]];
        }
      else if ([option isEqualToString:@"--user"])
        user = value;
      else if ([option isEqualToString:@"--cookie"])
        {
          if ([value rangeOfString:@"="].location == NSNotFound)
            {
              if (error != NULL)
                *error = OASImportError(@"The command reads its cookies from the file %@: a request file holds no files.", value);
              return nil;
            }
          [headers addObject:@[ @"Cookie", value ]];
        }
      else if ([option isEqualToString:@"--user-agent"])
        [headers addObject:@[ @"User-Agent", value ]];
      else if ([option isEqualToString:@"--referer"])
        [headers addObject:@[ @"Referer", value ]];
      else if ([option isEqualToString:@"--range"])
        [headers addObject:@[ @"Range", [@"bytes=" stringByAppendingString:value] ]];
      else if ([option isEqualToString:@"--url"])
        url = value;
      else if ([option isEqualToString:@"--aws-sigv4"])
        sigv4 = value;
      else if ([option isEqualToString:@"--oauth2-bearer"])
        bearer = value;
      else
        {
          if (error != NULL)
            *error = OASImportError(@"The command sends a file (%@ %@): a request file holds no files.", word, value);
          return nil;
        }
    }
  if (url == nil)
    {
      if (error != NULL)
        *error = OASImportError(@"The command has no URL.");
      return nil;
    }
  if ([url rangeOfString:@"://"].location == NSNotFound)
    url = [@"http://" stringByAppendingString:url];
  question = [url rangeOfString:@"?"];
  if (question.location != NSNotFound)
    {
      [request setQuery:OASImportQueryPairs([[[url substringFromIndex:NSMaxRange(question)] componentsSeparatedByString:@"#"] firstObject])];
      url = [url substringToIndex:question.location];
    }
  [request setUrl:url];
  mediaType = OASImportHeader(headers, @"Content-Type");
  if (get && [data count] > 0)
    {
      [request setQuery:[[request query] arrayByAddingObjectsFromArray:OASImportQueryPairs([data componentsJoinedByString:@"&"])]];
      [data removeAllObjects];
    }
  [request setMethod:method ?: head ? @"HEAD" : ([data count] > 0 || [form count] > 0) ? @"POST" : @"GET"];
  if ([form count] > 0)
    {
      [request setFormFields:form];
      [request setMediaType:@"multipart/form-data"];
    }
  else if ([data count] > 0)
    {
      NSString *type = [[[mediaType ?: (json ? @"application/json" : @"application/x-www-form-urlencoded") componentsSeparatedByString:@";"] firstObject]
                         stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];

      [request setMediaType:type];
      if ([type isEqualToString:@"application/x-www-form-urlencoded"] && urlencoded)
        [request setFormFields:OASImportQueryPairs([data componentsJoinedByString:@"&"])];
      else
        [request setBody:[data componentsJoinedByString:json ? @"" : @"&"]];
    }
  [request setHeaders:headers];
  parsed = [NSURL URLWithString:url];
  [request setName:[NSString stringWithFormat:@"%@ %@", [request method], [parsed path] ?: @"/"]];
  if (sigv4 != nil)
    {
      NSArray *parts = [sigv4 componentsSeparatedByString:@":"];
      NSRange colon = [user ?: @"" rangeOfString:@":"];

      [request setAuth:[[OASCapturedAuth alloc] initWithType:@"awsv4" settings:@{
        @"accessKey" : colon.location == NSNotFound ? user ?: @"" : [user substringToIndex:colon.location],
        @"secretKey" : colon.location == NSNotFound ? @"" : [user substringFromIndex:NSMaxRange(colon)],
        @"region" : [parts count] > 2 ? [parts objectAtIndex:2] : @"", @"service" : [parts count] > 3 ? [parts objectAtIndex:3] : @"" }]];
    }
  else if (bearer != nil)
    [request setAuth:[[OASCapturedAuth alloc] initWithType:@"bearer" settings:@{ @"token" : bearer }]];
  else if (user != nil)
    {
      NSRange colon = [user rangeOfString:@":"];

      [request setAuth:[[OASCapturedAuth alloc] initWithType:digest ? @"digest" : @"basic" settings:@{
        @"username" : colon.location == NSNotFound ? user : [user substringToIndex:colon.location],
        @"password" : colon.location == NSNotFound ? @"" : [user substringFromIndex:NSMaxRange(colon)] }]];
    }
  [collection setFormat:OASCollectionFormatCurl];
  [collection setName:[parsed host] ?: @"Imported"];
  [collection setRequests:@[ request ]];
  return collection;
}

@end
