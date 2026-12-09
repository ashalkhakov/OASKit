#import "OASParameterStyle.h"
#import "OASRuntimePrivate.h"

NSString *const OASRuntimeErrorDomain = @"OASRuntimeErrorDomain";

BOOL OASParameterLocationNamed(NSString *name, OASParameterLocation *location)
{
  NSArray *names = @[ @"path", @"query", @"header", @"cookie" ];
  NSUInteger index = name ? [names indexOfObject:name] : NSNotFound;

  if (index == NSNotFound)
    return NO;
  *location = (OASParameterLocation)index;
  return YES;
}

BOOL OASParameterStyleNamed(NSString *name, OASParameterStyle *style)
{
  NSArray *names = @[ @"matrix", @"label", @"form", @"simple", @"spaceDelimited", @"pipeDelimited", @"deepObject" ];
  NSUInteger index;

  if (name == nil)
    {
      *style = OASParameterStyleDefault;
      return YES;
    }
  index = [names indexOfObject:name];
  if (index == NSNotFound)
    return NO;
  *style = (OASParameterStyle)(index + 1);
  return YES;
}

BOOL OASParameterStyleFits(OASParameterStyle style, OASParameterLocation location)
{
  switch (location)
    {
    case OASParameterInPath:
      return style == OASParameterStyleDefault || style == OASParameterStyleMatrix
        || style == OASParameterStyleLabel || style == OASParameterStyleSimple;
    case OASParameterInQuery:
      return style == OASParameterStyleDefault || style == OASParameterStyleForm
        || style == OASParameterStyleSpaceDelimited || style == OASParameterStylePipeDelimited
        || style == OASParameterStyleDeepObject;
    case OASParameterInHeader:
      return style == OASParameterStyleDefault || style == OASParameterStyleSimple;
    case OASParameterInCookie:
      return style == OASParameterStyleDefault || style == OASParameterStyleForm;
    }
  return NO;
}

BOOL OASIsBoolNumber(id value)
{
  if (![value isKindOfClass:[NSNumber class]])
    return NO;
  return value == [NSNumber numberWithBool:YES] || value == [NSNumber numberWithBool:NO]
    || strcmp([value objCType], "B") == 0;
}

static BOOL OASIsScalar(id value)
{
  return [value isKindOfClass:[NSString class]] || [value isKindOfClass:[NSNumber class]]
    || [value isKindOfClass:[NSNull class]];
}

NSString *OASParameterScalarText(id value)
{
  if ([value isKindOfClass:[NSString class]])
    return value;
  if (OASIsBoolNumber(value))
    return [value boolValue] ? @"true" : @"false";
  if ([value isKindOfClass:[NSNumber class]])
    return [value stringValue];
  if (value == nil || [value isKindOfClass:[NSNull class]])
    return @"";
  return [value description];
}

NSString *OASPercentEncode(NSString *text, BOOL allowReserved)
{
  static const char *reserved = ":/?#[]@!$&'()*+,;=";
  NSData *utf8 = [text dataUsingEncoding:NSUTF8StringEncoding];
  const unsigned char *bytes = [utf8 bytes];
  NSMutableString *encoded = [NSMutableString stringWithCapacity:[utf8 length]];
  NSUInteger i;

  for (i = 0; i < [utf8 length]; i++)
    {
      unsigned char c = bytes[i];

      if ((c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9')
          || c == '-' || c == '.' || c == '_' || c == '~' || (allowReserved && c != 0 && strchr(reserved, c) != NULL))
        [encoded appendFormat:@"%c", c];
      else
        [encoded appendFormat:@"%%%02X", c];
    }
  return encoded;
}

/* The value's parts, each encoded: a scalar's one, an array's items, an
 * object's keys and values in turn. Nil for what nests. */
static NSArray *OASParts(id value, BOOL allowReserved, BOOL *isObject)
{
  NSMutableArray *parts = [NSMutableArray array];

  *isObject = NO;
  if (OASIsScalar(value))
    return @[ OASPercentEncode(OASParameterScalarText(value), allowReserved) ];
  if ([value isKindOfClass:[NSArray class]])
    {
      for (id item in value)
        {
          if (!OASIsScalar(item))
            return nil;
          [parts addObject:OASPercentEncode(OASParameterScalarText(item), allowReserved)];
        }
      return parts;
    }
  if ([value isKindOfClass:[NSDictionary class]])
    {
      *isObject = YES;
      for (NSString *key in [[value allKeys] sortedArrayUsingSelector:@selector(compare:)])
        {
          id item = [value objectForKey:key];

          if (!OASIsScalar(item))
            return nil;
          [parts addObject:OASPercentEncode(OASParameterScalarText(key), allowReserved)];
          [parts addObject:OASPercentEncode(OASParameterScalarText(item), allowReserved)];
        }
      return parts;
    }
  return nil;
}

static NSArray *OASPairsJoined(NSArray *parts, NSString *between)
{
  NSMutableArray *pairs = [NSMutableArray array];
  NSUInteger i;

  for (i = 0; i + 1 < [parts count]; i += 2)
    [pairs addObject:[NSString stringWithFormat:@"%@%@%@", parts[i], between, parts[i + 1]]];
  return pairs;
}

NSString *OASPathParameterText(NSString *name, id value, OASParameterStyle style, BOOL explode)
{
  BOOL isObject;
  NSArray *parts = OASParts(value, NO, &isObject);
  NSString *n = OASPercentEncode(name, NO);
  BOOL scalar = OASIsScalar(value);
  BOOL empty = [parts count] == 0 || (scalar && [[parts firstObject] length] == 0);

  if (parts == nil)
    return nil;
  switch (style)
    {
    case OASParameterStyleDefault:
    case OASParameterStyleSimple:
      if (isObject)
        return [(explode ? OASPairsJoined(parts, @"=") : parts) componentsJoinedByString:@","];
      return [parts componentsJoinedByString:@","];
    case OASParameterStyleLabel:
      if (empty)
        return @".";
      if (isObject)
        return [@"." stringByAppendingString:explode ? [OASPairsJoined(parts, @"=") componentsJoinedByString:@"."]
                                                     : [parts componentsJoinedByString:@","]];
      return [@"." stringByAppendingString:[parts componentsJoinedByString:explode ? @"." : @","]];
    case OASParameterStyleMatrix:
      if (empty)
        return [@";" stringByAppendingString:n];
      if (isObject)
        return explode ? [@";" stringByAppendingString:[OASPairsJoined(parts, @"=") componentsJoinedByString:@";"]]
                       : [NSString stringWithFormat:@";%@=%@", n, [parts componentsJoinedByString:@","]];
      if (explode && !scalar)
        {
          NSMutableString *text = [NSMutableString string];

          for (NSString *part in parts)
            [text appendFormat:@";%@=%@", n, part];
          return text;
        }
      return [NSString stringWithFormat:@";%@=%@", n, [parts componentsJoinedByString:@","]];
    default:
      return nil;
    }
}

NSArray *OASQueryParameterPairs(NSString *name, id value, OASParameterStyle style, BOOL explode, BOOL allowReserved)
{
  BOOL isObject;
  NSArray *parts = OASParts(value, allowReserved, &isObject);
  NSString *n = OASPercentEncode(name, NO);
  NSMutableArray *pairs = [NSMutableArray array];
  NSString *delimiter;

  if (parts == nil)
    return nil;
  switch (style)
    {
    case OASParameterStyleDefault:
    case OASParameterStyleForm:
      if (OASIsScalar(value))
        return @[ [NSString stringWithFormat:@"%@=%@", n, parts[0]] ];
      if (!explode)
        return @[ [NSString stringWithFormat:@"%@=%@", n, [parts componentsJoinedByString:@","]] ];
      if (isObject)
        return OASPairsJoined(parts, @"=");
      for (NSString *part in parts)
        [pairs addObject:[NSString stringWithFormat:@"%@=%@", n, part]];
      return pairs;
    case OASParameterStyleSpaceDelimited:
    case OASParameterStylePipeDelimited:
      if (OASIsScalar(value))
        return nil;
      delimiter = style == OASParameterStyleSpaceDelimited ? @"%20" : @"%7C";
      if (explode && !isObject)
        {
          for (NSString *part in parts)
            [pairs addObject:[NSString stringWithFormat:@"%@=%@", n, part]];
          return pairs;
        }
      if (explode)
        return nil;
      return @[ [NSString stringWithFormat:@"%@=%@", n, [parts componentsJoinedByString:delimiter]] ];
    case OASParameterStyleDeepObject:
      if (!isObject)
        return nil;
      {
        NSUInteger i;

        for (i = 0; i + 1 < [parts count]; i += 2)
          [pairs addObject:[NSString stringWithFormat:@"%@%%5B%@%%5D=%@", n, parts[i], parts[i + 1]]];
      }
      return pairs;
    default:
      return nil;
    }
}

static NSString *OASUnencoded(NSArray *parts)
{
  NSMutableArray *plain = [NSMutableArray array];

  for (NSString *part in parts)
    [plain addObject:[part stringByRemovingPercentEncoding] ?: part];
  return [plain componentsJoinedByString:@","];
}

NSString *OASHeaderParameterText(id value, BOOL explode)
{
  BOOL isObject;
  NSArray *parts = OASParts(value, NO, &isObject);
  NSMutableArray *plain = [NSMutableArray array];

  if (parts == nil)
    return nil;
  if (isObject && explode)
    {
      NSUInteger i;

      for (i = 0; i + 1 < [parts count]; i += 2)
        [plain addObject:[NSString stringWithFormat:@"%@=%@", [parts[i] stringByRemovingPercentEncoding],
                                    [parts[i + 1] stringByRemovingPercentEncoding]]];
      return [plain componentsJoinedByString:@","];
    }
  return OASUnencoded(parts);
}

NSArray *OASCookieParameterPairs(NSString *name, id value, BOOL explode)
{
  return OASQueryParameterPairs(name, value, OASParameterStyleForm, explode, NO);
}

NSArray *OASFormPairs(NSString *encoded)
{
  NSMutableArray *pairs = [NSMutableArray array];

  for (NSString *item in [encoded componentsSeparatedByString:@"&"])
    {
      NSRange equals = [item rangeOfString:@"="];
      NSString *name = equals.location == NSNotFound ? item : [item substringToIndex:equals.location];
      NSString *value = equals.location == NSNotFound ? @"" : [item substringFromIndex:NSMaxRange(equals)];

      if ([item length] == 0)
        continue;
      name = [name stringByReplacingOccurrencesOfString:@"+" withString:@" "];
      value = [value stringByReplacingOccurrencesOfString:@"+" withString:@" "];
      [pairs addObject:@[ [name stringByRemovingPercentEncoding] ?: name, [value stringByRemovingPercentEncoding] ?: value ]];
    }
  return pairs;
}
