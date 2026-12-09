#import "OASRuntimePrivate.h"
#import "OASRuntimeDefines.h"

NSError *OASRuntimeErrorMake(NSInteger code, NSString *format, ...)
{
  va_list args;
  NSString *message;

  va_start(args, format);
  message = [[NSString alloc] initWithFormat:format arguments:args];
  va_end(args);
  return [NSError errorWithDomain:OASRuntimeErrorDomain code:code userInfo:@{ NSLocalizedDescriptionKey : message }];
}

NSString *OASBase64URL(NSData *data)
{
  NSString *text = [data base64EncodedStringWithOptions:0];

  text = [text stringByReplacingOccurrencesOfString:@"+" withString:@"-"];
  text = [text stringByReplacingOccurrencesOfString:@"/" withString:@"_"];
  return [text stringByReplacingOccurrencesOfString:@"=" withString:@""];
}

NSData *OASDataFromBase64URL(NSString *text)
{
  NSMutableString *padded = [[text stringByReplacingOccurrencesOfString:@"-" withString:@"+"] mutableCopy];

  [padded replaceOccurrencesOfString:@"_" withString:@"/" options:0 range:NSMakeRange(0, [padded length])];
  while ([padded length] % 4 != 0)
    [padded appendString:@"="];
  return [[NSData alloc] initWithBase64EncodedString:padded options:0];
}

NSString *OASHex(NSData *data)
{
  const unsigned char *bytes = [data bytes];
  NSMutableString *hex = [NSMutableString stringWithCapacity:[data length] * 2];
  NSUInteger i;

  for (i = 0; i < [data length]; i++)
    [hex appendFormat:@"%02x", bytes[i]];
  return hex;
}

NSData *OASUTF8(NSString *text)
{
  return [text dataUsingEncoding:NSUTF8StringEncoding] ?: [NSData data];
}

NSString *OASRandomToken(NSUInteger count)
{
  NSMutableData *bytes = [NSMutableData dataWithLength:count];

  OASSystemRandomBytes([bytes mutableBytes], count);
  return OASBase64URL(bytes);
}

BOOL OASDERElement(const unsigned char *bytes, NSUInteger length, NSUInteger *at,
                          unsigned char *tag, NSRange *contents)
{
  NSUInteger i = *at, size;

  if (i + 2 > length)
    return NO;
  *tag = bytes[i++];
  size = bytes[i++];
  if (size & 0x80)
    {
      NSUInteger count = size & 0x7f, k;

      if (count == 0 || count > 4 || i + count > length)
        return NO;
      for (size = 0, k = 0; k < count; k++)
        size = (size << 8) | bytes[i++];
    }
  if (i + size > length)
    return NO;
  *contents = NSMakeRange(i, size);
  *at = i + size;
  return YES;
}

NSData *OASRawECDSASignature(NSData *der, NSUInteger size)
{
  const unsigned char *bytes = [der bytes];
  NSUInteger at = 0, inner;
  unsigned char tag;
  NSRange sequence, integer;
  NSMutableData *raw = [NSMutableData dataWithLength:size * 2];
  int k;

  if (!OASDERElement(bytes, [der length], &at, &tag, &sequence) || tag != 0x30)
    return nil;
  inner = sequence.location;
  for (k = 0; k < 2; k++)
    {
      const unsigned char *value;
      NSUInteger count;

      if (!OASDERElement(bytes, NSMaxRange(sequence), &inner, &tag, &integer) || tag != 0x02)
        return nil;
      value = bytes + integer.location;
      count = integer.length;
      while (count > 0 && *value == 0)
        {
          value++;
          count--;
        }
      if (count > size)
        return nil;
      memcpy((unsigned char *)[raw mutableBytes] + k * size + (size - count), value, count);
    }
  return raw;
}

NSData *OASPEMPrivateKey(NSString *pem, NSString **label)
{
  NSScanner *scanner = [NSScanner scannerWithString:pem];

  while (![scanner isAtEnd])
    {
      NSString *name = nil, *body = nil;

      if (![scanner scanUpToString:@"-----BEGIN " intoString:NULL] && ![scanner scanString:@"-----BEGIN " intoString:NULL])
        return nil;
      [scanner scanString:@"-----BEGIN " intoString:NULL];
      if (![scanner scanUpToString:@"-----" intoString:&name] || ![scanner scanString:@"-----" intoString:NULL])
        return nil;
      if (![scanner scanUpToString:@"-----END " intoString:&body])
        return nil;
      if ([name hasSuffix:@"PRIVATE KEY"] && ![name hasPrefix:@"ENCRYPTED"])
        {
          if (label != NULL)
            *label = name;
          return [[NSData alloc] initWithBase64EncodedString:body options:NSDataBase64DecodingIgnoreUnknownCharacters];
        }
    }
  return nil;
}

BOOL OASPrivateKeyIsEC(NSString *pem)
{
  static const unsigned char ecPublicKey[] = { 0x2A, 0x86, 0x48, 0xCE, 0x3D, 0x02, 0x01 };
  NSString *label = nil;
  NSData *der = OASPEMPrivateKey(pem, &label);
  const unsigned char *bytes = [der bytes];
  NSUInteger at = 0, inner;
  unsigned char tag;
  NSRange sequence, element;

  if ([label isEqualToString:@"EC PRIVATE KEY"])
    return YES;
  if (![label isEqualToString:@"PRIVATE KEY"] || !OASDERElement(bytes, [der length], &at, &tag, &sequence))
    return NO;
  inner = sequence.location;
  if (!OASDERElement(bytes, NSMaxRange(sequence), &inner, &tag, &element)
      || !OASDERElement(bytes, NSMaxRange(sequence), &inner, &tag, &element) || tag != 0x30)
    return NO;
  inner = element.location;
  if (!OASDERElement(bytes, NSMaxRange(element), &inner, &tag, &element) || tag != 0x06)
    return NO;
  return element.length == sizeof ecPublicKey && memcmp(bytes + element.location, ecPublicKey, sizeof ecPublicKey) == 0;
}
