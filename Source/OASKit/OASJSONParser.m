#import "OASParsers.h"
#import "OASProblem.h"

@interface OASJSONRead : NSObject
{
@public
  OASSource *source;
  unichar *chars;
  NSUInteger length;
  NSUInteger at;
  NSUInteger indent;
  NSString *failure;
  NSUInteger failureAt;
}
@end

@implementation OASJSONRead

- (void)dealloc
{
  free(chars);
}

- (void)fail:(NSString *)message
{
  if (failure == nil)
    {
      failure = message;
      failureAt = MIN(at, length);
    }
}

- (void)skipSpace
{
  while (at < length && (chars[at] == ' ' || chars[at] == '\t' || chars[at] == '\n' || chars[at] == '\r'))
    at++;
}

- (BOOL)take:(unichar)c
{
  [self skipSpace];
  if (at < length && chars[at] == c)
    {
      at++;
      return YES;
    }
  return NO;
}

- (NSString *)stringBody
{
  NSMutableString *s = [NSMutableString string];
  NSUInteger from;

  at++;
  from = at;
  while (at < length)
    {
      unichar c = chars[at];

      if (c == '"')
        {
          [s appendString:[NSString stringWithCharacters:chars + from length:at - from]];
          at++;
          return s;
        }
      if (c < 0x20)
        {
          [self fail:@"a control character in a string"];
          return nil;
        }
      if (c != '\\')
        {
          at++;
          continue;
        }
      [s appendString:[NSString stringWithCharacters:chars + from length:at - from]];
      at++;
      if (at >= length)
        break;
      c = chars[at++];
      switch (c)
        {
        case '"': [s appendString:@"\""]; break;
        case '\\': [s appendString:@"\\"]; break;
        case '/': [s appendString:@"/"]; break;
        case 'b': [s appendString:@"\b"]; break;
        case 'f': [s appendString:@"\f"]; break;
        case 'n': [s appendString:@"\n"]; break;
        case 'r': [s appendString:@"\r"]; break;
        case 't': [s appendString:@"\t"]; break;
        case 'u':
          {
            unichar u = 0;
            NSUInteger k;

            for (k = 0; k < 4; k++, at++)
              {
                unichar h = at < length ? chars[at] : 0;

                u <<= 4;
                if (h >= '0' && h <= '9') u |= h - '0';
                else if (h >= 'a' && h <= 'f') u |= h - 'a' + 10;
                else if (h >= 'A' && h <= 'F') u |= h - 'A' + 10;
                else
                  {
                    [self fail:@"a \\u escape needs four hexadecimal digits"];
                    return nil;
                  }
              }
            [s appendString:[NSString stringWithCharacters:&u length:1]];
          }
          break;
        default:
          at--;
          [self fail:@"an unknown escape in a string"];
          return nil;
        }
      from = at;
    }
  [self fail:@"a string that does not end"];
  return nil;
}

- (OASNode *)value
{
  NSUInteger start;
  unichar c;
  OASNode *node = nil;

  [self skipSpace];
  if (at >= length)
    {
      [self fail:@"a value was expected"];
      return nil;
    }
  start = at;
  c = chars[at];
  if (c == '{' || c == '[')
    {
      BOOL object = c == '{';
      unichar close = object ? '}' : ']';
      NSMutableArray *entries = [NSMutableArray array];
      NSMutableSet *keys = [NSMutableSet set];

      node = object ? [OASNode mapping] : [OASNode sequence];
      at++;
      if (![self take:close])
        {
          do
            {
              OASNode *key = nil, *value;

              if (object)
                {
                  [self skipSpace];
                  if (at >= length || chars[at] != '"')
                    {
                      [self fail:@"a key in quotes was expected"];
                      return nil;
                    }
                  NSUInteger keyStart = at;
                  NSString *text = [self stringBody];

                  if (text == nil)
                    return nil;
                  key = [OASNode scalarWithText:text type:OASScalarString];
                  key.style = OASScalarDoubleQuoted;
                  key.source = source;
                  key.range = NSMakeRange(keyStart, at - keyStart);
                  if ([keys containsObject:text])
                    {
                      at = keyStart;
                      [self fail:[NSString stringWithFormat:@"the key \"%@\" again", text]];
                      return nil;
                    }
                  [keys addObject:text];
                  if (![self take:':'])
                    {
                      [self fail:@"':' was expected after the key"];
                      return nil;
                    }
                }
              value = [self value];
              if (value == nil)
                return nil;
              [entries addObject:[OASNodeEntry entryWithKey:key value:value]];
            }
          while ([self take:',']);
          if (![self take:close])
            {
              [self fail:object ? @"',' or '}' was expected" : @"',' or ']' was expected"];
              return nil;
            }
        }
      node.entries = entries;
      [node keepAsOriginal];
      node.flow = YES;
      if (indent == 0 && [entries count] > 0)
        {
          OASNodeEntry *first = [entries objectAtIndex:0];
          NSUInteger firstAt = first.key ? [first.key range].location : [first.value range].location;

          if ([source lineOfIndex:firstAt] > [source lineOfIndex:start])
            {
              NSUInteger outer = [source indentOfIndex:start], inner = [source indentOfIndex:firstAt];

              if (inner > outer)
                indent = inner - outer;
            }
        }
    }
  else if (c == '"')
    {
      NSString *text = [self stringBody];

      if (text == nil)
        return nil;
      node = [OASNode scalarWithText:text type:OASScalarString];
      node.style = OASScalarDoubleQuoted;
    }
  else
    {
      NSUInteger from = at;
      NSString *word;

      while (at < length && (isalnum(chars[at]) || chars[at] == '-' || chars[at] == '+' || chars[at] == '.'))
        at++;
      word = [NSString stringWithCharacters:chars + from length:at - from];
      if ([word isEqualToString:@"true"] || [word isEqualToString:@"false"])
        node = [OASNode scalarWithText:word type:OASScalarBool];
      else if ([word isEqualToString:@"null"])
        node = [OASNode scalarWithText:word type:OASScalarNull];
      else
        {
          OASScalarType type = OASPlainScalarType(word);

          if ((type != OASScalarInteger && type != OASScalarFloat) || [word hasPrefix:@"+"] || [word hasPrefix:@"."]
              || [word hasPrefix:@"0x"] || [word hasPrefix:@"0o"] || [word hasSuffix:@"."])
            {
              at = from;
              [self fail:@"a value was expected"];
              return nil;
            }
          node = [OASNode scalarWithText:word type:type];
        }
    }
  node.source = source;
  node.range = NSMakeRange(start, at - start);
  node.column = [source indentOfIndex:start];
  node.multiline = [node kind] != OASNodeScalar && [source lineOfIndex:start] != [source lineOfIndex:at - 1];
  node.padded = [node kind] != OASNodeScalar && !node.multiline && start + 1 < length && chars[start + 1] == ' ';
  return node;
}

@end

@implementation OASJSONParser

+ (OASNode *)rootOfSource:(OASSource *)source problems:(NSMutableArray *)problems indent:(NSUInteger *)indent
{
  OASJSONRead *read = [[OASJSONRead alloc] init];
  NSString *text = [source text];
  OASNode *root;

  read->source = source;
  read->length = [text length];
  read->chars = malloc(sizeof(unichar) * (read->length + 1));
  [text getCharacters:read->chars range:NSMakeRange(0, read->length)];
  if (read->length > 0 && read->chars[0] == 0xFEFF)
    read->at = 1;
  root = [read value];
  if (root != nil)
    {
      [read skipSpace];
      if (read->at < read->length)
        [read fail:@"more after the description's end"];
    }
  if (read->failure != nil)
    {
      [problems addObject:[OASProblem problemWithMessage:read->failure
                                                severity:OASProblemError
                                                    line:[source lineOfIndex:read->failureAt]
                                                  column:[source columnOfIndex:read->failureAt]]];
      return nil;
    }
  *indent = read->indent ?: 2;
  return root;
}

@end
