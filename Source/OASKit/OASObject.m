#import "OASObject+Private.h"
#import "OASDocument.h"
#import "OASProblem.h"
#import "OASModel.h"

@implementation OASField

+ (instancetype)fieldWithKey:(NSString *)key name:(NSString *)name kind:(OASFieldKind)kind objectClass:(Class)objectClass
{
  OASField *field = [[self alloc] init];

  field->_key = [key copy];
  field->_name = [name copy];
  field->_kind = kind;
  field->_objectClass = objectClass;
  return field;
}

- (BOOL)holdsObjects
{
  return _kind >= OASFieldObject;
}

- (NSString *)description
{
  return [NSString stringWithFormat:@"<OASField %@ (%@)>", _key, _name];
}

@end

@implementation OASObject
{
  __weak OASDocument *_document;
  __weak OASObject *_owner;
}

static NSMapTable *OASFieldsByClass;

+ (NSArray *)declaredFields
{
  return @[];
}

+ (NSArray *)fields
{
  NSArray *fields;

  @synchronized ([OASObject class])
    {
      if (OASFieldsByClass == nil)
        OASFieldsByClass = [NSMapTable strongToStrongObjectsMapTable];
      fields = [OASFieldsByClass objectForKey:self];
      if (fields == nil)
        {
          fields = [[self declaredFields] copy];
          [OASFieldsByClass setObject:fields forKey:self];
        }
    }
  return fields;
}

+ (OASField *)fieldNamed:(NSString *)name
{
  for (OASField *field in [self fields])
    if ([[field name] isEqualToString:name])
      return field;
  return nil;
}

+ (OASField *)fieldForKey:(NSString *)key
{
  for (OASField *field in [self fields])
    if ([[field key] isEqualToString:key])
      return field;
  return nil;
}

+ (instancetype)newInDocument:(OASDocument *)document
{
  return [[self alloc] initWithDocument:document];
}

- (instancetype)initWithDocument:(OASDocument *)document
{
  if ((self = [super init]) != nil)
    {
      _document = document;
      _changed = YES;
    }
  return self;
}

- (OASDocument *)document
{
  return _document;
}

- (OASObject *)owner
{
  return _owner;
}

- (void)setOwner:(OASObject *)owner
{
  _owner = owner;
}

+ (NSArray *)objectsInValue:(id)value field:(OASField *)field
{
  if (value == nil || ![field holdsObjects])
    return @[];
  switch ([field kind])
    {
    case OASFieldObject:
      return @[ value ];
    case OASFieldList:
      return value;
    default:
      return [(OASMap *)value objects];
    }
}

- (NSArray *)children
{
  NSMutableArray *children = [NSMutableArray array];

  for (OASField *field in [[self class] fields])
    [children addObjectsFromArray:[OASObject objectsInValue:[self valueForKey:[field name]] field:field]];
  return children;
}

- (id)valueForField:(NSString *)name
{
  NSAssert([[self class] fieldNamed:name] != nil, @"%@ has no field %@", [self class], name);
  return [self valueForKey:name];
}

- (void)setValue:(id)value forField:(NSString *)name
{
  OASField *field = [[self class] fieldNamed:name];
  OASJournal *journal = [_document journal];

  NSAssert(field != nil, @"%@ has no field %@", [self class], name);
  if ([journal isRecording])
    [journal willChange:self];
  [self setValue:value forKey:name];
  for (OASObject *child in [OASObject objectsInValue:value field:field])
    [child setOwner:self];
  if ([_unreadKeys containsObject:[field key]])
    {
      NSMutableSet *unread = [_unreadKeys mutableCopy];

      [unread removeObject:[field key]];
      _unreadKeys = unread;
    }
  _changed = YES;
}

- (NSUInteger)line
{
  OASNode *node = _node;

  if ([node source] == nil || [node position] == NSNotFound)
    return 0;
  return [[node source] lineOfIndex:[node position]];
}

- (NSUInteger)column
{
  OASNode *node = _node;

  if ([node source] == nil || [node position] == NSNotFound)
    return 0;
  return [[node source] columnOfIndex:[node position]];
}

static NSString *OASPointerEscape(NSString *token)
{
  return [[token stringByReplacingOccurrencesOfString:@"~" withString:@"~0"]
           stringByReplacingOccurrencesOfString:@"/" withString:@"~1"];
}

- (OASField *)fieldInOwnerAtIndex:(NSUInteger *)index
{
  OASObject *owner = _owner;

  for (OASField *field in [[owner class] fields])
    {
      id value = [owner valueForKey:[field name]];
      NSUInteger at = NSNotFound;

      if (value == nil)
        continue;
      switch ([field kind])
        {
        case OASFieldObject:
          if (value == self)
            at = 0;
          break;
        case OASFieldList:
          at = [value indexOfObjectIdenticalTo:self];
          break;
        case OASFieldMap:
        case OASFieldExtensibleMap:
        case OASFieldEntries:
          at = [[value objects] indexOfObjectIdenticalTo:self];
          break;
        default:
          break;
        }
      if (at != NSNotFound)
        {
          if (index != NULL)
            *index = at;
          return field;
        }
    }
  return nil;
}

- (OASField *)fieldInOwner
{
  return [self fieldInOwnerAtIndex:NULL];
}

- (NSString *)keyInOwner
{
  NSUInteger at;
  OASField *field = [self fieldInOwnerAtIndex:&at];

  if (field == nil || [field kind] < OASFieldMap)
    return nil;
  return [[[_owner valueForKey:[field name]] keys] objectAtIndex:at];
}

- (NSString *)pointer
{
  OASObject *owner = _owner;
  NSString *base;
  NSUInteger at;
  OASField *field;

  if (owner == nil)
    return self == (id)_document ? @"#" : nil;
  base = [owner pointer];
  field = [self fieldInOwnerAtIndex:&at];
  if (base == nil || field == nil)
    return nil;
  switch ([field kind])
    {
    case OASFieldObject:
      return [NSString stringWithFormat:@"%@/%@", base, [field key]];
    case OASFieldList:
      return [NSString stringWithFormat:@"%@/%@/%lu", base, [field key], (unsigned long)at];
    case OASFieldEntries:
      return [NSString stringWithFormat:@"%@/%@", base, OASPointerEscape([self keyInOwner])];
    default:
      return [NSString stringWithFormat:@"%@/%@/%@", base, [field key], OASPointerEscape([self keyInOwner])];
    }
}

+ (NSString *)kindName
{
  NSString *name = NSStringFromClass(self);
  NSMutableString *kind = [NSMutableString string];
  NSUInteger i;

  if ([name hasPrefix:@"OAS"])
    name = [name substringFromIndex:3];
  for (i = 0; i < [name length]; i++)
    {
      unichar c = [name characterAtIndex:i];

      if (i > 0 && [[NSCharacterSet uppercaseLetterCharacterSet] characterIsMember:c]
          && ![[NSCharacterSet uppercaseLetterCharacterSet] characterIsMember:[name characterAtIndex:i - 1]])
        [kind appendString:@" "];
      [kind appendFormat:@"%C", c];
    }
  return kind;
}

- (NSString *)synopsis
{
  for (NSString *name in @[ @"ref", @"summary", @"title", @"type", @"descriptionText" ])
    {
      id value = [[self class] fieldNamed:name] ? [self valueForKey:name] : nil;

      if ([value isKindOfClass:[NSArray class]])
        value = [value componentsJoinedByString:@", "];
      if (![value isKindOfClass:[NSString class]] || [value length] == 0)
        continue;
      if ([name isEqualToString:@"ref"])
        return [@"\u2192 " stringByAppendingString:value];
      return [[value componentsSeparatedByString:@"\n"] firstObject];
    }
  return nil;
}

- (NSString *)label
{
  NSUInteger at;
  OASField *field = [self fieldInOwnerAtIndex:&at];

  if (field == nil)
    return self == (id)_document ? @"#" : @"";
  if ([field kind] == OASFieldList)
    {
      for (NSString *name in @[ @"name", @"url" ])
        if ([[self class] fieldNamed:name] != nil && [[self valueForKey:name] isKindOfClass:[NSString class]])
          return [self valueForKey:name];
      return [NSString stringWithFormat:@"%@ %lu", [field key], (unsigned long)at + 1];
    }
  return [self keyInOwner] ?: [field key];
}

- (NSArray *)addableFields
{
  NSMutableArray *fields = [NSMutableArray array];

  for (OASField *field in [[self class] fields])
    if ([field holdsObjects] && ([field kind] != OASFieldObject || [self valueForKey:[field name]] == nil))
      [fields addObject:field];
  return fields;
}

- (OASObject *)addObjectInField:(NSString *)name
{
  OASField *field = [[self class] fieldNamed:name];
  OASObject *object;
  id value;

  NSAssert([field holdsObjects], @"%@ holds no objects in %@", [self class], name);
  object = [[field objectClass] newInDocument:_document];
  value = [self valueForKey:name];
  switch ([field kind])
    {
    case OASFieldObject:
      value = object;
      break;
    case OASFieldList:
      value = [(value ?: @[]) arrayByAddingObject:object];
      break;
    default:
      {
        NSString *base = [[field key] isEqualToString:@"paths"] ? @"/new" : @"new";
        NSString *key = base;
        NSUInteger n = 2;

        value = value ?: [OASMap map];
        while ([value objectForKey:key] != nil)
          key = [NSString stringWithFormat:@"%@%lu", base, (unsigned long)n++];
        value = [value mapBySettingObject:object forKey:key];
      }
      break;
    }
  [self setValue:value forField:name];
  return object;
}

- (BOOL)isRemovable
{
  return [self fieldInOwner] != nil;
}

- (void)remove
{
  OASObject *owner = _owner;
  NSUInteger at;
  OASField *field = [self fieldInOwnerAtIndex:&at];
  id value;

  if (field == nil)
    return;
  value = [owner valueForKey:[field name]];
  switch ([field kind])
    {
    case OASFieldObject:
      value = nil;
      break;
    case OASFieldList:
      {
        NSMutableArray *list = [value mutableCopy];

        [list removeObjectAtIndex:at];
        value = [list count] > 0 ? [list copy] : nil;
      }
      break;
    default:
      value = [value mapByRemovingKey:[[value keys] objectAtIndex:at]];
      break;
    }
  [owner setValue:value forField:[field name]];
}

- (BOOL)renameTo:(NSString *)key
{
  OASObject *owner = _owner;
  OASField *field = [self fieldInOwner];
  NSString *oldKey = [self keyInOwner];
  OASMap *map;

  if (oldKey == nil || [key length] == 0)
    return NO;
  if ([key isEqualToString:oldKey])
    return YES;
  if ([owner isKindOfClass:[OASComponents class]])
    return [_document renameComponent:oldKey kind:[field name] to:key];
  if (owner == (id)_document && [[field name] isEqualToString:@"paths"])
    return [_document renamePath:oldKey to:key];
  map = [owner valueForKey:[field name]];
  if ([map objectForKey:key] != nil)
    return NO;
  [owner setValue:[map mapByRenamingKey:oldKey to:key] forField:[field name]];
  return YES;
}

/* Where the carrier stood, so that a key taken out and put back returns
 * to its place in the text. */
static NSString *const OASNodeStateKey = @" node";
static NSString *const OASEntriesStateKey = @" entries";

- (NSDictionary *)journalState
{
  NSMutableDictionary *state = [NSMutableDictionary dictionary];

  for (OASField *field in [[self class] fields])
    [state setObject:[self valueForKey:[field name]] ?: [NSNull null] forKey:[field name]];
  [state setObject:_node ?: [NSNull null] forKey:OASNodeStateKey];
  [state setObject:[_node entries] ?: [NSNull null] forKey:OASEntriesStateKey];
  return state;
}

- (void)restoreJournalState:(NSDictionary *)state
{
  for (OASField *field in [[self class] fields])
    {
      id value = [state objectForKey:[field name]];

      if (value == [NSNull null])
        value = nil;
      [self setValue:value forKey:[field name]];
      for (OASObject *child in [OASObject objectsInValue:value field:field])
        [child setOwner:self];
    }
  if ([state objectForKey:OASNodeStateKey] != [NSNull null])
    {
      _node = [state objectForKey:OASNodeStateKey];
      if ([state objectForKey:OASEntriesStateKey] != [NSNull null])
        [_node setEntries:[state objectForKey:OASEntriesStateKey]];
    }
  _changed = YES;
}

- (NSString *)description
{
  return [NSString stringWithFormat:@"<%@ %@>", NSStringFromClass([self class]), [self pointer] ?: @"(not in a document)"];
}

@end

@implementation OASProblem

+ (instancetype)problemWithMessage:(NSString *)message severity:(OASProblemSeverity)severity line:(NSUInteger)line column:(NSUInteger)column
{
  OASProblem *problem = [[self alloc] init];

  problem->_message = [message copy];
  problem->_severity = severity;
  problem->_line = line;
  problem->_column = column;
  return problem;
}

+ (instancetype)problemWithMessage:(NSString *)message severity:(OASProblemSeverity)severity object:(OASObject *)object
{
  OASProblem *problem = [self problemWithMessage:message severity:severity line:[object line] column:[object column]];

  problem->_object = object;
  return problem;
}

- (NSString *)description
{
  NSString *severity = _severity == OASProblemError ? @"error" : @"warning";

  if (_line == 0)
    return [NSString stringWithFormat:@"%@: %@", severity, _message];
  return [NSString stringWithFormat:@"%lu:%lu: %@: %@", (unsigned long)_line, (unsigned long)_column, severity, _message];
}

@end
