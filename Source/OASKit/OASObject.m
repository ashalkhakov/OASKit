#import "OASObject+Private.h"
#import "OASDocument.h"
#import "OASProblem.h"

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

- (NSString *)pointer
{
  OASObject *owner = _owner;

  if (owner == nil)
    return self == (id)_document ? @"#" : nil;
  for (OASField *field in [[owner class] fields])
    {
      id value = [owner valueForKey:[field name]];
      NSString *base = [owner pointer];
      NSString *step = nil;

      if (value == nil || base == nil)
        continue;
      switch ([field kind])
        {
        case OASFieldObject:
          if (value == self)
            step = [field key];
          break;
        case OASFieldList:
          {
            NSUInteger at = [value indexOfObjectIdenticalTo:self];

            if (at != NSNotFound)
              step = [NSString stringWithFormat:@"%@/%lu", [field key], (unsigned long)at];
          }
          break;
        case OASFieldMap:
        case OASFieldExtensibleMap:
        case OASFieldEntries:
          {
            NSUInteger at = [[value objects] indexOfObjectIdenticalTo:self];

            if (at != NSNotFound)
              {
                NSString *key = OASPointerEscape([[value keys] objectAtIndex:at]);

                step = [field kind] == OASFieldEntries ? key : [NSString stringWithFormat:@"%@/%@", [field key], key];
              }
          }
          break;
        default:
          break;
        }
      if (step != nil)
        return [NSString stringWithFormat:@"%@/%@", base, step];
    }
  return nil;
}

- (NSDictionary *)journalState
{
  NSMutableDictionary *state = [NSMutableDictionary dictionary];

  for (OASField *field in [[self class] fields])
    [state setObject:[self valueForKey:[field name]] ?: [NSNull null] forKey:[field name]];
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
