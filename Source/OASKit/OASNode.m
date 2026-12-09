#import "OASNode.h"
#import "OASMap.h"

@implementation OASSource
{
  NSString *_text;
  NSString *_newline;
  NSUInteger *_lineStarts;
  NSUInteger _lineCount;
}

- (instancetype)initWithText:(NSString *)text
{
  if ((self = [super init]) != nil)
    {
      NSUInteger length = [text length], capacity = 64, i;
      unichar *chars = malloc(sizeof(unichar) * (length + 1));

      _text = [text copy];
      [text getCharacters:chars range:NSMakeRange(0, length)];
      _lineStarts = malloc(sizeof(NSUInteger) * capacity);
      _lineStarts[_lineCount++] = 0;
      _newline = @"\n";
      for (i = 0; i < length; i++)
        {
          if (chars[i] != '\n')
            continue;
          if (_lineCount == 1 && i > 0 && chars[i - 1] == '\r')
            _newline = @"\r\n";
          if (_lineCount == capacity)
            {
              capacity *= 2;
              _lineStarts = realloc(_lineStarts, sizeof(NSUInteger) * capacity);
            }
          _lineStarts[_lineCount++] = i + 1;
        }
      free(chars);
    }
  return self;
}

- (void)dealloc
{
  free(_lineStarts);
}

- (NSString *)text
{
  return _text;
}

- (NSString *)newline
{
  return _newline;
}

/* The 0-based line the index is on. */
- (NSUInteger)lineIndexOfIndex:(NSUInteger)index
{
  NSUInteger low = 0, high = _lineCount;

  while (high - low > 1)
    {
      NSUInteger mid = (low + high) / 2;

      if (_lineStarts[mid] <= index)
        low = mid;
      else
        high = mid;
    }
  return low;
}

- (NSUInteger)lineOfIndex:(NSUInteger)index
{
  return [self lineIndexOfIndex:index] + 1;
}

- (NSUInteger)columnOfIndex:(NSUInteger)index
{
  return [self indentOfIndex:index] + 1;
}

- (NSUInteger)indentOfIndex:(NSUInteger)index
{
  return index - _lineStarts[[self lineIndexOfIndex:index]];
}

- (NSUInteger)lineStartOfIndex:(NSUInteger)index
{
  return _lineStarts[[self lineIndexOfIndex:index]];
}

- (NSUInteger)nextLineStartOfIndex:(NSUInteger)index
{
  NSUInteger line = [self lineIndexOfIndex:index];

  return line + 1 < _lineCount ? _lineStarts[line + 1] : [_text length];
}

@end

@implementation OASNodeEntry

+ (instancetype)entryWithKey:(OASNode *)key value:(OASNode *)value
{
  OASNodeEntry *entry = [[self alloc] init];

  entry->_key = key;
  entry->_value = value;
  entry->_range = NSMakeRange(NSNotFound, 0);
  entry->_comments = NSMakeRange(NSNotFound, 0);
  entry->_lineComment = NSMakeRange(NSNotFound, 0);
  return entry;
}

- (NSString *)keyText
{
  return _key == nil ? nil : [_key text];
}

@end

@implementation OASNode
{
  NSUInteger _cleanPass;
  BOOL _clean;
}

- (instancetype)initWithNodeKind:(OASNodeKind)kind
{
  if ((self = [super init]) != nil)
    {
      _kind = kind;
      _range = NSMakeRange(NSNotFound, 0);
      _start = NSNotFound;
      _leadingRange = NSMakeRange(NSNotFound, 0);
      _text = @"";
      _entries = @[];
      _originalEntries = @[];
    }
  return self;
}

+ (instancetype)scalarWithText:(NSString *)text type:(OASScalarType)type
{
  OASNode *node = [[self alloc] initWithNodeKind:OASNodeScalar];

  node->_text = [text copy];
  node->_scalarType = type;
  return node;
}

+ (instancetype)mapping
{
  return [[self alloc] initWithNodeKind:OASNodeMapping];
}

+ (instancetype)sequence
{
  return [[self alloc] initWithNodeKind:OASNodeSequence];
}

BOOL OASNumberIsBool(id number)
{
  if (![number isKindOfClass:[NSNumber class]])
    return NO;
  return number == [NSNumber numberWithBool:YES] || number == [NSNumber numberWithBool:NO]
    || strcmp([number objCType], "B") == 0;
}

+ (instancetype)nodeWithValue:(id)value
{
  if (value == nil || value == [NSNull null])
    return [self scalarWithText:@"null" type:OASScalarNull];
  if ([value isKindOfClass:[NSString class]])
    return [self scalarWithText:value type:OASScalarString];
  if ([value isKindOfClass:[NSNumber class]])
    {
      const char *type = [value objCType];

      if (OASNumberIsBool(value))
        return [self scalarWithText:[value boolValue] ? @"true" : @"false" type:OASScalarBool];
      if (strchr("fd", type[0]) != NULL)
        {
          double d = [value doubleValue];

          if (d == floor(d) && fabs(d) < 1e15)
            return [self scalarWithText:[NSString stringWithFormat:@"%.1f", d] type:OASScalarFloat];
          return [self scalarWithText:[NSString stringWithFormat:@"%.17g", d] type:OASScalarFloat];
        }
      return [self scalarWithText:[value stringValue] type:OASScalarInteger];
    }
  if ([value isKindOfClass:[OASMap class]] || [value isKindOfClass:[NSDictionary class]])
    {
      OASNode *node = [self mapping];
      NSMutableArray *entries = [NSMutableArray array];
      NSArray *keys = [value isKindOfClass:[OASMap class]] ? [value keys]
        : [[value allKeys] sortedArrayUsingSelector:@selector(compare:)];

      for (NSString *key in keys)
        [entries addObject:[OASNodeEntry entryWithKey:[self scalarWithText:key type:OASScalarString]
                                                value:[self nodeWithValue:[value objectForKey:key]]]];
      node.entries = entries;
      return node;
    }
  if ([value isKindOfClass:[NSArray class]])
    {
      OASNode *node = [self sequence];
      NSMutableArray *entries = [NSMutableArray array];

      for (id item in value)
        [entries addObject:[OASNodeEntry entryWithKey:nil value:[self nodeWithValue:item]]];
      node.entries = entries;
      return node;
    }
  return [self scalarWithText:[value description] type:OASScalarString];
}

- (NSUInteger)position
{
  return _start != NSNotFound ? _start : _range.location;
}

- (void)keepAsOriginal
{
  _originalEntries = [_entries copy];
}

- (OASNodeEntry *)entryForKey:(NSString *)key
{
  for (OASNodeEntry *entry in _entries)
    if ([[entry keyText] isEqualToString:key])
      return entry;
  return nil;
}

- (OASNode *)nodeForKey:(NSString *)key
{
  return [[self entryForKey:key] value];
}

- (OASNodeEntry *)originalEntryForKey:(NSString *)key
{
  for (OASNodeEntry *entry in _originalEntries)
    if ([[entry keyText] isEqualToString:key])
      return entry;
  return nil;
}

- (BOOL)isOriginalEntry:(OASNodeEntry *)entry
{
  return [_originalEntries indexOfObjectIdenticalTo:entry] != NSNotFound;
}

static long long OASIntegerValue(NSString *text)
{
  NSString *digits = text;
  int base = 10;
  BOOL negative = NO;

  if ([digits hasPrefix:@"-"] || [digits hasPrefix:@"+"])
    {
      negative = [digits hasPrefix:@"-"];
      digits = [digits substringFromIndex:1];
    }
  if ([digits hasPrefix:@"0x"] || [digits hasPrefix:@"0o"])
    {
      base = [digits hasPrefix:@"0x"] ? 16 : 8;
      digits = [digits substringFromIndex:2];
    }
  long long value = strtoll([digits UTF8String], NULL, base);
  return negative ? -value : value;
}

- (id)plainValue
{
  switch (_kind)
    {
    case OASNodeScalar:
      switch (_scalarType)
        {
        case OASScalarNull:
          return [NSNull null];
        case OASScalarBool:
          return [[_text lowercaseString] isEqualToString:@"true"] ? @YES : @NO;
        case OASScalarInteger:
          return @(OASIntegerValue(_text));
        case OASScalarFloat:
          {
            NSString *lower = [_text lowercaseString];

            if ([lower hasSuffix:@".inf"])
              return @([lower hasPrefix:@"-"] ? -INFINITY : INFINITY);
            if ([lower isEqualToString:@".nan"])
              return @(NAN);
            return @([_text doubleValue]);
          }
        case OASScalarString:
          return _text;
        }
    case OASNodeMapping:
      {
        NSMutableArray *keys = [NSMutableArray array], *values = [NSMutableArray array];

        for (OASNodeEntry *entry in _entries)
          {
            [keys addObject:[entry keyText] ?: @""];
            [values addObject:[[entry value] plainValue]];
          }
        return [OASMap mapWithObjects:values forKeys:keys];
      }
    case OASNodeSequence:
      {
        NSMutableArray *values = [NSMutableArray array];

        for (OASNodeEntry *entry in _entries)
          [values addObject:[[entry value] plainValue]];
        return values;
      }
    }
  return [NSNull null];
}

- (BOOL)isBlockCollection
{
  return _kind != OASNodeScalar && !_flow && [_entries count] > 0;
}

- (BOOL)isBlockScalar
{
  return _kind == OASNodeScalar && (_style == OASScalarLiteral || _style == OASScalarFolded);
}

- (BOOL)isCleanInPass:(NSUInteger)pass
{
  if (_cleanPass == pass)
    return _clean;
  _cleanPass = pass;
  _clean = NO;
  if (_source == nil && !_fromAlias)
    return NO;
  if (_kind != OASNodeScalar)
    {
      NSUInteger i, count = [_entries count];

      if (count != [_originalEntries count])
        return NO;
      for (i = 0; i < count; i++)
        {
          OASNodeEntry *entry = [_entries objectAtIndex:i];

          if (entry != [_originalEntries objectAtIndex:i] || ![[entry value] isCleanInPass:pass])
            return NO;
        }
    }
  _clean = YES;
  return YES;
}

- (BOOL)isCopyableInPass:(NSUInteger)pass
{
  return _source != nil && _range.location != NSNotFound && [self isCleanInPass:pass];
}

- (OASNode *)deepCopyFromAlias
{
  OASNode *copy = [[OASNode alloc] initWithNodeKind:_kind];
  NSMutableArray *entries = [NSMutableArray array];

  copy->_text = _text;
  copy->_scalarType = _scalarType;
  copy->_style = _style;
  copy->_flow = _flow;
  copy->_multiline = _multiline;
  copy->_tag = _tag;
  copy->_fromAlias = YES;
  if (_kind == OASNodeScalar && _source != nil && _range.location != NSNotFound && ![self isBlockScalar]
      && [[[_source text] substringWithRange:_range] rangeOfString:@"\n"].location == NSNotFound)
    {
      copy->_source = _source;
      copy->_range = _range;
    }
  for (OASNodeEntry *entry in _entries)
    [entries addObject:[OASNodeEntry entryWithKey:[[entry key] deepCopyFromAlias] value:[[entry value] deepCopyFromAlias]]];
  copy->_entries = entries;
  copy->_originalEntries = [entries copy];
  return copy;
}

@end
