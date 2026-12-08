#import "OASRequest.h"
#import "OASRuntimePrivate.h"

@implementation OASBodyPart

+ (instancetype)partNamed:(NSString *)name text:(NSString *)text
{
  return [self partNamed:name data:OASUTF8(text) fileName:nil contentType:nil];
}

+ (instancetype)partNamed:(NSString *)name data:(NSData *)data fileName:(NSString *)fileName contentType:(NSString *)contentType
{
  OASBodyPart *part = [[self alloc] init];

  part->_name = [name copy];
  part->_data = [data copy];
  part->_fileName = [fileName copy];
  part->_contentType = [contentType copy];
  part->_headers = @{};
  return part;
}

+ (NSArray *)partsWithFields:(NSDictionary *)fields error:(NSError **)error
{
  NSMutableArray *parts = [NSMutableArray array];

  for (NSString *name in [[fields allKeys] sortedArrayUsingSelector:@selector(compare:)])
    {
      id value = [fields objectForKey:name];

      if ([value isKindOfClass:[NSData class]])
        [parts addObject:[self partNamed:name data:value fileName:name contentType:@"application/octet-stream"]];
      else if ([value isKindOfClass:[NSString class]] || [value isKindOfClass:[NSNumber class]])
        [parts addObject:[self partNamed:name text:OASParameterScalarText(value)]];
      else if ([NSJSONSerialization isValidJSONObject:value])
        [parts addObject:[self partNamed:name data:[NSJSONSerialization dataWithJSONObject:value options:0 error:NULL]
                                fileName:nil contentType:@"application/json"]];
      else
        {
          if (error != NULL)
            *error = OASRuntimeErrorMake(OASRuntimeErrorBadValue, @"the part %@ cannot carry %@", name, value);
          return nil;
        }
    }
  return parts;
}

@end

@implementation OASRequest
{
  NSMutableDictionary *_pathValues;
  NSMutableArray *_queryPairs;
  NSMutableArray *_headerNames;
  NSMutableDictionary *_headerValues;
  NSMutableArray *_cookies;
}

+ (instancetype)requestWithMethod:(NSString *)method path:(NSString *)path
{
  OASRequest *request = [[self alloc] init];

  request->_method = [[method uppercaseString] copy];
  request->_path = [path copy];
  return request;
}

- (instancetype)init
{
  if ((self = [super init]) != nil)
    {
      _method = @"GET";
      _path = @"/";
      _security = @[];
      _pathValues = [NSMutableDictionary dictionary];
      _queryPairs = [NSMutableArray array];
      _headerNames = [NSMutableArray array];
      _headerValues = [NSMutableDictionary dictionary];
      _cookies = [NSMutableArray array];
    }
  return self;
}

- (id)copyWithZone:(NSZone *)zone
{
  OASRequest *copy = [[[self class] alloc] init];

  copy->_method = _method;
  copy->_path = _path;
  copy->_operationId = _operationId;
  copy->_security = _security;
  copy->_body = _body;
  copy->_contentType = _contentType;
  copy->_timeout = _timeout;
  copy->_pathValues = [_pathValues mutableCopy];
  copy->_queryPairs = [_queryPairs mutableCopy];
  copy->_headerNames = [_headerNames mutableCopy];
  copy->_headerValues = [_headerValues mutableCopy];
  copy->_cookies = [_cookies mutableCopy];
  return copy;
}

static NSError *OASCannotCarry(NSString *name, id value)
{
  return OASRuntimeErrorMake(OASRuntimeErrorBadValue, @"the parameter %@ cannot carry %@ in its style", name, value);
}

- (BOOL)setValue:(id)value forPathParameter:(NSString *)name style:(OASParameterStyle)style explode:(BOOL)explode error:(NSError **)error
{
  NSString *text;

  if (value == nil)
    {
      [_pathValues removeObjectForKey:name];
      return YES;
    }
  text = OASPathParameterText(name, value, style, explode);
  if (text == nil)
    {
      if (error != NULL)
        *error = OASCannotCarry(name, value);
      return NO;
    }
  [_pathValues setObject:text forKey:name];
  return YES;
}

- (BOOL)addValue:(id)value forQueryParameter:(NSString *)name style:(OASParameterStyle)style explode:(BOOL)explode
   allowReserved:(BOOL)allowReserved error:(NSError **)error
{
  NSArray *pairs;

  if (value == nil)
    return YES;
  pairs = OASQueryParameterPairs(name, value, style, explode, allowReserved);
  if (pairs == nil)
    {
      if (error != NULL)
        *error = OASCannotCarry(name, value);
      return NO;
    }
  [_queryPairs addObjectsFromArray:pairs];
  return YES;
}

- (BOOL)setValue:(id)value forHeader:(NSString *)name explode:(BOOL)explode error:(NSError **)error
{
  NSString *text;

  if (value == nil)
    {
      [self setHeaderValue:nil forName:name];
      return YES;
    }
  text = OASHeaderParameterText(value, explode);
  if (text == nil)
    {
      if (error != NULL)
        *error = OASCannotCarry(name, value);
      return NO;
    }
  [self setHeaderValue:text forName:name];
  return YES;
}

- (BOOL)addValue:(id)value forCookie:(NSString *)name explode:(BOOL)explode error:(NSError **)error
{
  NSArray *pairs;

  if (value == nil)
    return YES;
  pairs = OASCookieParameterPairs(name, value, explode);
  if (pairs == nil)
    {
      if (error != NULL)
        *error = OASCannotCarry(name, value);
      return NO;
    }
  [_cookies addObjectsFromArray:pairs];
  return YES;
}

- (void)addQueryName:(NSString *)name value:(NSString *)value
{
  [_queryPairs addObject:[NSString stringWithFormat:@"%@=%@", OASPercentEncode(name, NO), OASPercentEncode(value, NO)]];
}

- (NSString *)headerKeyFor:(NSString *)name
{
  for (NSString *each in _headerNames)
    if ([each caseInsensitiveCompare:name] == NSOrderedSame)
      return each;
  return nil;
}

- (void)setHeaderValue:(NSString *)value forName:(NSString *)name
{
  NSString *key = [self headerKeyFor:name];

  if (key != nil)
    {
      [_headerNames removeObject:key];
      [_headerValues removeObjectForKey:key];
    }
  if (value != nil)
    {
      [_headerNames addObject:name];
      [_headerValues setObject:value forKey:name];
    }
}

- (void)addCookieName:(NSString *)name value:(NSString *)value
{
  [_cookies addObject:[NSString stringWithFormat:@"%@=%@", name, value]];
}

- (NSString *)valueForHeader:(NSString *)name
{
  NSString *key = [self headerKeyFor:name];

  return key ? [_headerValues objectForKey:key] : nil;
}

- (NSArray *)queryPairs
{
  return [_queryPairs copy];
}

- (NSDictionary *)headers
{
  return [_headerValues copy];
}

static NSData *OASJSONData(id value, NSError **error)
{
  NSData *data;

  if ([NSJSONSerialization isValidJSONObject:value])
    return [NSJSONSerialization dataWithJSONObject:value options:0 error:error];
  if (![NSJSONSerialization isValidJSONObject:@[ value ]])
    {
      if (error != NULL)
        *error = OASRuntimeErrorMake(OASRuntimeErrorBadValue, @"%@ is not a JSON value", value);
      return nil;
    }
  data = [NSJSONSerialization dataWithJSONObject:@[ value ] options:0 error:error];
  return data ? [data subdataWithRange:NSMakeRange(1, [data length] - 2)] : nil;
}

- (BOOL)setJSONBody:(id)value error:(NSError **)error
{
  NSData *data = OASJSONData(value, error);

  if (data == nil)
    return NO;
  _body = data;
  _contentType = @"application/json";
  return YES;
}

- (void)setFormBody:(NSDictionary *)fields
{
  NSMutableArray *pairs = [NSMutableArray array];

  for (NSString *name in [[fields allKeys] sortedArrayUsingSelector:@selector(compare:)])
    {
      id value = [fields objectForKey:name];

      for (id item in [value isKindOfClass:[NSArray class]] ? value : @[ value ])
        [pairs addObject:[NSString stringWithFormat:@"%@=%@", OASPercentEncode(name, NO),
                                   OASPercentEncode(OASParameterScalarText(item), NO)]];
    }
  _body = OASUTF8([pairs componentsJoinedByString:@"&"]);
  _contentType = @"application/x-www-form-urlencoded";
}

static NSString *OASQuotedHeaderValue(NSString *text)
{
  text = [text stringByReplacingOccurrencesOfString:@"\\" withString:@"\\\\"];
  return [text stringByReplacingOccurrencesOfString:@"\"" withString:@"\\\""];
}

- (void)setMultipartBody:(NSArray *)parts
{
  NSString *boundary = [@"oaskit-" stringByAppendingString:OASRandomToken(18)];
  NSMutableData *body = [NSMutableData data];

  for (OASBodyPart *part in parts)
    {
      NSMutableString *head = [NSMutableString stringWithFormat:@"--%@\r\nContent-Disposition: form-data; name=\"%@\"",
                                               boundary, OASQuotedHeaderValue([part name])];

      if ([part fileName] != nil)
        [head appendFormat:@"; filename=\"%@\"", OASQuotedHeaderValue([part fileName])];
      [head appendString:@"\r\n"];
      if ([part contentType] != nil)
        [head appendFormat:@"Content-Type: %@\r\n", [part contentType]];
      for (NSString *name in [[[part headers] allKeys] sortedArrayUsingSelector:@selector(compare:)])
        [head appendFormat:@"%@: %@\r\n", name, [[part headers] objectForKey:name]];
      [head appendString:@"\r\n"];
      [body appendData:OASUTF8(head)];
      [body appendData:[part data]];
      [body appendData:OASUTF8(@"\r\n")];
    }
  [body appendData:OASUTF8([NSString stringWithFormat:@"--%@--\r\n", boundary])];
  _body = body;
  _contentType = [NSString stringWithFormat:@"multipart/form-data; boundary=%@", boundary];
}

/* Each {name} of the template, by its range. */
- (void)eachPathName:(void (^)(NSString *name, NSRange range))block
{
  NSUInteger at = 0;

  while (at < [_path length])
    {
      NSRange open = [_path rangeOfString:@"{" options:0 range:NSMakeRange(at, [_path length] - at)];
      NSRange close;

      if (open.location == NSNotFound)
        return;
      close = [_path rangeOfString:@"}" options:0 range:NSMakeRange(NSMaxRange(open), [_path length] - NSMaxRange(open))];
      if (close.location == NSNotFound)
        return;
      block([_path substringWithRange:NSMakeRange(NSMaxRange(open), close.location - NSMaxRange(open))],
            NSMakeRange(open.location, NSMaxRange(close) - open.location));
      at = NSMaxRange(close);
    }
}

- (NSString *)resolvedPath
{
  NSMutableString *resolved = [NSMutableString string];
  __block NSUInteger at = 0;

  [self eachPathName:^(NSString *name, NSRange range) {
    NSString *value = [self->_pathValues objectForKey:name];

    [resolved appendString:[self->_path substringWithRange:NSMakeRange(at, range.location - at)]];
    [resolved appendString:value ?: [self->_path substringWithRange:range]];
    at = NSMaxRange(range);
  }];
  [resolved appendString:[_path substringFromIndex:at]];
  return resolved;
}

- (NSArray *)missingPathParameters
{
  NSMutableArray *missing = [NSMutableArray array];

  [self eachPathName:^(NSString *name, NSRange range) {
    if ([self->_pathValues objectForKey:name] == nil)
      [missing addObject:name];
  }];
  return missing;
}

- (NSURL *)URLWithBaseURL:(NSURL *)baseURL
{
  NSString *base = [baseURL absoluteString];
  NSString *query = [baseURL query];
  NSMutableString *text;

  if (query != nil)
    base = [base substringToIndex:[base length] - [query length] - 1];
  while ([base hasSuffix:@"/"])
    base = [base substringToIndex:[base length] - 1];
  text = [NSMutableString stringWithFormat:@"%@%@", base, [self resolvedPath]];
  if (query != nil || [_queryPairs count] > 0)
    {
      NSMutableArray *pairs = [NSMutableArray array];

      if ([query length] > 0)
        [pairs addObject:query];
      [pairs addObjectsFromArray:_queryPairs];
      [text appendFormat:@"?%@", [pairs componentsJoinedByString:@"&"]];
    }
  return [NSURL URLWithString:text];
}

- (NSMutableURLRequest *)URLRequestWithBaseURL:(NSURL *)baseURL
{
  NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:[self URLWithBaseURL:baseURL]];

  [request setHTTPMethod:_method];
  for (NSString *name in _headerNames)
    [request setValue:[_headerValues objectForKey:name] forHTTPHeaderField:name];
  if ([_cookies count] > 0)
    [request setValue:[_cookies componentsJoinedByString:@"; "] forHTTPHeaderField:@"Cookie"];
  if (_body != nil)
    [request setHTTPBody:_body];
  if (_contentType != nil && [self valueForHeader:@"Content-Type"] == nil)
    [request setValue:_contentType forHTTPHeaderField:@"Content-Type"];
  if (_timeout > 0)
    [request setTimeoutInterval:_timeout];
  return request;
}

@end

@implementation NSURLRequest (OASCurl)

static NSString *OASShellQuoted(NSString *text)
{
  return [NSString stringWithFormat:@"'%@'", [text stringByReplacingOccurrencesOfString:@"'" withString:@"'\\''"]];
}

- (NSString *)oas_curlCommand
{
  NSMutableString *command = [NSMutableString string];
  NSData *body = [self HTTPBody];
  NSString *text = [body length] > 0 ? [[NSString alloc] initWithData:body encoding:NSUTF8StringEncoding] : nil;
  BOOL binary = [body length] > 0 && (text == nil || [text rangeOfString:@"\0"].location != NSNotFound);

  if (binary)
    {
      const unsigned char *bytes = [body bytes];
      NSMutableString *escaped = [NSMutableString string];
      NSUInteger i;

      for (i = 0; i < [body length]; i++)
        [escaped appendFormat:@"\\%03o", bytes[i]];
      [command appendFormat:@"printf '%@' | ", escaped];
    }
  [command appendString:@"curl"];
  if (![[self HTTPMethod] isEqualToString:@"GET"] || [body length] > 0)
    [command appendFormat:@" -X %@", [self HTTPMethod]];
  [command appendFormat:@" %@", OASShellQuoted([[self URL] absoluteString])];
  for (NSString *name in [[[self allHTTPHeaderFields] allKeys] sortedArrayUsingSelector:@selector(caseInsensitiveCompare:)])
    [command appendFormat:@" -H %@", OASShellQuoted([NSString stringWithFormat:@"%@: %@", name, [self valueForHTTPHeaderField:name]])];
  if (binary)
    [command appendString:@" --data-binary @-"];
  else if (text != nil)
    [command appendFormat:@" --data-binary %@", OASShellQuoted(text)];
  return command;
}

@end
