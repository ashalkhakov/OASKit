#import "OASJSONValues.h"
#import "OASRuntimePrivate.h"

static id OASJSONWrong(NSString *where, NSString *what, id value, NSError **error)
{
  if (error != NULL)
    *error = OASRuntimeErrorMake(OASRuntimeErrorBadValue, @"%@ should be %@, not %@", where, what,
                                 [value isKindOfClass:[NSNull class]] ? @"null" : NSStringFromClass([value class]));
  return nil;
}

NSError *OASJSONMissing(NSString *where)
{
  return OASRuntimeErrorMake(OASRuntimeErrorBadValue, @"%@ is missing", where);
}

NSString *OASJSONString(id value, NSString *where, NSError **error)
{
  return [value isKindOfClass:[NSString class]] ? value : OASJSONWrong(where, @"a string", value, error);
}

NSNumber *OASJSONNumber(id value, NSString *where, NSError **error)
{
  return [value isKindOfClass:[NSNumber class]] && !OASIsBoolNumber(value) ? value : OASJSONWrong(where, @"a number", value, error);
}

NSNumber *OASJSONBool(id value, NSString *where, NSError **error)
{
  return OASIsBoolNumber(value) ? value : OASJSONWrong(where, @"true or false", value, error);
}

NSDictionary *OASJSONObject(id value, NSString *where, NSError **error)
{
  return [value isKindOfClass:[NSDictionary class]] ? value : OASJSONWrong(where, @"an object", value, error);
}

static NSCalendar *OASUTCCalendar(void)
{
  NSCalendar *calendar = [[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierGregorian];

  [calendar setTimeZone:[NSTimeZone timeZoneForSecondsFromGMT:0]];
  return calendar;
}

NSDate *OASJSONDate(id value, NSString *where, NSError **error)
{
  int year, month, day, hour, minute, second, consumed = 0;
  const char *text;
  double fraction = 0;
  long offset = 0;
  NSDateComponents *components;
  NSDate *date;

  if (![value isKindOfClass:[NSString class]])
    return OASJSONWrong(where, @"a date-time", value, error);
  text = [value UTF8String];
  if (sscanf(text, "%4d-%2d-%2d%*1[Tt ]%2d:%2d:%2d%n", &year, &month, &day, &hour, &minute, &second, &consumed) != 6)
    return OASJSONWrong(where, @"a date-time", value, error);
  text += consumed;
  if (*text == '.')
    {
      double scale = 0.1;

      for (text++; *text >= '0' && *text <= '9'; text++, scale /= 10)
        fraction += (*text - '0') * scale;
    }
  if (*text == 'Z' || *text == 'z')
    text++;
  else if (*text == '+' || *text == '-')
    {
      int hours, minutes;

      if (sscanf(text + 1, "%2d:%2d", &hours, &minutes) != 2)
        return OASJSONWrong(where, @"a date-time", value, error);
      offset = (hours * 3600 + minutes * 60) * (*text == '-' ? -1 : 1);
      text += 6;
    }
  else
    return OASJSONWrong(where, @"a date-time with its offset", value, error);
  if (*text != '\0')
    return OASJSONWrong(where, @"a date-time", value, error);
  components = [[NSDateComponents alloc] init];
  [components setYear:year];
  [components setMonth:month];
  [components setDay:day];
  [components setHour:hour];
  [components setMinute:minute];
  [components setSecond:second];
  date = [OASUTCCalendar() dateFromComponents:components];
  return [date dateByAddingTimeInterval:fraction - offset];
}

NSData *OASJSONBase64(id value, NSString *where, NSError **error)
{
  NSData *data = [value isKindOfClass:[NSString class]]
    ? [[NSData alloc] initWithBase64EncodedString:value options:NSDataBase64DecodingIgnoreUnknownCharacters] : nil;

  return data ?: OASJSONWrong(where, @"base64", value, error);
}

NSArray *OASJSONArray(id value, NSString *where, NSError **error, id (^item)(id, NSString *, NSError **))
{
  NSMutableArray *array = [NSMutableArray array];
  NSUInteger index = 0;

  if (![value isKindOfClass:[NSArray class]])
    return OASJSONWrong(where, @"an array", value, error);
  for (id each in value)
    {
      id read = item(each, [NSString stringWithFormat:@"%@[%lu]", where, (unsigned long)index++], error);

      if (read == nil)
        return nil;
      [array addObject:read];
    }
  return array;
}

NSDictionary *OASJSONMap(id value, NSString *where, NSError **error, id (^item)(id, NSString *, NSError **))
{
  NSMutableDictionary *map = [NSMutableDictionary dictionary];

  if (![value isKindOfClass:[NSDictionary class]])
    return OASJSONWrong(where, @"an object", value, error);
  for (NSString *key in value)
    {
      id read = item([value objectForKey:key], [NSString stringWithFormat:@"%@.%@", where, key], error);

      if (read == nil)
        return nil;
      [map setObject:read forKey:key];
    }
  return map;
}

NSString *OASJSONDateText(NSDate *date)
{
  NSDateComponents *parts = [OASUTCCalendar() components:NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay
                                                         | NSCalendarUnitHour | NSCalendarUnitMinute | NSCalendarUnitSecond
                                                fromDate:date];
  double seconds = [date timeIntervalSince1970];
  long milliseconds = lround((seconds - floor(seconds)) * 1000) % 1000;

  return [NSString stringWithFormat:@"%04ld-%02ld-%02ldT%02ld:%02ld:%02ld.%03ldZ", (long)[parts year], (long)[parts month],
                   (long)[parts day], (long)[parts hour], (long)[parts minute], (long)[parts second], milliseconds];
}

NSString *OASJSONBase64Text(NSData *data)
{
  return [data base64EncodedStringWithOptions:0];
}

NSArray *OASJSONMapArray(NSArray *array, id (^item)(id))
{
  NSMutableArray *mapped = [NSMutableArray arrayWithCapacity:[array count]];

  for (id each in array)
    [mapped addObject:item(each) ?: [NSNull null]];
  return mapped;
}

NSDictionary *OASJSONMapValues(NSDictionary *dictionary, id (^item)(id))
{
  NSMutableDictionary *mapped = [NSMutableDictionary dictionaryWithCapacity:[dictionary count]];

  for (NSString *key in dictionary)
    [mapped setObject:item([dictionary objectForKey:key]) ?: [NSNull null] forKey:key];
  return mapped;
}
