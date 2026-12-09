#import "OASObject+Private.h"
#import "OASModel.h"
#import "OASDocument.h"
#import "OASParsers.h"

static NSUInteger OASWriterPass;

static BOOL OASIsExtension(NSString *key)
{
  return [key hasPrefix:@"x-"];
}

#pragma mark - The objects into the carrier

@interface OASCarrierUpdate : NSObject
@end

@implementation OASCarrierUpdate

/* The entry for a key (nil in a sequence) and a value node: the one the
 * collection has, or had when it was read, else a new one, with the key
 * node it has for that key. */
+ (OASNodeEntry *)entryForKey:(NSString *)key value:(OASNode *)value in:(OASNode *)collection
{
  OASNode *keyNode = nil;
  OASNodeEntry *previous = nil, *made;

  for (NSArray *entries in @[ [collection entries], [collection originalEntries] ])
    for (OASNodeEntry *entry in entries)
      {
        BOOL sameKey = key == nil ? [entry key] == nil : [[entry keyText] isEqualToString:key];

        if (!sameKey)
          continue;
        if ([entry value] == value)
          return entry;
        if (key != nil && previous == nil)
          {
            previous = entry;
            keyNode = [entry key];
          }
      }
  if (key != nil && keyNode == nil)
    keyNode = [OASNode scalarWithText:key type:OASScalarString];
  made = [OASNodeEntry entryWithKey:keyNode value:value];
  if (previous != nil)
    {
      made.comments = [previous comments];
      made.lineComment = [previous lineComment];
    }
  return made;
}

+ (OASNode *)reusable:(OASNodeKind)kind in:(OASNode *)mapping key:(NSString *)key
{
  OASNode *current = [mapping nodeForKey:key], *original = [[mapping originalEntryForKey:key] value];

  if ([current kind] == kind && current != nil)
    return current;
  if ([original kind] == kind && original != nil)
    return original;
  return kind == OASNodeMapping ? [OASNode mapping] : [OASNode sequence];
}

+ (NSArray *)entriesForMap:(OASMap *)map in:(OASNode *)collection
{
  NSMutableArray *entries = [NSMutableArray array];

  [map enumerateKeysAndObjectsUsingBlock:^(NSString *key, OASObject *child, BOOL *stop) {
    [entries addObject:[self entryForKey:key value:[child node] in:collection]];
  }];
  return entries;
}

/* The collection's entries: the map's, with those that are not its
 * (extensions, other fields) kept before and after them where they were. */
+ (void)setEntries:(NSArray *)modelEntries of:(OASNode *)collection keeping:(BOOL (^)(NSString *key))isOther
{
  NSMutableArray *leading = [NSMutableArray array], *trailing = [NSMutableArray array], *entries;
  BOOL seenModel = NO;

  for (OASNodeEntry *entry in [collection entries])
    {
      if (isOther([entry keyText]))
        [seenModel ? trailing : leading addObject:entry];
      else
        seenModel = YES;
    }
  entries = leading;
  [entries addObjectsFromArray:modelEntries];
  [entries addObjectsFromArray:trailing];
  collection.entries = entries;
}

/* A node made for a value, written as the one it takes the place of was:
 * in flow, in the same quotes. */
+ (OASNode *)node:(OASNode *)node styledAs:(OASNode *)previous
{
  if (previous == nil || [previous kind] != [node kind])
    return node;
  if ([node kind] == OASNodeScalar)
    {
      if ([previous style] == OASScalarSingleQuoted || [previous style] == OASScalarDoubleQuoted)
        node.style = [previous style];
      return node;
    }
  node.flow = [previous flow];
  node.padded = [previous padded];
  return node;
}

+ (OASNode *)nodeForValue:(id)value field:(OASField *)field in:(OASNode *)mapping
{
  NSString *key = [field key];
  OASNode *current = [mapping nodeForKey:key], *original = [[mapping originalEntryForKey:key] value];

  switch ([field kind])
    {
    case OASFieldString:
      for (OASNode *candidate in @[ current ?: [NSNull null], original ?: [NSNull null] ])
        if (candidate != (id)[NSNull null] && [candidate kind] == OASNodeScalar
            && [candidate scalarType] != OASScalarNull && [[candidate text] isEqualToString:value])
          return candidate;
      return [self node:[OASNode scalarWithText:value type:OASScalarString] styledAs:current ?: original];
    case OASFieldBool:
    case OASFieldNumber:
    case OASFieldValue:
      for (OASNode *candidate in @[ current ?: [NSNull null], original ?: [NSNull null] ])
        {
          if (candidate == (id)[NSNull null])
            continue;
          if ([field kind] == OASFieldBool && [candidate scalarType] != OASScalarBool)
            continue;
          if ([[candidate plainValue] isEqual:value]
              && (OASNumberIsBool(value) == ([candidate kind] == OASNodeScalar && [candidate scalarType] == OASScalarBool)))
            return candidate;
        }
      return [self node:[OASNode nodeWithValue:value] styledAs:current ?: original];
    case OASFieldObject:
      return [(OASObject *)value node];
    case OASFieldList:
      {
        OASNode *sequence = [self reusable:OASNodeSequence in:mapping key:key];
        NSMutableArray *entries = [NSMutableArray array];

        for (OASObject *child in value)
          [entries addObject:[self entryForKey:nil value:[child node] in:sequence]];
        sequence.entries = entries;
        return sequence;
      }
    case OASFieldMap:
    case OASFieldExtensibleMap:
      {
        OASNode *map = [self reusable:OASNodeMapping in:mapping key:key];
        NSArray *entries = [self entriesForMap:value in:map];

        if ([field kind] == OASFieldMap)
          map.entries = entries;
        else
          [self setEntries:entries of:map keeping:^BOOL (NSString *name) { return OASIsExtension(name); }];
        return map;
      }
    case OASFieldEntries:
      break;
    }
  return nil;
}

/* Where a field the mapping does not have goes: after the fields before
 * it in the specification's order, else before those after it. */
+ (NSUInteger)insertionIndexForKey:(NSString *)key in:(OASNode *)mapping fields:(NSArray *)fields
{
  NSMutableArray *keys = [NSMutableArray array];
  NSUInteger order, i, after = NSNotFound;
  NSArray *entries = [mapping entries];

  for (OASField *field in fields)
    [keys addObject:[field key]];
  order = [keys indexOfObject:key];
  for (i = 0; i < [entries count]; i++)
    {
      NSUInteger other = [keys indexOfObject:[[entries objectAtIndex:i] keyText] ?: @""];

      if (other == NSNotFound)
        continue;
      if (other < order)
        after = i;
      else if (after == NSNotFound)
        return i;
    }
  return after == NSNotFound ? [entries count] : after + 1;
}

+ (void)setNode:(OASNode *)node forKey:(NSString *)key in:(OASNode *)mapping fields:(NSArray *)fields
{
  OASNodeEntry *current = [mapping entryForKey:key];
  NSMutableArray *entries;

  if (current != nil && [current value] == node)
    return;
  entries = [[mapping entries] mutableCopy];
  OASNodeEntry *entry = [self entryForKey:key value:node in:mapping];
  if (current != nil)
    [entries replaceObjectAtIndex:[entries indexOfObjectIdenticalTo:current] withObject:entry];
  else
    [entries insertObject:entry atIndex:[self insertionIndexForKey:key in:mapping fields:fields]];
  mapping.entries = entries;
}

+ (void)removeKey:(NSString *)key from:(OASNode *)mapping
{
  OASNodeEntry *current = [mapping entryForKey:key];
  NSMutableArray *entries;

  if (current == nil)
    return;
  entries = [[mapping entries] mutableCopy];
  [entries removeObjectIdenticalTo:current];
  mapping.entries = entries;
}

+ (void)push:(OASObject *)object
{
  NSArray *fields = [[object class] fields];
  OASNode *node;

  for (OASField *field in fields)
    for (OASObject *child in [OASObject objectsInValue:[object valueForKey:[field name]] field:field])
      [self push:child];
  node = [object node];
  if (node != nil && ![object changed])
    return;

  if ([object isKindOfClass:[OASSchema class]] && [(OASSchema *)object booleanSchema] != nil)
    {
      NSNumber *value = [(OASSchema *)object booleanSchema];

      if (!([node kind] == OASNodeScalar && [node scalarType] == OASScalarBool && [[node plainValue] isEqual:value]))
        {
          [object setNode:[OASNode nodeWithValue:[value boolValue] ? @YES : @NO]];
          [[object owner] setChanged:YES];
        }
      [object setChanged:NO];
      return;
    }
  if (node == nil || [node kind] != OASNodeMapping)
    {
      node = [OASNode mapping];
      [object setNode:node];
      [[object owner] setChanged:YES];
    }

  for (OASField *field in fields)
    {
      id value = [object valueForKey:[field name]];
      NSString *key = [field key];

      if ([field kind] == OASFieldEntries)
        {
          NSArray *entries = [self entriesForMap:value ?: [OASMap map] in:node];
          Class objectClass = [object class];

          [self setEntries:entries of:node keeping:^BOOL (NSString *name) {
            return OASIsExtension(name) || [objectClass fieldForKey:name] != nil;
          }];
          continue;
        }
      if (value == nil)
        {
          if (![[object unreadKeys] containsObject:key])
            [self removeKey:key from:node];
          continue;
        }
      [self setNode:[self nodeForValue:value field:field in:node] forKey:key in:node fields:fields];
    }
  [object setChanged:NO];
}

@end

#pragma mark - The carrier into text

@interface OASEmitter : NSObject
{
@public
  NSMutableString *out;
  OASSource *source;
  NSString *text;
  NSString *newline;
  NSUInteger unit;
  NSUInteger pass;
}
@end

@implementation OASEmitter

- (void)append:(NSString *)s
{
  [out appendString:s];
}

- (void)spaces:(NSUInteger)n
{
  NSUInteger i;

  for (i = 0; i < n; i++)
    [out appendString:@" "];
}

- (BOOL)atLineStart
{
  return [out length] == 0 || [out characterAtIndex:[out length] - 1] == '\n';
}

- (void)endLine
{
  if (![self atLineStart])
    [out appendString:newline];
}

- (void)copyRange:(NSRange)range
{
  [out appendString:[text substringWithRange:range]];
}

/* The text in the range, its lines after the first moved by delta columns. */
- (void)copyRange:(NSRange)range shift:(NSInteger)delta
{
  NSString *s = [text substringWithRange:range];
  NSArray *lines;
  NSUInteger i;

  if (delta == 0 || [s rangeOfString:@"\n"].location == NSNotFound)
    {
      [out appendString:s];
      return;
    }
  lines = [s componentsSeparatedByString:@"\n"];
  for (i = 0; i < [lines count]; i++)
    {
      NSString *line = [lines objectAtIndex:i];

      if (i > 0)
        {
          [out appendString:@"\n"];
          if ([line length] > 0 && ![line isEqualToString:@"\r"])
            {
              if (delta > 0)
                [self spaces:delta];
              else
                {
                  NSUInteger strip = 0;

                  while (strip < (NSUInteger)-delta && strip < [line length] && [line characterAtIndex:strip] == ' ')
                    strip++;
                  line = [line substringFromIndex:strip];
                }
            }
        }
      [out appendString:line];
    }
}

- (void)lineComment:(NSRange)comment
{
  if (comment.location != NSNotFound)
    [self copyRange:comment];
}

- (BOOL)startsLine:(NSRange)range
{
  return [source lineStartOfIndex:range.location] == range.location;
}

- (NSUInteger)lineIndentAt:(NSUInteger)index
{
  NSUInteger start = [source lineStartOfIndex:index], i = start;

  while (i < [text length] && [text characterAtIndex:i] == ' ')
    i++;
  return i - start;
}

static BOOL OASPlainSafe(NSString *s, BOOL flow)
{
  NSCharacterSet *indicators = [NSCharacterSet characterSetWithCharactersInString:@"-?:,[]{}#&*!|>'\"%@`<=~ \t"];
  NSUInteger i;

  if ([s length] == 0 || OASPlainScalarType(s) != OASScalarString)
    return NO;
  if ([indicators characterIsMember:[s characterAtIndex:0]] || [s hasSuffix:@" "] || [s hasSuffix:@":"])
    return NO;
  if ([s rangeOfString:@": "].location != NSNotFound || [s rangeOfString:@" #"].location != NSNotFound)
    return NO;
  for (i = 0; i < [s length]; i++)
    {
      unichar c = [s characterAtIndex:i];

      if (c < 0x20 || c == 0x7F || c == 0xFEFF || (c >= 0x80 && c <= 0x9F))
        return NO;
      if (flow && (c == ',' || c == '[' || c == ']' || c == '{' || c == '}'))
        return NO;
    }
  return YES;
}

static NSString *OASQuoted(NSString *s)
{
  NSMutableString *q = [NSMutableString stringWithString:@"\""];
  NSUInteger i;

  for (i = 0; i < [s length]; i++)
    {
      unichar c = [s characterAtIndex:i];

      switch (c)
        {
        case '"': [q appendString:@"\\\""]; break;
        case '\\': [q appendString:@"\\\\"]; break;
        case '\n': [q appendString:@"\\n"]; break;
        case '\r': [q appendString:@"\\r"]; break;
        case '\t': [q appendString:@"\\t"]; break;
        case '\b': [q appendString:@"\\b"]; break;
        case '\f': [q appendString:@"\\f"]; break;
        default:
          if (c < 0x20 || c == 0x7F)
            [q appendFormat:@"\\u%04x", c];
          else
            [q appendString:[NSString stringWithCharacters:&c length:1]];
        }
    }
  [q appendString:@"\""];
  return q;
}

- (NSString *)keyText:(OASNode *)key flow:(BOOL)flow
{
  if ([key source] != nil && [key range].location != NSNotFound)
    return [text substringWithRange:[key range]];
  return OASPlainSafe([key text], flow) ? [key text] : OASQuoted([key text]);
}

- (BOOL)usesFlow:(OASNode *)node
{
  return [node flow] && ([node source] == nil || [[node originalEntries] count] > 0);
}

- (BOOL)keepsColumn:(OASNode *)node
{
  return [node source] != nil && ![node flow] && ![node fromAlias] && [[node originalEntries] count] > 0;
}

/* Copied as it was, it is on its own lines: a block collection read from
 * the text, not an alias. */
- (BOOL)copiesAsBlock:(OASNode *)node
{
  return [node isBlockCollection] && ![node fromAlias];
}

- (void)anchorOf:(OASNode *)node
{
  if ([node anchor] != nil)
    [out appendFormat:@" &%@", [node anchor]];
  if ([node tag] != nil && ![[node tag] hasPrefix:@"tag:yaml.org,2002:"])
    [out appendFormat:@" !<%@>", [node tag]];
}

#pragma mark YAML

/* A scalar made since it was read, after a key or a dash, at column. */
- (void)yamlScalar:(OASNode *)node column:(NSUInteger)column
{
  NSString *s = [node text];

  [self anchorOf:node];
  if ([node scalarType] != OASScalarString)
    {
      [out appendFormat:@" %@", s];
      return;
    }
  if ([s rangeOfString:@"\n"].location != NSNotFound && [s rangeOfString:@"\r"].location == NSNotFound)
    {
      NSString *chomp = [s hasSuffix:@"\n"] ? ([s hasSuffix:@"\n\n"] ? @"+" : @"") : @"-";
      NSString *body = [s hasSuffix:@"\n"] ? [s substringToIndex:[s length] - 1] : s;
      BOOL leadingSpace = [body hasPrefix:@" "];

      [out appendFormat:@" |%@%@", leadingSpace ? [NSString stringWithFormat:@"%lu", (unsigned long)unit] : @"", chomp];
      for (NSString *line in [body componentsSeparatedByString:@"\n"])
        {
          [out appendString:newline];
          if ([line length] > 0)
            {
              [self spaces:column + unit];
              [out appendString:line];
            }
        }
      [out appendString:newline];
      return;
    }
  [out appendFormat:@" %@", [self yamlScalarText:node flow:NO]];
}

/* A string as its style asks, where that can say it. */
- (NSString *)yamlScalarText:(OASNode *)node flow:(BOOL)flow
{
  NSString *s = [node text];

  if ([node scalarType] != OASScalarString)
    return s;
  if ([node style] == OASScalarSingleQuoted && [s rangeOfString:@"\n"].location == NSNotFound
      && [s rangeOfCharacterFromSet:[NSCharacterSet controlCharacterSet]].location == NSNotFound)
    return [NSString stringWithFormat:@"'%@'", [s stringByReplacingOccurrencesOfString:@"'" withString:@"''"]];
  if ([node style] == OASScalarDoubleQuoted)
    return OASQuoted(s);
  return OASPlainSafe(s, flow) ? s : OASQuoted(s);
}

- (void)yamlFlow:(OASNode *)node
{
  BOOL mapping = [node kind] == OASNodeMapping;
  NSUInteger i = 0;

  if ([node isCopyableInPass:pass])
    {
      [self copyRange:[node range]];
      return;
    }
  if ([node kind] == OASNodeScalar)
    {
      [out appendString:[self yamlScalarText:node flow:YES]];
      return;
    }
  [out appendString:mapping ? @"{" : @"["];
  if ([node padded])
    [out appendString:@" "];
  for (OASNodeEntry *entry in [node entries])
    {
      if (i++ > 0)
        [out appendString:@", "];
      if (mapping)
        [out appendFormat:@"%@: ", [self keyText:[entry key] flow:YES]];
      [self yamlFlow:[entry value]];
    }
  if ([node padded])
    [out appendString:@" "];
  [out appendString:mapping ? @"}" : @"]"];
}

- (void)yamlBlock:(OASNode *)node column:(NSUInteger)column inlineFirst:(BOOL)inlineFirst
{
  BOOL mapping = [node kind] == OASNodeMapping;
  NSUInteger i = 0;

  for (OASNodeEntry *entry in [node entries])
    {
      BOOL first = i++ == 0;

      if ([entry range].location != NSNotFound && [node isOriginalEntry:entry]
          && [[entry value] isCleanInPass:pass] && column == [node column])
        {
          if ([self startsLine:[entry range]])
            [self endLine];
          else if (!first || !inlineFirst)
            {
              [self endLine];
              [self spaces:column];
            }
          [self copyRange:[entry range]];
          continue;
        }
      if ([entry comments].location != NSNotFound)
        {
          [self endLine];
          [self copyRange:[entry comments]];
        }
      if (!first || !inlineFirst)
        {
          [self endLine];
          [self spaces:column];
        }
      if (mapping)
        {
          [out appendFormat:@"%@:", [self keyText:[entry key] flow:NO]];
          [self yamlAfterKey:[entry value] column:column comment:[entry lineComment]];
        }
      else
        {
          [out appendString:@"-"];
          [self yamlAfterDash:[entry value] column:column];
        }
    }
  [self endLine];
}

- (void)yamlAfterKey:(OASNode *)value column:(NSUInteger)column comment:(NSRange)comment
{
  if ([value isCopyableInPass:pass])
    {
      if ([self copiesAsBlock:value])
        {
          [self anchorOf:value];
          [out appendString:newline];
          if ([value leadingRange].location != NSNotFound)
            [self copyRange:[value leadingRange]];
          if (![self startsLine:[value range]])
            [self spaces:[value column]];
          [self copyRange:[value range]];
        }
      else if ([value range].length > 0)
        {
          [out appendString:@" "];
          [self copyRange:[value range]];
          [self lineComment:comment];
        }
      [self endLine];
      return;
    }
  if ([value kind] == OASNodeScalar)
    {
      [self yamlScalar:value column:column];
      if (![self atLineStart])
        [self lineComment:comment];
      [self endLine];
      return;
    }
  if ([[value entries] count] == 0 || [self usesFlow:value])
    {
      [self anchorOf:value];
      [out appendString:@" "];
      [self yamlFlow:value];
      [self lineComment:comment];
      [self endLine];
      return;
    }
  [self anchorOf:value];
  [out appendString:newline];
  if ([value leadingRange].location != NSNotFound)
    [self copyRange:[value leadingRange]];
  [self yamlBlock:value column:[self keepsColumn:value] ? [value column] : column + unit inlineFirst:NO];
}

- (void)yamlAfterDash:(OASNode *)value column:(NSUInteger)column
{
  if ([value isCopyableInPass:pass])
    {
      if ([self copiesAsBlock:value] && [self startsLine:[value range]])
        [out appendString:newline];
      else if ([self copiesAsBlock:value])
        [self spaces:[value column] > column + 1 ? [value column] - column - 1 : 1];
      else if ([value range].length > 0)
        [out appendString:@" "];
      [self copyRange:[value range]];
      [self endLine];
      return;
    }
  if ([value kind] == OASNodeScalar)
    {
      [self yamlScalar:value column:column];
      [self endLine];
      return;
    }
  if ([[value entries] count] == 0 || [self usesFlow:value])
    {
      [out appendString:@" "];
      [self yamlFlow:value];
      [self endLine];
      return;
    }
  NSUInteger inner = [self keepsColumn:value] && [value column] > column ? [value column] : column + 2;
  [self spaces:inner - column - 1];
  [self yamlBlock:value column:inner inlineFirst:YES];
}

- (void)yamlDocument:(OASNode *)root
{
  if ([root isCopyableInPass:pass])
    {
      [out appendString:text];
      return;
    }
  if ([root source] != nil && [root leadingRange].location != NSNotFound)
    [self copyRange:[root leadingRange]];
  else if ([root source] != nil && [root range].location != NSNotFound && ![root isBlockCollection])
    [self copyRange:NSMakeRange(0, [root range].location)];
  if ([root kind] != OASNodeScalar && [[root entries] count] > 0 && ![self usesFlow:root])
    {
      [self yamlBlock:root column:[self keepsColumn:root] ? [root column] : 0 inlineFirst:NO];
      return;
    }
  [self yamlFlow:root];
  if ([root source] != nil && [root range].location != NSNotFound && ![root isBlockCollection])
    [self copyRange:NSMakeRange(NSMaxRange([root range]), [text length] - NSMaxRange([root range]))];
  [self endLine];
}

#pragma mark JSON

static NSString *OASJSONString(NSString *s)
{
  NSMutableString *q = [NSMutableString stringWithString:@"\""];
  NSUInteger i;

  for (i = 0; i < [s length]; i++)
    {
      unichar c = [s characterAtIndex:i];

      switch (c)
        {
        case '"': [q appendString:@"\\\""]; break;
        case '\\': [q appendString:@"\\\\"]; break;
        case '\n': [q appendString:@"\\n"]; break;
        case '\r': [q appendString:@"\\r"]; break;
        case '\t': [q appendString:@"\\t"]; break;
        case '\b': [q appendString:@"\\b"]; break;
        case '\f': [q appendString:@"\\f"]; break;
        default:
          if (c < 0x20)
            [q appendFormat:@"\\u%04x", c];
          else
            [q appendString:[NSString stringWithCharacters:&c length:1]];
        }
    }
  [q appendString:@"\""];
  return q;
}

/* A node beginning on a line indented by indent. */
- (void)json:(OASNode *)node indent:(NSUInteger)indent
{
  BOOL mapping = [node kind] == OASNodeMapping, multiline;
  NSUInteger i = 0;

  if ([node isCopyableInPass:pass])
    {
      [self copyRange:[node range] shift:(NSInteger)indent - (NSInteger)[self lineIndentAt:[node range].location]];
      return;
    }
  if ([node kind] == OASNodeScalar)
    {
      if ([node scalarType] == OASScalarString)
        [out appendString:OASJSONString([node text])];
      else if ([node scalarType] == OASScalarNull)
        [out appendString:@"null"];
      else if ([node scalarType] == OASScalarBool)
        [out appendString:[[node plainValue] boolValue] ? @"true" : @"false"];
      else
        [out appendString:[node text]];
      return;
    }
  if ([[node entries] count] == 0)
    {
      [out appendString:mapping ? @"{}" : @"[]"];
      return;
    }
  multiline = [node source] != nil && [[node originalEntries] count] > 0 ? [node multiline] : YES;
  [out appendString:mapping ? @"{" : @"["];
  if (!multiline && [node padded])
    [out appendString:@" "];
  for (OASNodeEntry *entry in [node entries])
    {
      if (i++ > 0)
        [out appendString:@","];
      if (multiline)
        {
          [out appendString:newline];
          [self spaces:indent + unit];
        }
      else if (i > 1)
        [out appendString:@" "];
      if (mapping)
        {
          OASNode *key = [entry key];

          [out appendString:[key source] != nil && [key range].location != NSNotFound
                              ? [text substringWithRange:[key range]] : OASJSONString([key text])];
          [out appendString:@": "];
        }
      [self json:[entry value] indent:multiline ? indent + unit : indent];
    }
  if (multiline)
    {
      [out appendString:newline];
      [self spaces:indent];
    }
  else if ([node padded])
    [out appendString:@" "];
  [out appendString:mapping ? @"}" : @"]"];
}

- (void)jsonDocument:(OASNode *)root
{
  if ([root isCopyableInPass:pass])
    {
      [out appendString:text];
      return;
    }
  if ([root source] == nil || [root range].location == NSNotFound)
    {
      [self json:root indent:0];
      [out appendString:newline];
      return;
    }
  [self copyRange:NSMakeRange(0, [root range].location)];
  [self json:root indent:[self lineIndentAt:[root range].location]];
  [self copyRange:NSMakeRange(NSMaxRange([root range]), [text length] - NSMaxRange([root range]))];
}

@end

@implementation OASWriter

+ (NSString *)textOfDocument:(OASDocument *)document root:(OASNode **)root source:(OASSource *)source indent:(NSUInteger)indent
{
  OASEmitter *emitter = [[OASEmitter alloc] init];

  [OASCarrierUpdate push:document];
  *root = [document node];
  emitter->out = [NSMutableString string];
  emitter->source = source;
  emitter->text = [source text] ?: @"";
  emitter->newline = [source newline] ?: @"\n";
  emitter->unit = indent ?: 2;
  @synchronized ([OASWriter class])
    {
      emitter->pass = ++OASWriterPass;
    }
  if ([document format] == OASFormatJSON)
    [emitter jsonDocument:*root];
  else
    [emitter yamlDocument:*root];
  return emitter->out;
}

+ (NSString *)JSONTextOfValue:(id)value
{
  OASEmitter *emitter = [[OASEmitter alloc] init];

  emitter->out = [NSMutableString string];
  emitter->text = @"";
  emitter->newline = @"\n";
  emitter->unit = 2;
  @synchronized ([OASWriter class])
    {
      emitter->pass = ++OASWriterPass;
    }
  [emitter jsonDocument:[OASNode nodeWithValue:value]];
  return emitter->out;
}

@end
