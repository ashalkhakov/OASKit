#import "OASParsers.h"
#import "OASProblem.h"
#import <yaml.h>

@interface OASYAMLRead : NSObject
{
@public
  OASSource *source;
  NSString *text;
  unichar *chars;
  NSUInteger length;
  /* Code point indices (libyaml's marks) of the characters UTF-16 needs
   * two units for, in order. */
  NSUInteger *astral;
  NSUInteger astralCount;
  NSUInteger bom;
  NSUInteger indent;
}
@end

@implementation OASYAMLRead

- (void)dealloc
{
  free(chars);
  free(astral);
}

- (NSUInteger)indexOfMark:(yaml_mark_t)mark
{
  NSUInteger low = 0, high = astralCount, index = mark.index;

  while (low < high)
    {
      NSUInteger mid = (low + high) / 2;

      if (astral[mid] < index)
        low = mid + 1;
      else
        high = mid;
    }
  return MIN(index + low + bom, length);
}

- (NSUInteger)dashBefore:(NSUInteger)index
{
  NSUInteger i = index;

  while (i > 0)
    {
      unichar c = chars[i - 1];

      if (c == ' ' || c == '\t' || c == '\n' || c == '\r')
        {
          i--;
          continue;
        }
      return c == '-' ? i - 1 : index;
    }
  return index;
}

- (NSUInteger)firstStartOf:(OASNode *)node
{
  OASNodeEntry *first = [[node entries] objectAtIndex:0];

  if ([node kind] == OASNodeMapping)
    return [[first key] range].location;
  return [self dashBefore:[[first value] range].location];
}

/* Where an entry whose key or dash is at index begins: there, when
 * something comes before it on its line (the first key after a dash);
 * otherwise at its line, or at the comment lines just above it at its
 * column, which are about it -- not above floor. */
- (NSUInteger)entryStartOf:(NSUInteger)index floor:(NSUInteger)floor
{
  NSUInteger lineStart = [source lineStartOfIndex:index], i, start, column;

  for (i = lineStart; i < index; i++)
    if (chars[i] != ' ' && chars[i] != '\t')
      return index;
  column = index - lineStart;
  start = lineStart;
  while (start > floor)
    {
      NSUInteger previous = [source lineStartOfIndex:start - 1], j = previous;

      if (previous < floor)
        break;
      while (j < start && chars[j] == ' ')
        j++;
      if (j - previous != column || j >= start || chars[j] != '#')
        break;
      start = previous;
    }
  return start;
}

/* A block collection's extent: from its first entry to the line where what
 * follows it begins; each entry's lines; and the lines before its first
 * entry that are not about it, from the line after its key. */
- (void)layOut:(OASNode *)node end:(NSUInteger)end leadingFrom:(NSUInteger)leadingFrom depth:(NSUInteger)depth parentColumn:(NSUInteger)parentColumn
{
  if ([node fromAlias])
    return;
  if ([node isBlockScalar])
    {
      node.range = NSMakeRange([node range].location, end - [node range].location);
      return;
    }
  if (![node isBlockCollection])
    return;

  NSArray *entries = [node entries];
  NSUInteger count = [entries count], i;
  NSUInteger *tokens = malloc(sizeof(NSUInteger) * count), *starts = malloc(sizeof(NSUInteger) * count);
  BOOL mapping = [node kind] == OASNodeMapping;

  for (i = 0; i < count; i++)
    {
      OASNodeEntry *entry = [entries objectAtIndex:i];

      tokens[i] = mapping ? [[entry key] range].location : [self dashBefore:[[entry value] range].location];
      starts[i] = [self entryStartOf:tokens[i]
                               floor:i > 0 ? [source nextLineStartOfIndex:tokens[i - 1]]
                                           : (leadingFrom != NSNotFound ? leadingFrom : [source lineStartOfIndex:tokens[0]])];
    }
  node.column = [source indentOfIndex:tokens[0]];
  node.start = tokens[0];
  if (depth == 1 && indent == 0 && node.column > parentColumn)
    indent = node.column - parentColumn;
  if (leadingFrom != NSNotFound && starts[0] > leadingFrom && [source lineStartOfIndex:starts[0]] == starts[0])
    node.leadingRange = NSMakeRange(leadingFrom, starts[0] - leadingFrom);
  node.range = NSMakeRange(starts[0], end - starts[0]);
  for (i = 0; i < count; i++)
    {
      OASNodeEntry *entry = [entries objectAtIndex:i];
      NSUInteger e = i + 1 < count ? starts[i + 1] : end;

      NSUInteger keyLine = [source lineStartOfIndex:tokens[i]];
      OASNode *value = [entry value];

      entry.range = NSMakeRange(starts[i], e - starts[i]);
      if (starts[i] < keyLine)
        entry.comments = NSMakeRange(starts[i], keyLine - starts[i]);
      if (mapping && [value range].location != NSNotFound && ![value isBlockCollection] && ![value isBlockScalar]
          && [source lineOfIndex:NSMaxRange([value range])] == [source lineOfIndex:tokens[i]])
        {
          NSUInteger j = NSMaxRange([value range]), lineEnd = [source nextLineStartOfIndex:tokens[i]];

          while (j < lineEnd && (chars[j] == ' ' || chars[j] == '\t'))
            j++;
          if (j < lineEnd && chars[j] == '#')
            {
              NSUInteger stop = lineEnd;

              while (stop > j && (chars[stop - 1] == '\n' || chars[stop - 1] == '\r'))
                stop--;
              entry.lineComment = NSMakeRange(NSMaxRange([value range]), stop - NSMaxRange([value range]));
            }
        }
      [self layOut:[entry value]
               end:e
       leadingFrom:mapping ? [source nextLineStartOfIndex:tokens[i]] : NSNotFound
             depth:depth + 1
      parentColumn:node.column];
    }
  free(tokens);
  free(starts);
}

@end

@implementation OASYAMLParser

static BOOL OASAllCharacters(NSString *s, NSUInteger from, NSString *allowed)
{
  NSUInteger i;

  if (from >= [s length])
    return NO;
  for (i = from; i < [s length]; i++)
    if ([allowed rangeOfString:[s substringWithRange:NSMakeRange(i, 1)]].location == NSNotFound)
      return NO;
  return YES;
}

static BOOL OASIsYAMLFloat(NSString *s)
{
  NSUInteger i = 0, n = [s length], digits = 0;
  unichar c;

  if (n == 0)
    return NO;
  if ([s isEqualToString:@".nan"] || [s isEqualToString:@".NaN"] || [s isEqualToString:@".NAN"])
    return YES;
  c = [s characterAtIndex:0];
  if (c == '-' || c == '+')
    i++;
  NSString *rest = [s substringFromIndex:i];
  if ([rest isEqualToString:@".inf"] || [rest isEqualToString:@".Inf"] || [rest isEqualToString:@".INF"])
    return YES;
  for (; i < n && isdigit([s characterAtIndex:i]); i++)
    digits++;
  if (i < n && [s characterAtIndex:i] == '.')
    {
      for (i++; i < n && isdigit([s characterAtIndex:i]); i++)
        digits++;
    }
  if (digits == 0)
    return NO;
  if (i < n && ([s characterAtIndex:i] == 'e' || [s characterAtIndex:i] == 'E'))
    {
      NSUInteger exponent = 0;

      i++;
      if (i < n && ([s characterAtIndex:i] == '-' || [s characterAtIndex:i] == '+'))
        i++;
      for (; i < n && isdigit([s characterAtIndex:i]); i++)
        exponent++;
      if (exponent == 0)
        return NO;
    }
  return i == n;
}

/* What a plain scalar is, by YAML 1.2's core schema. */
OASScalarType OASPlainScalarType(NSString *s)
{
  NSUInteger from = 0;

  if ([s length] == 0 || [s isEqualToString:@"~"] || [s isEqualToString:@"null"]
      || [s isEqualToString:@"Null"] || [s isEqualToString:@"NULL"])
    return OASScalarNull;
  if ([s isEqualToString:@"true"] || [s isEqualToString:@"True"] || [s isEqualToString:@"TRUE"]
      || [s isEqualToString:@"false"] || [s isEqualToString:@"False"] || [s isEqualToString:@"FALSE"])
    return OASScalarBool;
  if ([s hasPrefix:@"0x"] && OASAllCharacters(s, 2, @"0123456789abcdefABCDEF"))
    return OASScalarInteger;
  if ([s hasPrefix:@"0o"] && OASAllCharacters(s, 2, @"01234567"))
    return OASScalarInteger;
  if ([s hasPrefix:@"-"] || [s hasPrefix:@"+"])
    from = 1;
  if (OASAllCharacters(s, from, @"0123456789"))
    return OASScalarInteger;
  if (OASIsYAMLFloat(s))
    return OASScalarFloat;
  return OASScalarString;
}

static NSString *OASString(const unsigned char *bytes, size_t length)
{
  if (bytes == NULL)
    return nil;
  return [[NSString alloc] initWithBytes:bytes length:length encoding:NSUTF8StringEncoding];
}

static NSString *OASCString(const unsigned char *bytes)
{
  return bytes == NULL ? nil : OASString(bytes, strlen((const char *)bytes));
}

+ (OASNode *)rootOfSource:(OASSource *)source problems:(NSMutableArray *)problems indent:(NSUInteger *)indent
{
  OASYAMLRead *read = [[OASYAMLRead alloc] init];
  NSString *text = [source text];
  NSData *utf8 = [text dataUsingEncoding:NSUTF8StringEncoding];
  NSMutableArray *stack = [NSMutableArray array];
  NSMutableArray *frames = [NSMutableArray array];
  NSMutableArray *pendingKeys = [NSMutableArray array];
  NSMutableArray *starts = [NSMutableArray array];
  NSMutableDictionary *anchors = [NSMutableDictionary dictionary];
  OASNode *root = nil;
  yaml_parser_t parser;
  BOOL done = NO, failed = NO;
  NSUInteger documents = 0, i, cp = 0;

  read->source = source;
  read->text = text;
  read->length = [text length];
  read->chars = malloc(sizeof(unichar) * (read->length + 1));
  [text getCharacters:read->chars range:NSMakeRange(0, read->length)];
  read->astral = malloc(sizeof(NSUInteger) * (read->length / 2 + 1));
  for (i = 0; i < read->length; i++, cp++)
    {
      unichar c = read->chars[i];

      if (c >= 0xD800 && c <= 0xDBFF && i + 1 < read->length)
        {
          read->astral[read->astralCount++] = cp;
          i++;
        }
    }
  read->bom = (read->length > 0 && read->chars[0] == 0xFEFF) ? 1 : 0;

  yaml_parser_initialize(&parser);
  yaml_parser_set_input_string(&parser, [utf8 bytes], [utf8 length]);
  yaml_parser_set_encoding(&parser, YAML_UTF8_ENCODING);

  while (!done && !failed)
    {
      yaml_event_t event;
      OASNode *node = nil;
      NSUInteger start, end;

      if (!yaml_parser_parse(&parser, &event))
        {
          NSString *message = OASCString((const unsigned char *)parser.problem) ?: @"the YAML cannot be read";

          if (parser.context != NULL)
            message = [NSString stringWithFormat:@"%@ %@", OASCString((const unsigned char *)parser.context), message];
          [problems addObject:[OASProblem problemWithMessage:message
                                                    severity:OASProblemError
                                                        line:parser.problem_mark.line + 1
                                                      column:parser.problem_mark.column + 1]];
          failed = YES;
          break;
        }
      start = [read indexOfMark:event.start_mark];
      end = [read indexOfMark:event.end_mark];
      switch (event.type)
        {
        case YAML_STREAM_END_EVENT:
          done = YES;
          break;
        case YAML_DOCUMENT_START_EVENT:
          if (++documents > 1)
            {
              [problems addObject:[OASProblem problemWithMessage:@"a description is one YAML document; this is another"
                                                        severity:OASProblemError
                                                            line:event.start_mark.line + 1
                                                          column:event.start_mark.column + 1]];
              failed = YES;
            }
          break;
        case YAML_ALIAS_EVENT:
          {
            NSString *name = OASCString(event.data.alias.anchor);
            OASNode *anchored = [anchors objectForKey:name];

            if (anchored == nil)
              {
                [problems addObject:[OASProblem problemWithMessage:[NSString stringWithFormat:@"no anchor &%@ before this alias", name]
                                                          severity:OASProblemError
                                                              line:event.start_mark.line + 1
                                                            column:event.start_mark.column + 1]];
                failed = YES;
                break;
              }
            node = [anchored deepCopyFromAlias];
            node.source = source;
            node.range = NSMakeRange(start, end - start);
            node.anchor = nil;
          }
          break;
        case YAML_SCALAR_EVENT:
          {
            NSString *value = OASString(event.data.scalar.value, event.data.scalar.length) ?: @"";
            NSString *tag = OASCString(event.data.scalar.tag);
            OASScalarType type = OASScalarString;
            OASScalarStyle style = OASScalarPlain;

            switch (event.data.scalar.style)
              {
              case YAML_SINGLE_QUOTED_SCALAR_STYLE: style = OASScalarSingleQuoted; break;
              case YAML_DOUBLE_QUOTED_SCALAR_STYLE: style = OASScalarDoubleQuoted; break;
              case YAML_LITERAL_SCALAR_STYLE: style = OASScalarLiteral; break;
              case YAML_FOLDED_SCALAR_STYLE: style = OASScalarFolded; break;
              default: style = OASScalarPlain; break;
              }
            if (style == OASScalarPlain && tag == nil)
              type = OASPlainScalarType(value);
            node = [OASNode scalarWithText:value type:type];
            node.style = style;
            node.tag = tag;
            node.anchor = OASCString(event.data.scalar.anchor);
            node.source = source;
            node.range = NSMakeRange(start, end - start);
          }
          break;
        case YAML_SEQUENCE_START_EVENT:
        case YAML_MAPPING_START_EVENT:
          {
            BOOL mapping = event.type == YAML_MAPPING_START_EVENT;
            OASNode *collection = mapping ? [OASNode mapping] : [OASNode sequence];

            collection.source = source;
            collection.flow = mapping ? event.data.mapping_start.style == YAML_FLOW_MAPPING_STYLE
                                      : event.data.sequence_start.style == YAML_FLOW_SEQUENCE_STYLE;
            collection.anchor = OASCString(mapping ? event.data.mapping_start.anchor : event.data.sequence_start.anchor);
            collection.tag = OASCString(mapping ? event.data.mapping_start.tag : event.data.sequence_start.tag);
            [stack addObject:collection];
            [frames addObject:[NSMutableArray array]];
            [pendingKeys addObject:[NSNull null]];
            [starts addObject:@(start)];
          }
          break;
        case YAML_SEQUENCE_END_EVENT:
        case YAML_MAPPING_END_EVENT:
          {
            NSUInteger from = [[starts lastObject] unsignedIntegerValue];

            node = [stack lastObject];
            node.entries = [frames lastObject];
            [node keepAsOriginal];
            node.range = NSMakeRange(from, end - from);
            node.multiline = node.flow && [[text substringWithRange:node.range] rangeOfString:@"\n"].location != NSNotFound;
            node.padded = node.flow && !node.multiline && from + 1 < read->length && read->chars[from + 1] == ' ';
            [stack removeLastObject];
            [frames removeLastObject];
            [pendingKeys removeLastObject];
            [starts removeLastObject];
          }
          break;
        default:
          break;
        }
      yaml_event_delete(&event);
      if (node == nil)
        continue;
      if ([node anchor] != nil)
        [anchors setObject:node forKey:[node anchor]];
      if ([stack count] == 0)
        {
          root = node;
          continue;
        }
      OASNode *top = [stack lastObject];
      NSMutableArray *entries = [frames lastObject];

      if ([top kind] == OASNodeSequence)
        [entries addObject:[OASNodeEntry entryWithKey:nil value:node]];
      else if ([pendingKeys lastObject] == [NSNull null])
        {
          if ([node kind] != OASNodeScalar)
            {
              [problems addObject:[OASProblem problemWithMessage:@"a key that is not a scalar"
                                                        severity:OASProblemError
                                                            line:[source lineOfIndex:[node range].location]
                                                          column:[source columnOfIndex:[node range].location]]];
              failed = YES;
            }
          [pendingKeys replaceObjectAtIndex:[pendingKeys count] - 1 withObject:node];
        }
      else
        {
          [entries addObject:[OASNodeEntry entryWithKey:[pendingKeys lastObject] value:node]];
          [pendingKeys replaceObjectAtIndex:[pendingKeys count] - 1 withObject:[NSNull null]];
        }
    }
  yaml_parser_delete(&parser);
  if (failed)
    return nil;
  if (root == nil)
    {
      [problems addObject:[OASProblem problemWithMessage:@"the description is empty" severity:OASProblemError line:1 column:1]];
      return nil;
    }
  [read layOut:root end:read->length leadingFrom:0 depth:0 parentColumn:0];
  if ([root isBlockCollection] && [root leadingRange].location == NSNotFound)
    root.leadingRange = NSMakeRange(0, [root range].location);
  *indent = read->indent ?: 2;
  return root;
}

@end
