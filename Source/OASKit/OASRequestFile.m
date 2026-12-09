#import "OASRequestFile.h"

static NSError *OASRequestFileError(NSString *message)
{
  return [NSError errorWithDomain:OASErrorDomain code:3 userInfo:@{ NSLocalizedDescriptionKey : message }];
}

static NSString *OASRFString(id value)
{
  return [value isKindOfClass:[NSString class]] ? value : nil;
}

/* A value as it is typed: a string as it is, anything else as JSON has it
 * (an array's items separated by commas). */
static NSString *OASRFTyped(id value)
{
  NSData *data;

  if (value == nil || [value isKindOfClass:[NSString class]])
    return value;
  if ([value isKindOfClass:[NSArray class]])
    {
      NSMutableArray *items = [NSMutableArray array];

      for (id item in value)
        [items addObject:OASRFTyped(item) ?: @""];
      return [items componentsJoinedByString:@","];
    }
  data = [NSJSONSerialization dataWithJSONObject:@[ value ] options:0 error:NULL];
  return data ? [[NSString alloc] initWithData:[data subdataWithRange:NSMakeRange(1, [data length] - 2)] encoding:NSUTF8StringEncoding]
              : [value description];
}

/* A string as JSON. */
static NSString *OASRFQuoted(NSString *string)
{
  NSData *data = [NSJSONSerialization dataWithJSONObject:@[ string ] options:0 error:NULL];

  return [[NSString alloc] initWithData:[data subdataWithRange:NSMakeRange(1, [data length] - 2)] encoding:NSUTF8StringEncoding];
}

static NSString *OASRFBareMediaType(NSString *type)
{
  return [[[[type componentsSeparatedByString:@";"] firstObject]
            stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]] lowercaseString];
}

static BOOL OASRFIsJSON(NSString *type)
{
  NSString *bare = OASRFBareMediaType(type);

  return [bare isEqualToString:@"application/json"] || [bare hasSuffix:@"+json"];
}

@implementation OASRequestFile

- (instancetype)init
{
  if ((self = [super init]) != nil)
    {
      _values = @{};
      _bodyText = @"";
    }
  return self;
}

+ (instancetype)fileWithData:(NSData *)data error:(NSError **)error
{
  OASRequestFile *file = [[self alloc] init];
  NSMutableDictionary *values = [NSMutableDictionary dictionary];
  NSString *text = [[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding]
                     stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
  id json;

  if ([text length] == 0)
    return file;
  json = [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];
  if (![json isKindOfClass:[NSDictionary class]])
    {
      if (error != NULL)
        *error = OASRequestFileError(@"A request file is a JSON object.");
      return nil;
    }
  [file setServiceName:OASRFString([json objectForKey:@"service"])];
  [file setOperationId:OASRFString([json objectForKey:@"operation"])];
  [file setMediaType:OASRFString([json objectForKey:@"mediaType"])];
  [file setBodyText:OASRFString([json objectForKey:@"body"]) ?: @""];
  if ([[json objectForKey:@"values"] isKindOfClass:[NSDictionary class]])
    for (NSString *name in [json objectForKey:@"values"])
      {
        NSString *value = OASRFTyped([[json objectForKey:@"values"] objectForKey:name]);

        if (value != nil)
          [values setObject:value forKey:name];
      }
  [file setValues:values];
  return file;
}

+ (instancetype)fileForOperation:(OASOperation *)operation service:(NSString *)service
{
  OASRequestFile *file = [[self alloc] init];
  NSMutableDictionary *values = [NSMutableDictionary dictionary];
  OASDocument *document = [operation document];
  OASRequestBody *body = [operation requestBody] ? [document resolve:[operation requestBody]] : nil;
  NSString *type = [[[body content] keys] firstObject];

  [file setServiceName:service];
  [file setOperationId:[operation operationId]];
  for (OASParameter *parameter in [operation effectiveParameters])
    {
      id sample = [parameter example] ?: [[parameter schema] sampleValue];

      if ([[parameter required] boolValue] || [[parameter location] isEqualToString:@"path"])
        [values setObject:OASRFTyped(sample) ?: @"" forKey:[parameter name]];
    }
  [file setValues:values];
  if (type != nil)
    {
      id sample = [[[[body content] objectForKey:type] schema] sampleValue];
      NSData *data = sample && [NSJSONSerialization isValidJSONObject:sample]
        ? [NSJSONSerialization dataWithJSONObject:sample options:NSJSONWritingPrettyPrinted error:NULL] : nil;

      [file setMediaType:type];
      [file setBodyText:data ? [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] : OASRFTyped(sample) ?: @""];
    }
  return file;
}

- (id)copyWithZone:(NSZone *)zone
{
  OASRequestFile *copy = [[[self class] allocWithZone:zone] init];

  copy->_serviceName = _serviceName;
  copy->_operationId = _operationId;
  copy->_values = _values;
  copy->_mediaType = _mediaType;
  copy->_bodyText = _bodyText;
  return copy;
}

- (BOOL)isEqual:(id)other
{
  return [other isKindOfClass:[OASRequestFile class]] && [[self text] isEqualToString:[other text]];
}

- (NSUInteger)hash
{
  return [[self text] hash];
}

- (NSString *)text
{
  NSMutableDictionary *json = [NSMutableDictionary dictionary];
  NSMutableString *text = [NSMutableString stringWithString:@"{\n"];
  NSArray *keys;
  NSUInteger i;

  if (_serviceName)
    [json setObject:_serviceName forKey:@"service"];
  if (_operationId)
    [json setObject:_operationId forKey:@"operation"];
  if ([_values count] > 0)
    [json setObject:_values forKey:@"values"];
  if (_mediaType)
    [json setObject:_mediaType forKey:@"mediaType"];
  if ([_bodyText length] > 0)
    [json setObject:_bodyText forKey:@"body"];
  keys = [[json allKeys] sortedArrayUsingSelector:@selector(compare:)];
  for (i = 0; i < [keys count]; i++)
    {
      id value = [json objectForKey:keys[i]];
      NSString *encoded;

      if ([value isKindOfClass:[NSDictionary class]])
        {
          NSMutableArray *entries = [NSMutableArray array];

          for (NSString *name in [[value allKeys] sortedArrayUsingSelector:@selector(compare:)])
            [entries addObject:[NSString stringWithFormat:@"    %@ : %@", OASRFQuoted(name), OASRFQuoted([value objectForKey:name])]];
          encoded = [entries count] ? [NSString stringWithFormat:@"{\n%@\n  }", [entries componentsJoinedByString:@",\n"]] : @"{}";
        }
      else
        encoded = OASRFQuoted(value);
      [text appendFormat:@"  %@ : %@%@\n", OASRFQuoted(keys[i]), encoded, i + 1 < [keys count] ? @"," : @""];
    }
  [text appendString:@"}\n"];
  return text;
}

- (OASOperation *)operationIn:(OASDocument *)document
{
  return _operationId ? [document operationWithId:_operationId] : nil;
}

- (OASRequest *)requestIn:(OASDocument *)document error:(NSError **)error
{
  OASOperation *operation = [self operationIn:document];
  NSMutableDictionary *values = [NSMutableDictionary dictionary];
  id body = nil;

  if (operation == nil)
    {
      if (error != NULL)
        *error = OASRequestFileError(_operationId ? [NSString stringWithFormat:@"The description has no operation %@.", _operationId]
                                               : @"No operation is chosen.");
      return nil;
    }
  for (OASParameter *parameter in [operation effectiveParameters])
    {
      NSString *text = [_values objectForKey:[parameter name]];
      OASSchema *schema = [parameter schema] ?: [[[[parameter content] objects] firstObject] schema];
      id value;

      if ([text length] == 0)
        continue;
      value = schema ? [schema valueOfText:text error:error] : text;
      if (value == nil)
        {
          if (error != NULL)
            *error = OASRequestFileError([NSString stringWithFormat:@"%@: %@", [parameter name], [*error localizedDescription]]);
          return nil;
        }
      [values setObject:value forKey:[parameter name]];
    }
  if ([[_bodyText stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] length] > 0)
    {
      NSString *bare = OASRFBareMediaType(_mediaType ?: @"application/json");

      if (OASRFIsJSON(bare) || [bare isEqualToString:@"application/x-www-form-urlencoded"] || [bare isEqualToString:@"multipart/form-data"])
        {
          NSError *reason = nil;

          body = [NSJSONSerialization JSONObjectWithData:[_bodyText dataUsingEncoding:NSUTF8StringEncoding]
                                                 options:NSJSONReadingAllowFragments error:&reason];
          if (body == nil || (!OASRFIsJSON(bare) && ![body isKindOfClass:[NSDictionary class]]))
            {
              if (error != NULL)
                *error = OASRequestFileError(OASRFIsJSON(bare) ? [NSString stringWithFormat:@"The body is not JSON: %@", [reason localizedDescription]]
                                                          : @"A form's body is a JSON object of its fields.");
              return nil;
            }
        }
      else
        body = _bodyText;
    }
  return [operation requestWithValues:values body:body mediaType:_mediaType error:error];
}

@end
