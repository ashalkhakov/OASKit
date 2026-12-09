#import "OASImportPrivate.h"
#import "OASParsers.h"

id OASImportJSONValue(NSString *text)
{
  NSMutableArray *problems = [NSMutableArray array];
  NSUInteger indent = 2;
  OASNode *root;

  if ([[text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] length] == 0)
    return nil;
  root = [OASJSONParser rootOfSource:[[OASSource alloc] initWithText:text] problems:problems indent:&indent];
  return root != nil && [problems count] == 0 ? [root plainValue] : nil;
}

static NSString *OASStatusText(NSInteger status)
{
  NSDictionary *texts = @{ @200 : @"OK", @201 : @"Created", @202 : @"Accepted", @204 : @"No Content", @301 : @"Moved Permanently",
                           @302 : @"Found", @304 : @"Not Modified", @400 : @"Bad Request", @401 : @"Unauthorized",
                           @403 : @"Forbidden", @404 : @"Not Found", @405 : @"Method Not Allowed", @409 : @"Conflict",
                           @415 : @"Unsupported Media Type", @422 : @"Unprocessable Content", @429 : @"Too Many Requests",
                           @500 : @"Internal Server Error", @502 : @"Bad Gateway", @503 : @"Service Unavailable" };

  return [texts objectForKey:@(status)] ?: status > 0 ? [NSString stringWithFormat:@"Status %ld", (long)status] : @"Response";
}

@interface OASImport ()
- (instancetype)initWithDocument:(OASDocument *)document baseURL:(NSURL *)baseURL requests:(NSArray *)requests
                     credentials:(NSDictionary *)credentials;
@end

@implementation OASImport

- (instancetype)initWithDocument:(OASDocument *)document baseURL:(NSURL *)baseURL requests:(NSArray *)requests
                     credentials:(NSDictionary *)credentials
{
  if ((self = [super init]) != nil)
    {
      _document = document;
      _baseURL = [baseURL copy];
      _requests = [requests copy];
      _credentials = [credentials copy];
    }
  return self;
}

@end

#pragma mark Schemas from examples

static NSString *OASJSONType(id value)
{
  if ([value isKindOfClass:[NSString class]])
    return @"string";
  if ([value isKindOfClass:[NSNull class]])
    return @"null";
  if ([value isKindOfClass:[OASMap class]] || [value isKindOfClass:[NSDictionary class]])
    return @"object";
  if ([value isKindOfClass:[NSArray class]])
    return @"array";
  if ([value isKindOfClass:[NSNumber class]])
    {
      const char *type = [value objCType];

      if (OASNumberIsBool(value))
        return @"boolean";
      return (strcmp(type, "d") == 0 || strcmp(type, "f") == 0) ? @"number" : @"integer";
    }
  return @"string";
}

static NSArray *OASKeysOf(id object)
{
  return [object isKindOfClass:[OASMap class]] ? [object keys] : [[object allKeys] sortedArrayUsingSelector:@selector(compare:)];
}

static NSArray *OASTypesOf(OASSchema *schema)
{
  id type = [schema type];

  return [type isKindOfClass:[NSArray class]] ? type : type ? @[ type ] : @[];
}

static void OASSetTypes(OASSchema *schema, NSArray *types)
{
  NSMutableArray *sorted = [NSMutableArray array];

  for (NSString *type in @[ @"object", @"array", @"string", @"number", @"integer", @"boolean", @"null" ])
    if ([types containsObject:type] && !([type isEqualToString:@"integer"] && [types containsObject:@"number"]))
      [sorted addObject:type];
  [schema setValue:[sorted count] == 1 ? [sorted firstObject] : sorted forField:@"type"];
}

static void OASMergeValue(OASSchema *schema, id value);

static OASSchema *OASSchemaOfValue(OASDocument *document, id value)
{
  OASSchema *schema = [OASSchema newInDocument:document];

  OASMergeValue(schema, value);
  return schema;
}

/* The schema made to fit the value too: its type among the schema's, an
 * object's properties added, an array's items fit to each item. */
static void OASMergeValue(OASSchema *schema, id value)
{
  NSString *type = OASJSONType(value);
  NSArray *types = OASTypesOf(schema);
  OASDocument *document = [schema document];

  if (![types containsObject:type])
    OASSetTypes(schema, [types arrayByAddingObject:type]);
  if ([type isEqualToString:@"object"])
    {
      OASMap *properties = [schema properties] ?: [OASMap map];

      for (NSString *key in OASKeysOf(value))
        {
          OASSchema *property = [properties objectForKey:key];

          if (property != nil)
            OASMergeValue(property, [value objectForKey:key]);
          else
            properties = [properties mapBySettingObject:OASSchemaOfValue(document, [value objectForKey:key]) forKey:key];
        }
      if ([schema properties] == nil || [[schema properties] count] != [properties count])
        [schema setValue:properties forField:@"properties"];
    }
  else if ([type isEqualToString:@"array"])
    {
      OASSchema *items = [schema items];

      if (items == nil)
        {
          items = [OASSchema newInDocument:document];
          [schema setValue:items forField:@"items"];
        }
      for (id item in value)
        OASMergeValue(items, item);
    }
}

#pragma mark Names

static NSString *OASOperationIdOf(NSString *name)
{
  NSMutableString *identifier = [NSMutableString string];
  NSString *bare = [[name stringByReplacingOccurrencesOfString:@"'" withString:@""] stringByReplacingOccurrencesOfString:@"\u2019" withString:@""];
  NSArray *words = [bare componentsSeparatedByCharactersInSet:[[NSCharacterSet alphanumericCharacterSet] invertedSet]];

  for (NSString *word in words)
    {
      if ([word length] == 0)
        continue;
      if ([identifier length] == 0)
        [identifier appendString:[word isEqualToString:[word uppercaseString]] ? [word lowercaseString]
                                   : [[[word substringToIndex:1] lowercaseString] stringByAppendingString:[word substringFromIndex:1]]];
      else
        [identifier appendString:[[[word substringToIndex:1] uppercaseString] stringByAppendingString:[word substringFromIndex:1]]];
    }
  if ([identifier length] > 0 && [[NSCharacterSet decimalDigitCharacterSet] characterIsMember:[identifier characterAtIndex:0]])
    [identifier insertString:@"op" atIndex:0];
  return identifier;
}

/* A component's name: letters, digits, '.', '-', '_'. */
static NSString *OASComponentName(NSString *name)
{
  NSCharacterSet *allowed = [NSCharacterSet characterSetWithCharactersInString:
    @"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.-_"];
  NSMutableString *out = [NSMutableString string];
  NSUInteger i;

  for (i = 0; i < [name length]; i++)
    {
      unichar c = [name characterAtIndex:i];

      [out appendString:[allowed characterIsMember:c] ? [NSString stringWithCharacters:&c length:1] : @"_"];
    }
  return [out length] > 0 ? out : @"auth";
}

/* A file's name for a request's: no separators, no leading dot. */
static NSString *OASFileNameOf(NSString *name)
{
  NSMutableString *out = [NSMutableString string];
  NSCharacterSet *bad = [NSCharacterSet characterSetWithCharactersInString:@"/\\:*?\"<>|\n\r\t"];
  NSUInteger i;

  for (i = 0; i < [name length]; i++)
    {
      unichar c = [name characterAtIndex:i];

      [out appendString:[bad characterIsMember:c] ? @" " : [NSString stringWithCharacters:&c length:1]];
    }
  while ([out hasPrefix:@"."] || [out hasPrefix:@" "])
    [out deleteCharactersInRange:NSMakeRange(0, 1)];
  [out setString:[out stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]]];
  return [out length] > 0 ? out : @"Request";
}

static BOOL OASIsIdentifierSegment(NSString *segment)
{
  static NSRegularExpression *uuid;

  if ([segment length] == 0)
    return NO;
  if ([segment rangeOfCharacterFromSet:[[NSCharacterSet decimalDigitCharacterSet] invertedSet]].location == NSNotFound)
    return YES;
  if (uuid == nil)
    uuid = [NSRegularExpression regularExpressionWithPattern:@"^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$"
                                                     options:0 error:NULL];
  return [uuid numberOfMatchesInString:segment options:0 range:NSMakeRange(0, [segment length])] > 0;
}

/* "pets" → "petId", "categories" → "categoryId". */
static NSString *OASIdentifierNameAfter(NSString *segment)
{
  NSString *word = [[OASOperationIdOf(segment ?: @"") componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceCharacterSet]] firstObject];

  if ([word length] == 0)
    return @"id";
  if ([word hasSuffix:@"ies"])
    word = [[word substringToIndex:[word length] - 3] stringByAppendingString:@"y"];
  else if ([word hasSuffix:@"s"] && ![word hasSuffix:@"ss"])
    word = [word substringToIndex:[word length] - 1];
  return [word stringByAppendingString:@"Id"];
}

/* A cookie a browser signs in with, by its name. */
static BOOL OASIsSignInCookie(NSString *name)
{
  NSString *lower = [name lowercaseString];

  for (NSString *part in @[ @"sess", @"sid", @"auth", @"token", @"jwt", @"login", @"remember", @"csrf", @"xsrf" ])
    if ([lower rangeOfString:part].location != NSNotFound)
      return YES;
  return NO;
}

static BOOL OASIsJSONMediaType(NSString *type)
{
  return [type isEqualToString:@"application/json"] || [type hasSuffix:@"+json"];
}

static NSString *OASBareMediaType(NSString *type)
{
  return [[[[type componentsSeparatedByString:@";"] firstObject] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]] lowercaseString];
}

static NSString *OASQuotedJSON(NSString *string)
{
  NSData *data = [NSJSONSerialization dataWithJSONObject:@[ string ] options:0 error:NULL];

  return [[NSString alloc] initWithData:[data subdataWithRange:NSMakeRange(1, [data length] - 2)] encoding:NSUTF8StringEncoding];
}

#pragma mark The describer

/* A path's segment: a literal, or a parameter and its value. */
@interface OASSegment : NSObject
@property (nonatomic, copy) NSString *literal;
@property (nonatomic, copy) NSString *parameter;
@property (nonatomic, copy) NSString *value;
@end

@implementation OASSegment
@end

/* One collection made into a description: what has been made of it so
 * far, and what could not be. */
@interface OASDescriber : NSObject
@end

@implementation OASDescriber
{
  OASCollection *_collection;
  OASDocument *_document;
  NSString *_service;
  NSURL *_baseURL;
  BOOL _adding, _recording;
  NSDictionary<NSString *, OASCollectionVariable *> *_variables;
  NSMutableOrderedSet<NSString *> *_problems;
  NSMutableDictionary<NSString *, OASOperation *> *_operations;
  NSMutableSet<NSString *> *_operationIds, *_paths, *_written;
  NSMutableDictionary<NSString *, NSString *> *_schemes;
  NSMutableDictionary<NSString *, OASCredential *> *_credentials;
  NSMutableArray<OASNamedRequest *> *_requests;
  NSCountedSet<NSString *> *_origins;
  NSMutableArray *_located;
  NSMutableArray<OASOperation *> *_made;
}

- (instancetype)initWithCollection:(OASCollection *)collection document:(OASDocument *)document service:(NSString *)service
                           baseURL:(NSURL *)baseURL adding:(BOOL)adding
{
  NSMutableDictionary *variables = [NSMutableDictionary dictionary];

  if ((self = [super init]) != nil)
    {
      _collection = collection;
      _document = document;
      _service = [service copy];
      _baseURL = baseURL;
      _adding = adding;
      _recording = [collection format] == OASCollectionFormatHAR || [collection format] == OASCollectionFormatCurl;
      for (OASCollectionVariable *variable in [collection variables])
        [variables setObject:variable forKey:[variable name]];
      _variables = variables;
      _problems = [NSMutableOrderedSet orderedSet];
      _operations = [NSMutableDictionary dictionary];
      _operationIds = [NSMutableSet set];
      _paths = [NSMutableSet set];
      _written = [NSMutableSet set];
      _schemes = [NSMutableDictionary dictionary];
      _credentials = [NSMutableDictionary dictionary];
      _requests = [NSMutableArray array];
      _origins = [NSCountedSet set];
      _located = [NSMutableArray array];
      _made = [NSMutableArray array];
      for (OASOperation *operation in [document operations])
        if ([operation operationId] != nil)
          [_operationIds addObject:[operation operationId]];
      for (NSString *name in [[[document components] securitySchemes] keys])
        [_schemes setObject:name forKey:[@"existing " stringByAppendingString:name]];
    }
  return self;
}

#pragma mark Variables

/* Text with its {{variables}} given their values. A secret is given only
 * where it may go (to a credential), and *secret says one was; a variable
 * no one gives is a problem. */
- (NSString *)resolve:(NSString *)text where:(NSString *)where secrets:(BOOL)allowed secret:(BOOL *)secret depth:(NSUInteger)depth
{
  static NSRegularExpression *expression;
  NSMutableString *out = [NSMutableString string];
  __block NSUInteger last = 0;

  if (text == nil)
    return nil;
  if (expression == nil)
    expression = [NSRegularExpression regularExpressionWithPattern:@"\\{\\{([^{}]+)\\}\\}" options:0 error:NULL];
  [expression enumerateMatchesInString:text options:0 range:NSMakeRange(0, [text length])
                            usingBlock:^(NSTextCheckingResult *match, NSMatchingFlags flags, BOOL *stop) {
    NSString *name = [[text substringWithRange:[match rangeAtIndex:1]] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    OASCollectionVariable *variable = [self->_variables objectForKey:name];
    NSString *value = @"";

    [out appendString:[text substringWithRange:NSMakeRange(last, [match range].location - last)]];
    last = NSMaxRange([match range]);
    if ([name hasPrefix:@"$"])
      [self->_problems addObject:[NSString stringWithFormat:@"%@ uses {{%@}}, a value Postman makes as it sends.", where, name]];
    else if (variable == nil)
      [self->_problems addObject:[NSString stringWithFormat:@"%@ uses {{%@}}, which no variable gives: import it with the environment that has it.", where, name]];
    else if ([variable isSecret] && !allowed)
      [self->_problems addObject:[NSString stringWithFormat:@"%@ puts the secret {{%@}} where a request file would keep it.", where, name]];
    else
      {
        if ([variable isSecret] && secret != NULL)
          *secret = YES;
        value = depth < 8 ? [self resolve:[variable value] where:where secrets:allowed secret:secret depth:depth + 1] : [variable value];
      }
    [out appendString:value];
  }];
  [out appendString:[text substringFromIndex:last]];
  return out;
}

- (NSString *)resolve:(NSString *)text where:(NSString *)where
{
  return [self resolve:text where:where secrets:NO secret:NULL depth:0];
}

- (BOOL)usesSecret:(NSString *)text
{
  BOOL secret = NO;

  [self resolve:text where:@"" secrets:YES secret:&secret depth:0];
  return secret;
}

#pragma mark Where a request goes

/* The request's origin (scheme, host, port, and the path its base
 * variable has) and its path's segments. */
- (NSString *)originOf:(OASCapturedRequest *)request segments:(NSMutableArray<OASSegment *> *)segments
{
  NSString *url = [[request url] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
  NSString *originText, *pathText, *origin, *previous = nil;
  NSRange scheme = [url rangeOfString:@"://"], slash;
  NSMutableSet *names = [NSMutableSet set];
  NSUInteger literalsSeen = 0;

  if ([url hasPrefix:@"{{"] && [url rangeOfString:@"}}"].location != NSNotFound)
    {
      NSRange end = [url rangeOfString:@"}}"];

      originText = [url substringToIndex:NSMaxRange(end)];
      pathText = [url substringFromIndex:NSMaxRange(end)];
    }
  else
    {
      NSUInteger from = scheme.location == NSNotFound ? 0 : NSMaxRange(scheme);

      slash = [url rangeOfString:@"/" options:0 range:NSMakeRange(from, [url length] - from)];
      originText = slash.location == NSNotFound ? url : [url substringToIndex:slash.location];
      pathText = slash.location == NSNotFound ? @"" : [url substringFromIndex:slash.location];
    }
  origin = [self resolve:originText where:[request name]];
  if ([origin rangeOfString:@"://"].location == NSNotFound)
    origin = [@"http://" stringByAppendingString:origin];
  while ([origin hasSuffix:@"/"])
    origin = [origin substringToIndex:[origin length] - 1];
  for (NSString *part in [pathText componentsSeparatedByString:@"/"])
    {
      OASSegment *segment = [[OASSegment alloc] init];
      NSString *whole = nil;

      if ([part length] == 0)
        continue;
      if ([part hasPrefix:@":"] && [part length] > 1)
        {
          [segment setParameter:[part substringFromIndex:1]];
          [segment setValue:[self resolve:[[request pathVariables] objectForKey:[segment parameter]] ?: @"" where:[request name]]];
        }
      else if ([part hasPrefix:@"{{"] && [part hasSuffix:@"}}"] && [[part substringFromIndex:2] rangeOfString:@"{{"].location == NSNotFound)
        {
          NSString *value = [self resolve:part where:[request name]];

          whole = [[part substringWithRange:NSMakeRange(2, [part length] - 4)] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
          if (OASIsIdentifierSegment(value) || [[whole lowercaseString] hasSuffix:@"id"])
            {
              [segment setParameter:OASComponentName(whole)];
              [segment setValue:value];
            }
          else if ([segments count] == 0 && literalsSeen == 0)
            {
              origin = [origin stringByAppendingFormat:@"/%@", value];
              continue;
            }
          else
            {
              [segment setLiteral:value];
              previous = value;
            }
        }
      else if ([part hasPrefix:@"{"] && [part hasSuffix:@"}"] && [part length] > 2)
        {
          [segment setParameter:[part substringWithRange:NSMakeRange(1, [part length] - 2)]];
          [segment setValue:@""];
        }
      else
        {
          NSString *literal = [self resolve:part where:[request name]];

          literal = [literal stringByRemovingPercentEncoding] ?: literal;
          if (_recording && OASIsIdentifierSegment(literal))
            {
              [segment setParameter:OASIdentifierNameAfter(previous)];
              [segment setValue:literal];
            }
          else
            {
              [segment setLiteral:literal];
              previous = literal;
            }
          literalsSeen++;
        }
      if ([segment parameter] != nil)
        {
          NSString *name = [segment parameter];
          NSUInteger n = 2;

          while ([names containsObject:name])
            name = [NSString stringWithFormat:@"%@%lu", [segment parameter], (unsigned long)n++];
          [segment setParameter:name];
          [names addObject:name];
        }
      [segments addObject:segment];
    }
  return origin;
}

static NSArray *OASPathPieces(NSString *path)
{
  NSMutableArray *pieces = [NSMutableArray array];

  for (NSString *piece in [path componentsSeparatedByString:@"/"])
    if ([piece length] > 0)
      [pieces addObject:piece];
  return pieces;
}

static NSString *OASTemplateOf(NSArray<OASSegment *> *segments)
{
  NSMutableString *path = [NSMutableString string];

  for (OASSegment *segment in segments)
    [path appendFormat:@"/%@", [segment literal] ?: [NSString stringWithFormat:@"{%@}", [segment parameter]]];
  return [path length] > 0 ? path : @"/";
}

/* The segments after the base URL's path, when the origin is the base
 * URL's; nil when the request goes elsewhere. */
- (NSArray *)segments:(NSArray<OASSegment *> *)segments underBase:(NSURL *)base origin:(NSString *)origin
{
  NSURL *originURL = [NSURL URLWithString:origin];
  NSArray *basePieces = OASPathPieces([base path] ?: @""), *originPieces = OASPathPieces([originURL path] ?: @"");
  NSMutableArray *all = [NSMutableArray array];
  NSUInteger i;

  if (originURL == nil || ![[[originURL scheme] lowercaseString] isEqualToString:[[base scheme] lowercaseString]]
      || ![[[originURL host] lowercaseString] isEqualToString:[[base host] lowercaseString]]
      || !([originURL port] == [base port] || [[originURL port] isEqual:[base port]]))
    return nil;
  for (NSString *piece in originPieces)
    {
      OASSegment *segment = [[OASSegment alloc] init];

      [segment setLiteral:piece];
      [all addObject:segment];
    }
  [all addObjectsFromArray:segments];
  if ([all count] < [basePieces count])
    return nil;
  for (i = 0; i < [basePieces count]; i++)
    if (![[[all objectAtIndex:i] literal] isEqualToString:[basePieces objectAtIndex:i]])
      return nil;
  return [all subarrayWithRange:NSMakeRange([basePieces count], [all count] - [basePieces count])];
}

#pragma mark Operations

/* The description's operation for the method and segments: one whose
 * path matches them ({name} any segment), its parameters' names given to
 * theirs; else one made, at its path. */
- (OASOperation *)operationFor:(OASCapturedRequest *)request segments:(NSArray<OASSegment *> *)segments made:(BOOL *)made
{
  NSString *method = [[request method] lowercaseString];
  NSString *template = OASTemplateOf(segments);
  OASPathItem *item = nil;
  OASOperation *operation;
  NSString *identifier, *base;
  NSUInteger n = 2;

  *made = NO;
  if (![[OASPathItem methods] containsObject:method])
    {
      [_problems addObject:[NSString stringWithFormat:@"%@ is a %@ request: a description has none.", [request name], [request method]]];
      return nil;
    }
  for (NSString *path in [[_document paths] keys])
    {
      NSArray *pieces = OASPathPieces(path);
      BOOL matches = [pieces count] == [segments count];
      NSUInteger i;

      for (i = 0; matches && i < [pieces count]; i++)
        {
          NSString *piece = [pieces objectAtIndex:i];
          OASSegment *segment = [segments objectAtIndex:i];

          if ([piece hasPrefix:@"{"] && [piece hasSuffix:@"}"])
            continue;
          matches = [segment literal] != nil && [[segment literal] isEqualToString:piece];
        }
      if (!matches)
        continue;
      for (i = 0; i < [pieces count]; i++)
        {
          NSString *piece = [pieces objectAtIndex:i];
          OASSegment *segment = [segments objectAtIndex:i];

          if ([piece hasPrefix:@"{"] && [piece hasSuffix:@"}"])
            {
              if ([segment parameter] == nil)
                [segment setValue:[segment literal]];
              [segment setParameter:[piece substringWithRange:NSMakeRange(1, [piece length] - 2)]];
              [segment setLiteral:nil];
            }
        }
      item = [_document pathItemForPath:path];
      break;
    }
  if (item == nil)
    item = [_document addPath:template];
  operation = [item operationForMethod:method];
  if (operation != nil)
    return operation;
  operation = [OASOperation newInDocument:_document];
  base = _recording ? @"" : OASOperationIdOf([request name]);
  if ([base length] == 0)
    base = OASOperationIdOf([NSString stringWithFormat:@"%@ %@", method, template]);
  identifier = base;
  while ([_operationIds containsObject:identifier])
    identifier = [NSString stringWithFormat:@"%@%lu", base, (unsigned long)n++];
  [_operationIds addObject:identifier];
  if ([[request folders] count] > 0)
    [operation setValue:@[ [[request folders] lastObject] ] forField:@"tags"];
  [operation setValue:_recording ? [NSString stringWithFormat:@"%@ %@", [method uppercaseString], template] : [request name]
            forField:@"summary"];
  if ([[request descriptionText] length] > 0)
    [operation setValue:[request descriptionText] forField:@"descriptionText"];
  [operation setValue:identifier forField:@"operationId"];
  [item setOperation:operation forMethod:method];
  *made = YES;
  return operation;
}

static BOOL OASIsInteger(NSString *value)
{
  return [value length] > 0 && [value length] < 19
    && [value rangeOfCharacterFromSet:[[NSCharacterSet decimalDigitCharacterSet] invertedSet]].location == NSNotFound;
}

- (void)addParameter:(NSString *)name in:(NSString *)location value:(NSString *)value to:(OASOperation *)operation
{
  OASParameter *parameter;
  OASSchema *schema;

  for (OASParameter *each in [operation effectiveParameters])
    if ([[each name] isEqualToString:name] && [[each location] isEqualToString:location])
      return;
  parameter = [OASParameter newInDocument:_document];
  schema = [OASSchema newInDocument:_document];
  [schema setValue:OASIsInteger(value) && [location isEqualToString:@"path"] ? @"integer" : @"string" forField:@"type"];
  [parameter setValue:name forField:@"name"];
  [parameter setValue:location forField:@"location"];
  if ([location isEqualToString:@"path"])
    [parameter setValue:@YES forField:@"required"];
  [parameter setValue:schema forField:@"schema"];
  if ([value length] > 0)
    [parameter setValue:[[schema type] isEqual:@"integer"] ? @([value longLongValue]) : value forField:@"example"];
  [operation setValue:[[operation parameters] ?: @[] arrayByAddingObject:parameter] forField:@"parameters"];
}

#pragma mark Signing in

- (OASCredential *)credentialOfClass:(Class)type values:(NSDictionary *)values
{
  OASCredential *credential = [[type alloc] initWithName:@""];

  for (NSString *name in values)
    {
      OASCredentialField *field = [type fieldNamed:name];
      id value = [values objectForKey:name];

      if (field != nil && [value length] > 0)
        [credential setValue:[field kind] == OASCredentialFieldSecretFile ? [value dataUsingEncoding:NSUTF8StringEncoding] : value
                     ofField:field];
    }
  return credential;
}

/* The security scheme for a way of signing in, made the first time, its
 * credential with it; nil and a problem for a way there is none for. */
- (NSString *)schemeNamed:(NSString *)base fields:(NSDictionary *)fields credential:(OASCredential *)credential
{
  NSMutableArray *identity = [NSMutableArray array];
  NSString *name = OASComponentName(base), *key;
  OASSecurityScheme *scheme;
  NSUInteger n = 2;

  for (NSString *field in [[fields allKeys] sortedArrayUsingSelector:@selector(compare:)])
    [identity addObject:[NSString stringWithFormat:@"%@=%@", field, [fields objectForKey:field]]];
  for (OASCredentialField *field in [[credential class] fields])
    [identity addObject:[NSString stringWithFormat:@"%@=%@", [field name], [credential valueOfField:field] ?: @""]];
  key = [identity componentsJoinedByString:@"\n"];
  if ([_schemes objectForKey:key] != nil)
    return [_schemes objectForKey:key];
  if (_adding)
    for (NSString *existing in [[[_document components] securitySchemes] keys])
      {
        OASSecurityScheme *candidate = [[[_document components] securitySchemes] objectForKey:existing];
        BOOL same = YES;

        for (NSString *field in fields)
          {
            id want = [fields objectForKey:field];
            NSString *have = [[candidate valueForField:field] description];

            if ([want isKindOfClass:[NSString class]] && (have == nil || [have caseInsensitiveCompare:want] != NSOrderedSame))
              same = NO;
          }
        if (same && [credential canServeScheme:[candidate authScheme]] && [_credentials objectForKey:existing] == nil)
          {
            [_schemes setObject:existing forKey:key];
            [credential setName:[NSString stringWithFormat:@"%@ %@", _service, existing]];
            [_credentials setObject:credential forKey:existing];
            return existing;
          }
      }
  while ([[[_document components] securitySchemes] objectForKey:name] != nil)
    name = [NSString stringWithFormat:@"%@%lu", OASComponentName(base), (unsigned long)n++];
  scheme = (OASSecurityScheme *)[_document addComponent:name kind:@"securitySchemes"];
  for (NSString *field in @[ @"type", @"name", @"location", @"scheme", @"bearerFormat", @"flows" ])
    if ([fields objectForKey:field] != nil)
      [scheme setValue:[fields objectForKey:field] forField:field];
  [credential setName:[NSString stringWithFormat:@"%@ %@", _service, name]];
  [_credentials setObject:credential forKey:name];
  [_schemes setObject:name forKey:key];
  return name;
}

- (OASOAuthFlows *)flowsNamed:(NSString *)flow authorization:(NSString *)authorization token:(NSString *)token scopes:(NSArray *)scopes
{
  OASOAuthFlows *flows = [OASOAuthFlows newInDocument:_document];
  OASOAuthFlow *one = [OASOAuthFlow newInDocument:_document];
  NSMutableArray *values = [NSMutableArray array];

  for (NSUInteger i = 0; i < [scopes count]; i++)
    [values addObject:@""];
  if (authorization != nil)
    [one setValue:authorization forField:@"authorizationUrl"];
  if (token != nil)
    [one setValue:token forField:@"tokenUrl"];
  [one setValue:[OASMap mapWithObjects:values forKeys:scopes] forField:@"scopes"];
  [flows setValue:one forField:flow];
  return flows;
}

/* The scheme a captured way of signing in is, and the scopes it asks. */
- (NSString *)schemeForAuth:(OASCapturedAuth *)auth request:(OASCapturedRequest *)request scopes:(NSArray **)scopes
{
  NSMutableDictionary *settings = [NSMutableDictionary dictionary];
  NSString *type = [auth type], *where = [NSString stringWithFormat:@"%@'s %@ sign-in", [request name], [auth type]];

  *scopes = @[];
  for (NSString *name in [auth settings])
    [settings setObject:[self resolve:[[auth settings] objectForKey:name] where:where secrets:YES secret:NULL depth:0] ?: @"" forKey:name];
  if ([type isEqualToString:@"noauth"])
    return nil;
  if ([type isEqualToString:@"apikey"])
    {
      NSString *location = [settings objectForKey:@"in"] ?: @"header";
      NSString *keyName = [settings objectForKey:@"key"] ?: @"";

      if ([keyName length] == 0)
        {
          [_problems addObject:[NSString stringWithFormat:@"%@ names no header or parameter for its key.", where]];
          return nil;
        }
      return [self schemeNamed:keyName fields:@{ @"type" : @"apiKey", @"name" : keyName, @"location" : location }
                    credential:[self credentialOfClass:[OASAPIKeyCredential class] values:@{ @"key" : [settings objectForKey:@"value"] ?: @"" }]];
    }
  if ([type isEqualToString:@"bearer"])
    return [self schemeNamed:@"bearerAuth" fields:@{ @"type" : @"http", @"scheme" : @"bearer" }
                  credential:[self credentialOfClass:[OASBearerCredential class] values:@{ @"token" : [settings objectForKey:@"token"] ?: @"" }]];
  if ([type isEqualToString:@"basic"] || [type isEqualToString:@"digest"])
    return [self schemeNamed:[type stringByAppendingString:@"Auth"] fields:@{ @"type" : @"http", @"scheme" : type }
                  credential:[self credentialOfClass:[type isEqualToString:@"basic"] ? [OASBasicCredential class] : [OASDigestCredential class]
                                              values:@{ @"user" : [settings objectForKey:@"username"] ?: @"",
                                                        @"password" : [settings objectForKey:@"password"] ?: @"" }]];
  if ([type isEqualToString:@"jwt"])
    {
      NSString *prefix = [settings objectForKey:@"headerPrefix"];

      if ([[settings objectForKey:@"isSecretBase64Encoded"] isEqualToString:@"true"])
        [_problems addObject:[NSString stringWithFormat:@"%@ has its secret in base64: a JWT credential's secret is its text.", where]];
      else if ([[settings objectForKey:@"addTokenTo"] isEqualToString:@"queryParam"])
        [_problems addObject:[NSString stringWithFormat:@"%@ sends its token in the query: a JWT credential sends it as a bearer token.", where]];
      else if ([prefix length] > 0 && [prefix caseInsensitiveCompare:@"Bearer"] != NSOrderedSame)
        [_problems addObject:[NSString stringWithFormat:@"%@ sends its token after %@: a JWT credential sends it as a bearer token.", where, prefix]];
      else
        return [self schemeNamed:@"jwtAuth" fields:@{ @"type" : @"http", @"scheme" : @"bearer", @"bearerFormat" : @"JWT" }
                      credential:[self credentialOfClass:[OASJWTCredential class] values:@{
                        @"algorithm" : [settings objectForKey:@"algorithm"] ?: @"", @"secret" : [settings objectForKey:@"secret"] ?: @"",
                        @"privateKey" : [settings objectForKey:@"privateKey"] ?: @"", @"claims" : [settings objectForKey:@"payload"] ?: @"" }]];
      return nil;
    }
  if ([type isEqualToString:@"oauth1"])
    return [self schemeNamed:@"oauth1" fields:@{ @"type" : @"http", @"scheme" : @"oauth" }
                  credential:[self credentialOfClass:[OASOAuth1Credential class] values:@{
                    @"consumerKey" : [settings objectForKey:@"consumerKey"] ?: @"", @"consumerSecret" : [settings objectForKey:@"consumerSecret"] ?: @"",
                    @"token" : [settings objectForKey:@"token"] ?: @"", @"tokenSecret" : [settings objectForKey:@"tokenSecret"] ?: @"",
                    @"signatureMethod" : [settings objectForKey:@"signatureMethod"] ?: @"", @"privateKey" : [settings objectForKey:@"privateKey"] ?: @"",
                    @"realm" : [settings objectForKey:@"realm"] ?: @"" }]];
  if ([type isEqualToString:@"awsv4"])
    return [self schemeNamed:@"awsSigV4" fields:@{ @"type" : @"http", @"scheme" : @"aws4-hmac-sha256" }
                  credential:[self credentialOfClass:[OASAWSCredential class] values:@{
                    @"accessKeyId" : [settings objectForKey:@"accessKey"] ?: @"", @"secretAccessKey" : [settings objectForKey:@"secretKey"] ?: @"",
                    @"region" : [settings objectForKey:@"region"] ?: @"", @"service" : [settings objectForKey:@"service"] ?: @"",
                    @"sessionToken" : [settings objectForKey:@"sessionToken"] ?: @"" }]];
  if ([type isEqualToString:@"oauth2"])
    {
      NSString *grant = [settings objectForKey:@"grant_type"] ?: @"authorization_code";
      NSString *authorization = [[settings objectForKey:@"authUrl"] length] ? [settings objectForKey:@"authUrl"] : nil;
      NSString *token = [[settings objectForKey:@"accessTokenUrl"] length] ? [settings objectForKey:@"accessTokenUrl"] : nil;
      NSArray *scopeList = [[[settings objectForKey:@"scope"] ?: @"" componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceCharacterSet]]
                            filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"length > 0"]];
      NSDictionary *flows = @{ @"authorization_code" : @[ @"authorizationCode", OASFlowAuthorizationCode ],
                               @"authorization_code_with_pkce" : @[ @"authorizationCode", OASFlowAuthorizationCode ],
                               @"client_credentials" : @[ @"clientCredentials", OASFlowClientCredentials ],
                               @"password_credentials" : @[ @"password", OASFlowPassword ],
                               @"implicit" : @[ @"implicit", OASFlowImplicit ] };
      NSArray *flow = [flows objectForKey:grant];

      if (authorization == nil && token == nil && [[settings objectForKey:@"accessToken"] length] > 0)
        return [self schemeNamed:@"bearerAuth" fields:@{ @"type" : @"http", @"scheme" : @"bearer" }
                      credential:[self credentialOfClass:[OASBearerCredential class] values:@{ @"token" : [settings objectForKey:@"accessToken"] }]];
      if (flow == nil)
        {
          [_problems addObject:[NSString stringWithFormat:@"%@ gets its token by %@, a grant an OAuth 2 credential has none of.", where, grant]];
          return nil;
        }
      if ((token == nil && ![grant isEqualToString:@"implicit"]) || (authorization == nil && [[flow firstObject] isEqualToString:@"authorizationCode"]))
        {
          [_problems addObject:[NSString stringWithFormat:@"%@ has no %@ URL.", where, token == nil ? @"token" : @"authorization"]];
          return nil;
        }
      *scopes = scopeList;
      return [self schemeNamed:@"oauth2" fields:@{ @"type" : @"oauth2",
                                                    @"flows" : [self flowsNamed:[flow firstObject] authorization:authorization token:token scopes:scopeList] }
                    credential:[self credentialOfClass:[OASOAuth2Credential class] values:@{
                      @"flow" : [flow lastObject], @"clientId" : [settings objectForKey:@"clientId"] ?: @"",
                      @"clientSecret" : [settings objectForKey:@"clientSecret"] ?: @"",
                      @"clientAuthentication" : [[settings objectForKey:@"client_authentication"] isEqualToString:@"body"] ? @"body" : @"basic",
                      @"user" : [settings objectForKey:@"username"] ?: @"", @"password" : [settings objectForKey:@"password"] ?: @"",
                      @"audience" : [settings objectForKey:@"audience"] ?: @"" }]];
    }
  [_problems addObject:[NSString stringWithFormat:@"%@ signs in with %@, which API Workbench has no way to.", [request name], type]];
  return nil;
}

/* A header, query or cookie value that is a secret: an API key scheme of
 * its own. */
- (NSString *)schemeForSecret:(NSString *)name in:(NSString *)location value:(NSString *)value
{
  return [self schemeNamed:name fields:@{ @"type" : @"apiKey", @"name" : name, @"location" : location }
                credential:[self credentialOfClass:[OASAPIKeyCredential class] values:@{ @"key" : value }]];
}

/* A header, query or cookie value the description already has an API key
 * scheme for, when adding to one; nil for any other. */
- (NSString *)existingSchemeForKey:(NSString *)name in:(NSString *)location value:(NSString *)raw where:(NSString *)where
{
  if (!_adding)
    return nil;
  for (NSString *existing in [[[_document components] securitySchemes] keys])
    {
      OASSecurityScheme *scheme = [[[_document components] securitySchemes] objectForKey:existing];

      if ([[scheme valueForField:@"type"] isEqual:@"apiKey"] && [[scheme valueForField:@"location"] isEqual:location]
          && [[scheme valueForField:@"name"] caseInsensitiveCompare:name] == NSOrderedSame)
        return [self schemeForSecret:[scheme valueForField:@"name"] in:location
                               value:[self resolve:raw where:where secrets:YES secret:NULL depth:0]];
    }
  return nil;
}

/* An Authorization header: Bearer, Basic, else an API key in it. */
- (NSString *)schemeForAuthorization:(NSString *)value
{
  NSRange space = [value rangeOfString:@" "];
  NSString *kind = space.location == NSNotFound ? @"" : [[value substringToIndex:space.location] lowercaseString];
  NSString *rest = space.location == NSNotFound ? value : [[value substringFromIndex:NSMaxRange(space)] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];

  if ([kind isEqualToString:@"bearer"])
    return [self schemeNamed:@"bearerAuth" fields:@{ @"type" : @"http", @"scheme" : @"bearer" }
                  credential:[self credentialOfClass:[OASBearerCredential class] values:@{ @"token" : rest }]];
  if ([kind isEqualToString:@"basic"])
    {
      NSString *pair = [[NSString alloc] initWithData:[[NSData alloc] initWithBase64EncodedString:rest options:0] ?: [NSData data]
                                             encoding:NSUTF8StringEncoding];
      NSRange colon = [pair ?: @"" rangeOfString:@":"];

      if (colon.location != NSNotFound)
        return [self schemeNamed:@"basicAuth" fields:@{ @"type" : @"http", @"scheme" : @"basic" }
                      credential:[self credentialOfClass:[OASBasicCredential class] values:@{
                        @"user" : [pair substringToIndex:colon.location], @"password" : [pair substringFromIndex:NSMaxRange(colon)] }]];
    }
  return [self schemeForSecret:@"Authorization" in:@"header" value:value];
}

#pragma mark Bodies and answers

- (void)addBody:(id)value text:(NSString *)text mediaType:(NSString *)type to:(OASOperation *)operation
{
  OASRequestBody *body = [operation requestBody];
  OASMediaType *media;

  if (body == nil)
    {
      body = [OASRequestBody newInDocument:_document];
      [body setValue:[OASMap map] forField:@"content"];
      [operation setValue:body forField:@"requestBody"];
    }
  media = [[body content] objectForKey:type];
  if (media == nil)
    {
      media = [OASMediaType newInDocument:_document];
      [body setValue:[[body content] ?: [OASMap map] mapBySettingObject:media forKey:type] forField:@"content"];
      [media setValue:OASSchemaOfValue(_document, value ?: text) forField:@"schema"];
      if (value != nil)
        [media setValue:value forField:@"example"];
    }
  else if ([media schema] != nil)
    OASMergeValue([media schema], value ?: text);
}

- (void)addResponse:(OASCapturedResponse *)answer to:(OASOperation *)operation
{
  NSString *status = [answer status] > 0 ? [NSString stringWithFormat:@"%ld", (long)[answer status]] : @"default";
  OASResponse *response = [[operation responses] objectForKey:status];
  NSString *type = [answer mediaType] ? OASBareMediaType([answer mediaType]) : nil;
  id value = [answer body] && OASIsJSONMediaType(type ?: @"") ? OASImportJSONValue([answer body]) : nil;
  OASMediaType *media;

  if (response == nil)
    {
      response = [OASResponse newInDocument:_document];
      [response setValue:[[answer name] length] > 0 ? [answer name] : OASStatusText([answer status])
                forField:@"descriptionText"];
      [operation setValue:[[operation responses] ?: [OASMap map] mapBySettingObject:response forKey:status] forField:@"responses"];
    }
  if (type == nil || [[answer body] length] == 0)
    return;
  media = [[response content] objectForKey:type];
  if (media == nil)
    {
      media = [OASMediaType newInDocument:_document];
      [media setValue:OASSchemaOfValue(_document, value ?: @"") forField:@"schema"];
      if (value != nil)
        [media setValue:value forField:@"example"];
      [response setValue:[[response content] ?: [OASMap map] mapBySettingObject:media forKey:type] forField:@"content"];
    }
  else if ([media schema] != nil)
    OASMergeValue([media schema], value ?: @"");
}

#pragma mark The requests

- (void)addSecurity:(OASMap *)requirement to:(OASOperation *)operation
{
  NSArray *security = [operation security] ?: @[];

  for (id each in security)
    if ([each isEqual:requirement])
      return;
  [operation setValue:[security arrayByAddingObject:requirement] forField:@"security"];
}

- (void)describe:(OASCapturedRequest *)request
{
  NSMutableArray<OASSegment *> *segments = [NSMutableArray array];
  NSString *origin = [self originOf:request segments:segments], *where = [request name];
  NSMutableDictionary *values = [NSMutableDictionary dictionary];
  OASMap *requirement = [OASMap map];
  NSArray *relative = _adding ? [self segments:segments underBase:_baseURL origin:origin] : nil;
  OASOperation *operation;
  OASRequestFile *file = [[OASRequestFile alloc] init];
  NSString *mediaType = [request mediaType], *scheme;
  NSArray *scopes = @[];
  BOOL made;

  if (_adding && relative != nil)
    segments = [relative mutableCopy];
  operation = [self operationFor:request segments:segments made:&made];
  if (operation == nil)
    return;
  if (made)
    [_made addObject:operation];
  if (!_adding)
    [_origins addObject:origin];
  if ((_adding && relative == nil) || (!_adding))
    [_located addObject:@[ operation, origin ]];
  for (OASSegment *segment in segments)
    if ([segment parameter] != nil)
      {
        [self addParameter:[segment parameter] in:@"path" value:[segment value] to:operation];
        [values setObject:[segment value] ?: @"" forKey:[segment parameter]];
      }
  for (NSArray *pair in [request query])
    {
      NSString *name = [pair firstObject], *raw = [pair lastObject];

      if ([self usesSecret:raw])
        requirement = [requirement mapBySettingObject:@[] forKey:[self schemeForSecret:name in:@"query"
                                                                                  value:[self resolve:raw where:where secrets:YES secret:NULL depth:0]]];
      else if ((scheme = [self existingSchemeForKey:name in:@"query" value:raw where:where]) != nil)
        requirement = [requirement mapBySettingObject:@[] forKey:scheme];
      else
        {
          NSString *value = [self resolve:raw where:where];

          [self addParameter:name in:@"query" value:value to:operation];
          [values setObject:value forKey:name];
        }
    }
  for (NSArray *pair in [request headers])
    {
      NSString *name = [pair firstObject], *raw = [pair lastObject], *lower = [name lowercaseString];

      if ([lower isEqualToString:@"content-type"])
        mediaType = mediaType ?: OASBareMediaType([self resolve:raw where:where]);
      else if ([lower isEqualToString:@"accept"] || [lower isEqualToString:@"content-length"] || [lower isEqualToString:@"host"])
        continue;
      else if ([lower isEqualToString:@"authorization"])
        requirement = [requirement mapBySettingObject:@[] forKey:[self schemeForAuthorization:
                                                                    [self resolve:raw where:where secrets:YES secret:NULL depth:0]]];
      else if ([lower isEqualToString:@"cookie"])
        for (NSString *cookie in [[self resolve:raw where:where secrets:YES secret:NULL depth:0] componentsSeparatedByString:@";"])
          {
            NSRange equals = [cookie rangeOfString:@"="];
            NSString *cookieName, *cookieValue;

            if (equals.location == NSNotFound)
              continue;
            cookieName = [[cookie substringToIndex:equals.location] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
            cookieValue = [[cookie substringFromIndex:NSMaxRange(equals)] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
            if ([self usesSecret:raw] || (_recording && OASIsSignInCookie(cookieName)))
              requirement = [requirement mapBySettingObject:@[] forKey:[self schemeForSecret:cookieName in:@"cookie" value:cookieValue]];
            else if ((scheme = [self existingSchemeForKey:cookieName in:@"cookie" value:cookieValue where:where]) != nil)
              requirement = [requirement mapBySettingObject:@[] forKey:scheme];
            else
              {
                [self addParameter:cookieName in:@"cookie" value:cookieValue to:operation];
                [values setObject:cookieValue forKey:cookieName];
              }
          }
      else if ([self usesSecret:raw])
        requirement = [requirement mapBySettingObject:@[] forKey:[self schemeForSecret:name in:@"header"
                                                                                  value:[self resolve:raw where:where secrets:YES secret:NULL depth:0]]];
      else if ((scheme = [self existingSchemeForKey:name in:@"header" value:raw where:where]) != nil)
        requirement = [requirement mapBySettingObject:@[] forKey:scheme];
      else
        {
          NSString *value = [self resolve:raw where:where];

          [self addParameter:name in:@"header" value:value to:operation];
          [values setObject:value forKey:name];
        }
    }
  if ([request auth] != nil && (scheme = [self schemeForAuth:[request auth] request:request scopes:&scopes]) != nil)
    requirement = [requirement mapBySettingObject:scopes forKey:scheme];
  if ([requirement count] > 0)
    [self addSecurity:requirement to:operation];
  else if ([[request auth] isKindOfClass:[OASCapturedAuth class]] && [[[request auth] type] isEqualToString:@"noauth"] && made)
    [operation setValue:@[] forField:@"security"];
  if ([request formFields] != nil)
    {
      NSMutableArray *keys = [NSMutableArray array], *fieldValues = [NSMutableArray array];
      NSMutableArray *entries = [NSMutableArray array];

      mediaType = mediaType ?: @"application/x-www-form-urlencoded";
      for (NSArray *pair in [request formFields])
        {
          NSString *value = [self resolve:[pair lastObject] where:where];

          [keys addObject:[pair firstObject]];
          [fieldValues addObject:value];
          [entries addObject:[NSString stringWithFormat:@"  %@ : %@", OASQuotedJSON([pair firstObject]), OASQuotedJSON(value)]];
        }
      [self addBody:[OASMap mapWithObjects:fieldValues forKeys:keys] text:nil mediaType:mediaType to:operation];
      [file setMediaType:mediaType];
      [file setBodyText:[entries count] ? [NSString stringWithFormat:@"{\n%@\n}", [entries componentsJoinedByString:@",\n"]] : @"{}"];
    }
  else if ([[request body] length] > 0)
    {
      NSString *text = [self resolve:[request body] where:where];
      id value = OASImportJSONValue(text);

      mediaType = mediaType ? OASBareMediaType(mediaType) : value != nil ? @"application/json" : @"text/plain";
      [self addBody:OASIsJSONMediaType(mediaType) ? value : nil text:text mediaType:mediaType to:operation];
      [file setMediaType:mediaType];
      [file setBodyText:text];
    }
  for (OASCapturedResponse *answer in [request responses])
    [self addResponse:answer to:operation];
  if (_recording && [_written containsObject:[operation operationId]])
    return;
  [_written addObject:[operation operationId]];
  [file setServiceName:_service];
  [file setOperationId:[operation operationId]];
  [file setValues:values];
  [self addRequestFile:file named:_recording ? [operation summary] : [request name] folders:[request folders]];
}

- (void)addRequestFile:(OASRequestFile *)file named:(NSString *)name folders:(NSArray *)folders
{
  NSMutableArray *parts = [NSMutableArray array];
  OASNamedRequest *named = [[OASNamedRequest alloc] init];
  NSString *base, *path;
  NSUInteger n = 2;

  for (NSString *folder in folders)
    [parts addObject:OASFileNameOf(folder)];
  base = [[parts arrayByAddingObject:OASFileNameOf(name)] componentsJoinedByString:@"/"];
  path = [base stringByAppendingString:@".oasreq"];
  while ([_paths containsObject:[path lowercaseString]])
    path = [NSString stringWithFormat:@"%@ %lu.oasreq", base, (unsigned long)n++];
  [_paths addObject:[path lowercaseString]];
  [named setPath:path];
  [named setFile:file];
  [_requests addObject:named];
}

/* The servers: the description's the origin most requests go to; an
 * operation's, its own when it goes elsewhere. */
- (NSURL *)placeServers
{
  NSString *main = nil;
  NSUInteger most = 0;
  OASServer *server;

  if (_adding)
    {
      for (NSArray *pair in _located)
        {
          OASServer *own = [OASServer newInDocument:_document];
          OASOperation *operation = [pair firstObject];

          [own setValue:[pair lastObject] forField:@"url"];
          if ([[operation servers] count] == 0)
            [operation setValue:@[ own ] forField:@"servers"];
        }
      return _baseURL;
    }
  for (NSString *origin in _origins)
    if ([_origins countForObject:origin] > most || ([_origins countForObject:origin] == most && [origin compare:main] == NSOrderedAscending))
      {
        main = origin;
        most = [_origins countForObject:origin];
      }
  if (main == nil)
    return nil;
  server = [OASServer newInDocument:_document];
  [server setValue:main forField:@"url"];
  [_document setValue:@[ server ] forField:@"servers"];
  for (NSArray *pair in _located)
    if (![[pair lastObject] isEqualToString:main])
      {
        OASServer *own = [OASServer newInDocument:_document];
        OASOperation *operation = [pair firstObject];

        [own setValue:[pair lastObject] forField:@"url"];
        if ([[operation servers] count] == 0)
          [operation setValue:@[ own ] forField:@"servers"];
      }
  return [NSURL URLWithString:main];
}

/* The security most of the operations made have, the description's;
 * theirs left out where it is the same, and none said where they have
 * none. */
- (void)placeSecurity
{
  NSArray *most = nil;
  NSUInteger best = 0;

  if (_adding || [[_document security] count] > 0)
    return;
  for (OASOperation *operation in _made)
    {
      NSUInteger count = 0;

      if ([[operation security] count] == 0)
        continue;
      for (OASOperation *other in _made)
        if ([[other security] isEqual:[operation security]])
          count++;
      if (count > best)
        {
          most = [operation security];
          best = count;
        }
    }
  if (most == nil || best * 2 <= [_made count])
    return;
  [_document setValue:most forField:@"security"];
  for (OASOperation *operation in _made)
    if ([[operation security] isEqual:most])
      [operation setValue:nil forField:@"security"];
    else if ([operation security] == nil)
      [operation setValue:@[] forField:@"security"];
}

- (void)addTags
{
  NSMutableArray *names = [NSMutableArray array];
  NSMutableArray *tags = [[_document tags] mutableCopy] ?: [NSMutableArray array];

  for (OASTag *tag in tags)
    if ([tag name] != nil)
      [names addObject:[tag name]];
  for (OASCapturedRequest *request in [_collection requests])
    {
      NSString *name = [[request folders] lastObject];
      OASTag *tag;

      if (name == nil || [names containsObject:name])
        continue;
      [names addObject:name];
      tag = [OASTag newInDocument:_document];
      [tag setValue:name forField:@"name"];
      if ([[_collection folderDescriptions] objectForKey:name] != nil)
        [tag setValue:[[_collection folderDescriptions] objectForKey:name] forField:@"descriptionText"];
      [tags addObject:tag];
    }
  if ([tags count] > [[_document tags] count])
    [_document setValue:tags forField:@"tags"];
}

- (OASImport *)import:(NSError **)error
{
  NSURL *baseURL;
  NSArray *problems;

  if ([[_collection requests] count] == 0)
    {
      if (error != NULL)
        *error = OASImportError(@"%@ has no requests.", [_collection name]);
      return nil;
    }
  if (!_adding && [[_collection descriptionText] length] > 0)
    [[_document info] setValue:[_collection descriptionText] forField:@"descriptionText"];
  for (OASCapturedRequest *request in [_collection requests])
    [self describe:request];
  [self addTags];
  [self placeSecurity];
  baseURL = [self placeServers];
  problems = [_problems array];
  if ([problems count] > 0)
    {
      if (error != NULL)
        *error = OASImportError(@"%@", [problems componentsJoinedByString:@"\n"]);
      return nil;
    }
  return [[OASImport alloc] initWithDocument:_document baseURL:baseURL requests:_requests credentials:_credentials];
}

@end

@implementation OASCollection (OASDescribing)

- (OASImport *)importAsService:(NSString *)service format:(OASFormat)format error:(NSError **)error
{
  OASDocument *document = [OASDocument documentWithTitle:[[self name] length] > 0 ? [self name] : service version:@"1.0.0" format:format];

  return [[[OASDescriber alloc] initWithCollection:self document:document service:service baseURL:nil adding:NO] import:error];
}

- (OASImport *)importIntoDocument:(OASDocument *)document baseURL:(NSURL *)baseURL service:(NSString *)service error:(NSError **)error
{
  return [[[OASDescriber alloc] initWithCollection:self document:document service:service baseURL:baseURL adding:YES] import:error];
}

@end
