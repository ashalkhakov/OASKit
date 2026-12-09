#import "OASGenerator.h"
#import "OASCalling.h"

typedef NS_ENUM(NSInteger, OASGenKind) {
  OASGenString,
  OASGenNumber,
  OASGenBool,
  OASGenDate,
  OASGenBase64,
  OASGenBinary,
  OASGenArray,
  OASGenMap,
  OASGenObject,
  OASGenClass,
  OASGenAny
};

/* What a schema is in Objective-C. */
@interface OASGenType : NSObject
@property (nonatomic) OASGenKind kind;
@property (nonatomic, strong) OASGenType *item;
@property (nonatomic, copy) NSString *model;
@property (nonatomic) BOOL nullable;
+ (instancetype)kind:(OASGenKind)kind;
@end

@implementation OASGenType

+ (instancetype)kind:(OASGenKind)kind
{
  OASGenType *type = [[self alloc] init];

  [type setKind:kind];
  return type;
}

/* The type of a variable of it, with a trailing space or star. */
- (NSString *)declaration
{
  switch (_kind)
    {
    case OASGenString: return @"NSString *";
    case OASGenNumber:
    case OASGenBool: return @"NSNumber *";
    case OASGenDate: return @"NSDate *";
    case OASGenBase64:
    case OASGenBinary: return @"NSData *";
    case OASGenArray: return [NSString stringWithFormat:@"NSArray<%@> *", [[_item declaration] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]]];
    case OASGenMap: return [NSString stringWithFormat:@"NSDictionary<NSString *, %@> *", [[_item declaration] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]]];
    case OASGenObject: return @"NSDictionary<NSString *, id> *";
    case OASGenClass: return [NSString stringWithFormat:@"%@ *", _model];
    case OASGenAny: return @"id ";
    }
  return @"id ";
}

- (BOOL)isObjectPointer
{
  return _kind != OASGenAny;
}

/* An expression reading value (an id) at where (an NSString *), setting
 * error (an NSError **); depth names the variables of nested blocks. */
- (NSString *)decode:(NSString *)value where:(NSString *)where error:(NSString *)error depth:(NSUInteger)depth
{
  NSString *v = [NSString stringWithFormat:@"value%lu", (unsigned long)depth];
  NSString *w = [NSString stringWithFormat:@"where%lu", (unsigned long)depth];
  NSString *e = [NSString stringWithFormat:@"error%lu", (unsigned long)depth];

  switch (_kind)
    {
    case OASGenString: return [NSString stringWithFormat:@"OASJSONString(%@, %@, %@)", value, where, error];
    case OASGenNumber: return [NSString stringWithFormat:@"OASJSONNumber(%@, %@, %@)", value, where, error];
    case OASGenBool: return [NSString stringWithFormat:@"OASJSONBool(%@, %@, %@)", value, where, error];
    case OASGenDate: return [NSString stringWithFormat:@"OASJSONDate(%@, %@, %@)", value, where, error];
    case OASGenBase64:
    case OASGenBinary: return [NSString stringWithFormat:@"OASJSONBase64(%@, %@, %@)", value, where, error];
    case OASGenObject: return [NSString stringWithFormat:@"OASJSONObject(%@, %@, %@)", value, where, error];
    case OASGenClass: return [NSString stringWithFormat:@"[%@ fromJSON:%@ where:%@ error:%@]", _model, value, where, error];
    case OASGenAny: return value;
    case OASGenArray:
    case OASGenMap:
      return [NSString stringWithFormat:@"%@(%@, %@, %@, ^id(id %@, NSString *%@, NSError **%@) { return %@; })",
                       _kind == OASGenArray ? @"OASJSONArray" : @"OASJSONMap", value, where, error, v, w, e,
                       [_item decode:v where:w error:e depth:depth + 1]];
    }
  return value;
}

/* An expression writing value as JSON. */
- (NSString *)encode:(NSString *)value depth:(NSUInteger)depth
{
  NSString *v = [NSString stringWithFormat:@"value%lu", (unsigned long)depth];

  switch (_kind)
    {
    case OASGenDate: return [NSString stringWithFormat:@"OASJSONDateText(%@)", value];
    case OASGenBase64: return [NSString stringWithFormat:@"OASJSONBase64Text(%@)", value];
    case OASGenClass: return [NSString stringWithFormat:@"[%@ JSONObject]", value];
    case OASGenArray:
      return [_item needsEncoding] ? [NSString stringWithFormat:@"OASJSONMapArray(%@, ^id(id %@) { return %@; })", value, v, [_item encode:v depth:depth + 1]] : value;
    case OASGenMap:
      return [_item needsEncoding] ? [NSString stringWithFormat:@"OASJSONMapValues(%@, ^id(id %@) { return %@; })", value, v, [_item encode:v depth:depth + 1]] : value;
    default:
      return value;
    }
}

- (BOOL)needsEncoding
{
  return _kind == OASGenDate || _kind == OASGenBase64 || _kind == OASGenClass
    || ((_kind == OASGenArray || _kind == OASGenMap) && [_item needsEncoding]);
}

@end

/* A property of a model. */
@interface OASGenProperty : NSObject
@property (nonatomic, copy) NSString *key;
@property (nonatomic, copy) NSString *name;
@property (nonatomic, strong) OASGenType *type;
@property (nonatomic) BOOL required;
@property (nonatomic, copy) NSString *about;
@end

@implementation OASGenProperty
@end

/* A model class: a schema of an object. */
@interface OASGenModel : NSObject
@property (nonatomic, copy) NSString *className;
@property (nonatomic, copy) NSString *superclassName;
@property (nonatomic, copy) NSString *about;
@property (nonatomic, strong) NSMutableArray<OASGenProperty *> *properties;
@property (nonatomic, strong) OASGenType *additional;
@end

@implementation OASGenModel
@end

/* A parameter of an operation's method. */
@interface OASGenParameter : NSObject
@property (nonatomic, strong) OASParameter *parameter;
@property (nonatomic, copy) NSString *name;
@property (nonatomic, strong) OASGenType *type;
@property (nonatomic) BOOL required;
@property (nonatomic) OASParameterLocation location;
@property (nonatomic) OASParameterStyle style;
@property (nonatomic) BOOL explode;
@property (nonatomic) BOOL asJSON;
@end

@implementation OASGenParameter
@end

static NSString *const OASReserved =
  @" id description class hash copy self super superclass init new alloc retain release autorelease dealloc "
  @"isEqual zone version auto break case char const continue default do double else enum extern float for goto if "
  @"inline int long register restrict return short signed sizeof static struct switch typedef union unsigned void "
  @"volatile while bool BOOL YES NO nil Nil NULL in out inout bycopy byref oneway additionalProperties JSONObject ";

/* The generated methods' own variables, which a parameter's name would hide. */
static NSString *const OASMethodVariables = @" action body completion error failure json request response result target ";

@implementation OASGenerator
{
  OASDocument *_document;
  NSMutableArray *_problems;
  NSMutableDictionary<NSString *, OASGenModel *> *_models;
  NSMutableArray<NSString *> *_modelOrder;
  NSMutableDictionary<NSString *, OASGenType *> *_components;
  NSMutableSet *_resolving;
  NSMutableString *_methodsHeader, *_methodsBody;
  BOOL _usesJSONText;
}

- (instancetype)initWithDocument:(OASDocument *)document name:(NSString *)name prefix:(NSString *)prefix
{
  if ((self = [super init]) != nil)
    {
      _document = document;
      _name = [name copy];
      _prefix = [prefix copy] ?: @"";
      _clientClassName = [NSString stringWithFormat:@"%@%@Client", _prefix, [[self class] typeNameOf:name]];
      _problems = [NSMutableArray array];
    }
  return self;
}

- (instancetype)init
{
  [self doesNotRecognizeSelector:_cmd];
  return [self initWithDocument:[OASDocument documentWithTitle:@"" version:@"" format:OASFormatYAML] name:@"API" prefix:@""];
}

- (NSArray *)problems
{
  return [_problems copy];
}

- (void)problem:(OASObject *)object format:(NSString *)format, ...
{
  va_list args;
  NSString *message;

  va_start(args, format);
  message = [[NSString alloc] initWithFormat:format arguments:args];
  va_end(args);
  [_problems addObject:[OASProblem problemWithMessage:message severity:OASProblemError object:object ?: _document]];
}

#pragma mark Names

+ (NSString *)typeNameOf:(NSString *)text
{
  NSMutableString *name = [NSMutableString string];
  NSCharacterSet *letters = [NSCharacterSet alphanumericCharacterSet];
  BOOL start = YES;
  NSUInteger i;

  for (i = 0; i < [text length]; i++)
    {
      unichar c = [text characterAtIndex:i];

      if (c < 128 && [letters characterIsMember:c])
        {
          NSString *one = [NSString stringWithCharacters:&c length:1];

          [name appendString:start ? [one uppercaseString] : one];
          start = NO;
        }
      else
        start = YES;
    }
  if ([name length] > 0 && [[NSCharacterSet decimalDigitCharacterSet] characterIsMember:[name characterAtIndex:0]])
    [name insertString:@"N" atIndex:0];
  return name;
}

static NSString *OASMemberName(NSString *text)
{
  NSString *type = [OASGenerator typeNameOf:text];
  NSString *name;

  if ([type length] == 0)
    return nil;
  name = [[[type substringToIndex:1] lowercaseString] stringByAppendingString:[type substringFromIndex:1]];
  if ([name isEqualToString:@"id"])
    return @"identifier";
  if ([name isEqualToString:@"description"])
    return @"descriptionText";
  if ([OASReserved rangeOfString:[NSString stringWithFormat:@" %@ ", name]].location != NSNotFound)
    return [name stringByAppendingString:@"Value"];
  return name;
}

static NSString *OASCapitalized(NSString *name)
{
  return [name length] ? [[[name substringToIndex:1] uppercaseString] stringByAppendingString:[name substringFromIndex:1]] : name;
}

static NSString *OASLiteral(NSString *text)
{
  NSMutableString *literal = [NSMutableString stringWithString:@"@\""];
  NSUInteger i;

  for (i = 0; i < [text length]; i++)
    {
      unichar c = [text characterAtIndex:i];

      if (c == '"' || c == '\\')
        [literal appendFormat:@"\\%C", c];
      else if (c == '\n')
        [literal appendString:@"\\n"];
      else if (c == '\r')
        [literal appendString:@"\\r"];
      else if (c == '\t')
        [literal appendString:@"\\t"];
      else if (c < 0x20)
        [literal appendFormat:@"\\x%02x", c];
      else
        [literal appendFormat:@"%C", c];
    }
  [literal appendString:@"\""];
  return literal;
}

static NSString *OASComment(NSString *text, NSString *indent)
{
  NSMutableString *comment = [NSMutableString string];
  NSArray *lines = [[[text stringByReplacingOccurrencesOfString:@"*/" withString:@"* /"]
                       stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]]
                      componentsSeparatedByString:@"\n"];
  NSUInteger i;

  if ([text length] == 0)
    return @"";
  for (i = 0; i < [lines count]; i++)
    [comment appendFormat:@"%@%@ %@\n", indent, i == 0 ? @"/*" : @" *", lines[i]];
  [comment replaceCharactersInRange:NSMakeRange([comment length] - 1, 1) withString:@" */\n"];
  return comment;
}

#pragma mark Types

- (NSString *)uniqueModelName:(NSString *)base
{
  NSString *name = [_prefix stringByAppendingString:base];
  NSUInteger n = 2;

  while ([_models objectForKey:name] != nil || [name isEqualToString:_clientClassName])
    name = [NSString stringWithFormat:@"%@%@%lu", _prefix, base, (unsigned long)n++];
  return name;
}

static NSArray *OASTypesOf(OASSchema *schema)
{
  id type = [schema type];

  if ([type isKindOfClass:[NSString class]])
    return @[ type ];
  if ([type isKindOfClass:[NSArray class]])
    return type;
  return @[];
}

- (BOOL)isObjectLike:(OASSchema *)schema
{
  OASSchema *resolved = [_document resolve:schema];

  return [[[resolved properties] keys] count] > 0 || [[resolved allOf] count] > 0;
}

- (OASGenType *)modelOf:(OASSchema *)schema named:(NSString *)base component:(NSString *)component
{
  OASGenModel *model = [[OASGenModel alloc] init];
  OASGenType *type = [OASGenType kind:OASGenClass];
  NSMutableArray *parts = [NSMutableArray arrayWithObject:schema];
  NSMutableSet *required = [NSMutableSet set];
  NSMutableArray *sources = [NSMutableArray array];
  NSMutableSet *names = [NSMutableSet set];
  NSUInteger i;

  [model setClassName:[self uniqueModelName:base]];
  [model setAbout:[schema title] ?: [schema descriptionText]];
  [model setProperties:[NSMutableArray array]];
  [type setModel:[model className]];
  if (component != nil)
    [_components setObject:type forKey:component];
  [_models setObject:model forKey:[model className]];
  [_modelOrder addObject:[model className]];
  for (i = 0; i < [[schema allOf] count]; i++)
    {
      OASSchema *part = [schema allOf][i];
      NSString *parent = [self componentNameOf:[part ref]];

      if (i == 0 && parent != nil && [self isObjectLike:[_document resolve:part]])
        {
          OASGenType *superType = [self componentType:parent at:part];

          if ([superType kind] == OASGenClass && ![[superType model] isEqualToString:[model className]])
            {
              [model setSuperclassName:[superType model]];
              continue;
            }
        }
      [parts addObject:part];
    }
  while ([parts count] > 0)
    {
      OASSchema *part = [_document resolve:[parts firstObject]];

      [parts removeObjectAtIndex:0];
      if (part == nil)
        continue;
      if (part != schema)
        [parts addObjectsFromArray:[part allOf] ?: @[]];
      [required addObjectsFromArray:[part requiredProperties] ?: @[]];
      [sources addObject:part];
      if ([part additionalProperties] != nil && [[part additionalProperties] booleanSchema] == nil)
        [model setAdditional:[self typeOf:[part additionalProperties] named:[base stringByAppendingString:@"Value"]]];
    }
  for (OASSchema *source in sources)
    for (NSString *key in [[source properties] keys])
      {
        OASGenProperty *property = [[OASGenProperty alloc] init];
        OASSchema *value = [[source properties] objectForKey:key];
        NSString *name = OASMemberName(key);

        if (name == nil)
          {
            [self problem:value format:@"the property %@ makes no Objective-C name", key];
            continue;
          }
        if ([names containsObject:key])
          continue;
        [names addObject:key];
        while ([[[model properties] valueForKey:@"name"] containsObject:name])
          name = [name stringByAppendingString:@"_"];
        [property setKey:key];
        [property setName:name];
        [property setRequired:[required containsObject:key]];
        [property setAbout:[[_document resolve:value] descriptionText]];
        [property setType:[self typeOf:value named:[base stringByAppendingString:[OASGenerator typeNameOf:key]]]];
        [[model properties] addObject:property];
      }
  return type;
}

- (NSString *)componentNameOf:(NSString *)reference
{
  NSString *prefix = @"#/components/schemas/";

  if (![reference hasPrefix:prefix] || [[reference substringFromIndex:[prefix length]] rangeOfString:@"/"].location != NSNotFound)
    return nil;
  return [[[reference substringFromIndex:[prefix length]] stringByReplacingOccurrencesOfString:@"~1" withString:@"/"]
           stringByReplacingOccurrencesOfString:@"~0" withString:@"~"];
}

- (OASGenType *)componentType:(NSString *)name at:(OASObject *)place
{
  OASGenType *type = [_components objectForKey:name];
  OASSchema *schema = [_document schemaNamed:name];

  if (type != nil)
    return type;
  if (schema == nil)
    {
      [self problem:place format:@"#/components/schemas/%@ is not in the description", name];
      return [OASGenType kind:OASGenAny];
    }
  if ([_resolving containsObject:name])
    {
      [self problem:place format:@"the schema %@ refers to itself without an object between", name];
      return [OASGenType kind:OASGenAny];
    }
  [_resolving addObject:name];
  if ([self isObjectLike:schema] && [schema ref] == nil && [[schema booleanSchema] boolValue] == NO)
    type = [self modelOf:schema named:[OASGenerator typeNameOf:name] component:name];
  else
    {
      type = [self typeOf:schema named:[OASGenerator typeNameOf:name]];
      [_components setObject:type forKey:name];
    }
  [_resolving removeObject:name];
  return type;
}

- (OASGenType *)typeOf:(OASSchema *)schema named:(NSString *)base
{
  NSMutableArray *types;
  OASGenType *type;
  NSString *format;
  BOOL nullable;

  if (schema == nil || [schema booleanSchema] != nil)
    return [OASGenType kind:OASGenAny];
  if ([schema ref] != nil)
    {
      NSString *component = [self componentNameOf:[schema ref]];
      OASSchema *target;

      if (component != nil)
        return [self componentType:component at:schema];
      if (![[schema ref] hasPrefix:@"#"])
        {
          [self problem:schema format:@"%@ is in another file: oas-gen reads one description", [schema ref]];
          return [OASGenType kind:OASGenAny];
        }
      target = [_document resolve:schema];
      if (![target isKindOfClass:[OASSchema class]])
        {
          [self problem:schema format:@"%@ is not a schema in the description", [schema ref]];
          return [OASGenType kind:OASGenAny];
        }
      return [self typeOf:target named:base];
    }
  types = [OASTypesOf(schema) mutableCopy];
  nullable = [types containsObject:@"null"] || [[schema allowsNull] boolValue];
  [types removeObject:@"null"];
  if ([[schema allOf] count] > 0 || [[[schema properties] keys] count] > 0)
    type = [self modelOf:schema named:base component:nil];
  else if ([[schema oneOf] count] > 0 || [[schema anyOf] count] > 0)
    {
      NSMutableArray *alternatives = [NSMutableArray array];

      for (OASSchema *each in [[schema oneOf] ?: @[] arrayByAddingObjectsFromArray:[schema anyOf] ?: @[]])
        {
          OASSchema *resolved = [_document resolve:each];

          if ([OASTypesOf(resolved) isEqual:@[ @"null" ]])
            nullable = YES;
          else
            [alternatives addObject:each];
        }
      type = [alternatives count] == 1 ? [self typeOf:alternatives[0] named:base] : [OASGenType kind:OASGenAny];
    }
  else if ([types count] != 1)
    type = [OASGenType kind:[types count] == 0 && [schema additionalProperties] != nil ? OASGenObject : OASGenAny];
  else
    {
      NSString *only = types[0];

      format = [schema format];
      if ([only isEqualToString:@"string"])
        {
          if ([format isEqualToString:@"date-time"])
            type = [OASGenType kind:OASGenDate];
          else if ([format isEqualToString:@"byte"] || [[schema contentEncoding] isEqualToString:@"base64"])
            type = [OASGenType kind:OASGenBase64];
          else if ([format isEqualToString:@"binary"])
            type = [OASGenType kind:OASGenBinary];
          else
            type = [OASGenType kind:OASGenString];
        }
      else if ([only isEqualToString:@"integer"] || [only isEqualToString:@"number"])
        type = [OASGenType kind:OASGenNumber];
      else if ([only isEqualToString:@"boolean"])
        type = [OASGenType kind:OASGenBool];
      else if ([only isEqualToString:@"array"])
        {
          type = [OASGenType kind:OASGenArray];
          [type setItem:[schema items] ? [self typeOf:[schema items] named:[base stringByAppendingString:@"Item"]]
                                       : [OASGenType kind:OASGenAny]];
        }
      else if ([only isEqualToString:@"object"])
        {
          OASSchema *additional = [schema additionalProperties];

          if (additional != nil && [additional booleanSchema] == nil)
            {
              type = [OASGenType kind:OASGenMap];
              [type setItem:[self typeOf:additional named:[base stringByAppendingString:@"Value"]]];
            }
          else
            type = [OASGenType kind:OASGenObject];
        }
      else
        type = [OASGenType kind:OASGenAny];
    }
  if (nullable && [type kind] != OASGenAny)
    {
      OASGenType *copy = [OASGenType kind:[type kind]];

      [copy setItem:[type item]];
      [copy setModel:[type model]];
      [copy setNullable:YES];
      type = copy;
    }
  return type;
}

#pragma mark Models

- (void)writeModel:(OASGenModel *)model header:(NSMutableString *)header body:(NSMutableString *)body
{
  [header appendString:OASComment([model about], @"")];
  [header appendFormat:@"@interface %@ : %@%@\n", [model className], [model superclassName] ?: @"NSObject",
                       [model superclassName] ? @"" : @" <NSCopying>"];
  for (OASGenProperty *property in [model properties])
    {
      OASGenType *type = [property type];

      [header appendString:OASComment([property about], @"")];
      [header appendFormat:@"@property (nonatomic, %@, nullable) %@%@;%@\n", [type kind] == OASGenAny ? @"strong" : @"copy",
                           [type declaration], [property name],
                           [property required] ? @"  /* required */" : @""];
    }
  if ([model additional] != nil)
    [header appendFormat:@"/* The other properties. */\n@property (nonatomic, copy, nullable) NSDictionary<NSString *, %@> *additionalProperties;\n",
                         [[[model additional] declaration] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]]];
  if ([model superclassName] == nil)
    [header appendString:@"/* Nil, and why, for JSON that is not one. */\n"
                         @"+ (nullable instancetype)fromJSON:(id)json error:(NSError **)error;\n"
                         @"+ (nullable instancetype)fromJSON:(id)json where:(NSString *)where error:(NSError **)error;\n"
                         @"- (NSDictionary<NSString *, id> *)JSONObject;\n"];
  [header appendString:@"@end\n\n"];

  [body appendFormat:@"@implementation %@\n\n", [model className]];
  if ([model superclassName] == nil)
    [body appendString:@"+ (instancetype)fromJSON:(id)json error:(NSError **)error\n{\n"
                       @"  return [self fromJSON:json where:NSStringFromClass(self) error:error];\n}\n\n"];
  [body appendString:@"+ (instancetype)fromJSON:(id)json where:(NSString *)where error:(NSError **)error\n{\n"];
  [body appendString:@"  NSDictionary *object = OASJSONObject(json, where, error);\n"];
  [body appendFormat:@"  %@ *made;\n  id value;\n\n", [model className]];
  [body appendString:@"  if (object == nil)\n    return nil;\n"];
  if ([model superclassName] != nil)
    [body appendString:@"  made = (id)[super fromJSON:object where:where error:error];\n  if (made == nil)\n    return nil;\n"];
  else
    [body appendString:@"  made = [[self alloc] init];\n"];
  for (OASGenProperty *property in [model properties])
    {
      NSString *where = [NSString stringWithFormat:@"[where stringByAppendingString:%@]", OASLiteral([@"." stringByAppendingString:[property key]])];

      [body appendFormat:@"  value = [object objectForKey:%@];\n", OASLiteral([property key])];
      NSString *decode = [[property type] decode:@"value" where:where error:@"error" depth:1];

      if ([property required])
        [body appendFormat:@"  if (value == nil%@)\n    {\n      if (error != NULL)\n        *error = OASJSONMissing(%@);\n      return nil;\n    }\n",
                           [[property type] nullable] ? @"" : @" || value == [NSNull null]", where];
      if ([property required] && ![[property type] nullable])
        [body appendFormat:@"  made->_%@ = %@;\n  if (made->_%@ == nil)\n    return nil;\n", [property name], decode, [property name]];
      else
        [body appendFormat:@"  if (value != nil && value != [NSNull null])\n    {\n      made->_%@ = %@;\n      if (made->_%@ == nil)\n        return nil;\n    }\n",
                           [property name], decode, [property name]];
    }
  if ([model additional] != nil)
    {
      NSMutableArray *keys = [NSMutableArray array];
      OASGenModel *each;

      for (each = model; each != nil; each = [each superclassName] ? [_models objectForKey:[each superclassName]] : nil)
        [keys addObjectsFromArray:[[each properties] valueForKey:@"key"]];
      [body appendFormat:@"  {\n    NSMutableDictionary *other = [NSMutableDictionary dictionary];\n    NSArray *known = @[ %@ ];\n\n",
                         [self literals:keys]];
      [body appendFormat:@"    for (NSString *key in object)\n      if (![known containsObject:key])\n        {\n"
                         @"          id read = %@;\n\n          if (read == nil)\n            return nil;\n"
                         @"          [other setObject:read forKey:key];\n        }\n    made->_additionalProperties = other;\n  }\n",
                         [[model additional] decode:@"[object objectForKey:key]" where:@"[where stringByAppendingFormat:@\".%@\", key]" error:@"error" depth:1]];
    }
  [body appendString:@"  return made;\n}\n\n"];
  [body appendString:@"- (NSDictionary *)JSONObject\n{\n"];
  [body appendString:[model superclassName] ? @"  NSMutableDictionary *json = [[super JSONObject] mutableCopy];\n\n"
                                            : @"  NSMutableDictionary *json = [NSMutableDictionary dictionary];\n\n"];
  if ([model additional] != nil)
    [body appendFormat:@"  for (NSString *key in _additionalProperties)\n    [json setObject:%@ forKey:key];\n",
                       [[model additional] encode:@"[_additionalProperties objectForKey:key]" depth:1]];
  for (OASGenProperty *property in [model properties])
    [body appendFormat:@"  if (_%@ != nil)\n    [json setObject:%@ forKey:%@];\n", [property name],
                       [[property type] encode:[@"_" stringByAppendingString:[property name]] depth:1], OASLiteral([property key])];
  [body appendString:@"  return json;\n}\n\n"];
  [body appendFormat:@"- (id)copyWithZone:(NSZone *)zone\n{\n  %@ *copy = %@;\n\n", [model className],
                     [model superclassName] ? @"[super copyWithZone:zone]" : @"[[[self class] allocWithZone:zone] init]"];
  for (OASGenProperty *property in [model properties])
    [body appendFormat:@"  copy->_%@ = _%@;\n", [property name], [property name]];
  if ([model additional] != nil)
    [body appendString:@"  copy->_additionalProperties = _additionalProperties;\n"];
  [body appendString:@"  return copy;\n}\n\n"];
  if ([model superclassName] != nil)
    {
      [body appendString:@"@end\n\n"];
      return;
    }
  [body appendString:@"- (BOOL)isEqual:(id)other\n{\n  return [other isKindOfClass:[self class]] && [[self JSONObject] isEqual:[other JSONObject]];\n}\n\n"];
  [body appendString:@"- (NSUInteger)hash\n{\n  return [[self JSONObject] hash];\n}\n\n"];
  [body appendString:@"- (NSString *)description\n{\n  return [NSString stringWithFormat:@\"<%@ %@>\", NSStringFromClass([self class]), [self JSONObject]];\n}\n\n"];
  [body appendString:@"@end\n\n"];
}

- (NSString *)literals:(NSArray *)texts
{
  NSMutableArray *literals = [NSMutableArray array];

  for (NSString *text in texts)
    [literals addObject:OASLiteral(text)];
  return [literals componentsJoinedByString:@", "];
}

#pragma mark Security

- (NSString *)schemeExpression:(OASSecurityScheme *)scheme named:(NSString *)name
{
  OASAuthScheme *runtime = [scheme authScheme];
  NSMutableArray *flows = [NSMutableArray array];
  static NSString *const places[] = { @"OASParameterInPath", @"OASParameterInQuery", @"OASParameterInHeader", @"OASParameterInCookie" };

  if (runtime == nil)
    {
      [self problem:scheme format:@"the security scheme %@ is of no type a client can sign in with", name];
      return nil;
    }
  switch ([runtime type])
    {
    case OASAuthSchemeAPIKey:
      return [NSString stringWithFormat:@"[OASAuthScheme APIKeyNamed:%@ in:%@]", OASLiteral([runtime name]), places[[runtime location]]];
    case OASAuthSchemeHTTP:
      return [NSString stringWithFormat:@"[OASAuthScheme HTTPWithScheme:%@ bearerFormat:%@]", OASLiteral([runtime scheme]),
                       [runtime bearerFormat] ? OASLiteral([runtime bearerFormat]) : @"nil"];
    case OASAuthSchemeOpenIDConnect:
      return [NSString stringWithFormat:@"[OASAuthScheme openIDConnectWithURL:[NSURL URLWithString:%@]]",
                       OASLiteral([[runtime openIDConnectURL] absoluteString])];
    case OASAuthSchemeMutualTLS:
      return @"[OASAuthScheme mutualTLS]";
    case OASAuthSchemeOAuth2:
      for (NSString *flowName in [[[runtime flows] allKeys] sortedArrayUsingSelector:@selector(compare:)])
        {
          OASAuthFlow *flow = [[runtime flows] objectForKey:flowName];
          NSMutableArray *scopes = [NSMutableArray array];

          for (NSString *scope in [[[flow scopes] allKeys] sortedArrayUsingSelector:@selector(compare:)])
            [scopes addObject:[NSString stringWithFormat:@"%@ : %@", OASLiteral(scope), OASLiteral([[flow scopes] objectForKey:scope])]];
          [flows addObject:[NSString stringWithFormat:@"%@ : [OASAuthFlow flowWithAuthorizationURL:%@ tokenURL:%@ refreshURL:%@ scopes:@{ %@ }]",
                                     OASLiteral(flowName),
                                     [flow authorizationURL] ? [NSString stringWithFormat:@"[NSURL URLWithString:%@]", OASLiteral([[flow authorizationURL] absoluteString])] : @"nil",
                                     [flow tokenURL] ? [NSString stringWithFormat:@"[NSURL URLWithString:%@]", OASLiteral([[flow tokenURL] absoluteString])] : @"nil",
                                     [flow refreshURL] ? [NSString stringWithFormat:@"[NSURL URLWithString:%@]", OASLiteral([[flow refreshURL] absoluteString])] : @"nil",
                                     [scopes componentsJoinedByString:@", "]]];
        }
      return [NSString stringWithFormat:@"[OASAuthScheme OAuth2WithFlows:@{ %@ }]", [flows componentsJoinedByString:@",\n      "]];
    }
  return nil;
}

- (NSString *)securityLiteral:(NSArray *)security
{
  NSMutableArray *requirements = [NSMutableArray array];

  for (NSDictionary *requirement in security)
    {
      NSMutableArray *entries = [NSMutableArray array];

      for (NSString *name in [[requirement allKeys] sortedArrayUsingSelector:@selector(compare:)])
        {
          id scopes = [requirement objectForKey:name];

          [entries addObject:[NSString stringWithFormat:@"%@ : %@", OASLiteral(name),
                                       [scopes isKindOfClass:[NSArray class]] && [scopes count] > 0
                                         ? [NSString stringWithFormat:@"@[ %@ ]", [self literals:scopes]] : @"@[]"]];
        }
      [requirements addObject:[NSString stringWithFormat:@"@{ %@ }", [entries componentsJoinedByString:@", "]]];
    }
  return [requirements count] ? [NSString stringWithFormat:@"@[ %@ ]", [requirements componentsJoinedByString:@", "]] : @"@[]";
}

#pragma mark Operations

static NSString *OASStyleName(OASParameterStyle style)
{
  static NSString *const names[] = { @"OASParameterStyleDefault", @"OASParameterStyleMatrix", @"OASParameterStyleLabel",
                                     @"OASParameterStyleForm", @"OASParameterStyleSimple", @"OASParameterStyleSpaceDelimited",
                                     @"OASParameterStylePipeDelimited", @"OASParameterStyleDeepObject" };

  return names[style];
}

static NSString *OASMediaTypeOf(NSString *type)
{
  return [[[[type componentsSeparatedByString:@";"] firstObject] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]] lowercaseString];
}

static BOOL OASIsJSONType(NSString *type)
{
  NSString *bare = OASMediaTypeOf(type);

  return [bare isEqualToString:@"application/json"] || [bare hasSuffix:@"+json"];
}

/* The content's media type the generated code uses: JSON first, then a
 * form, then the first. */
static NSString *OASChosenMediaType(OASMap *content)
{
  for (NSString *type in [content keys])
    if (OASIsJSONType(type))
      return type;
  for (NSString *type in [content keys])
    if ([OASMediaTypeOf(type) isEqualToString:@"application/x-www-form-urlencoded"]
        || [OASMediaTypeOf(type) isEqualToString:@"multipart/form-data"])
      return type;
  return [[content keys] firstObject];
}

- (NSString *)methodNameOf:(OASOperation *)operation
{
  NSString *name = [operation operationId] ? OASMemberName([operation operationId]) : nil;

  if (name == nil)
    name = OASMemberName([NSString stringWithFormat:@"%@ %@", [operation method], [[operation path] stringByReplacingOccurrencesOfString:@"{" withString:@"by "]]);
  return name;
}

/* The selector's parts and the parameters' declarations: "WithLimit:(…)limit tag:(…)tag". */
- (NSString *)signatureOf:(NSArray *)parameters body:(OASGenParameter *)body last:(NSString *)last lastType:(NSString *)lastType
{
  NSMutableString *signature = [NSMutableString string];
  NSArray *all = body ? [parameters arrayByAddingObject:body] : parameters;
  NSUInteger i;

  for (i = 0; i < [all count]; i++)
    {
      OASGenParameter *parameter = all[i];

      [signature appendFormat:@"%@%@:(%@%@)%@", i == 0 ? @"With" : @" ", i == 0 ? OASCapitalized([parameter name]) : [parameter name],
                              [parameter required] ? @"" : @"nullable ",
                              [[[parameter type] declaration] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]],
                              [parameter name]];
    }
  [signature appendFormat:@"%@%@:(%@)%@", [all count] ? @" " : @"With", [all count] ? last : OASCapitalized(last), lastType, last];
  return signature;
}

- (NSString *)argumentsOf:(NSArray *)parameters body:(OASGenParameter *)body last:(NSString *)last value:(NSString *)value
{
  NSMutableString *arguments = [NSMutableString string];
  NSArray *all = body ? [parameters arrayByAddingObject:body] : parameters;
  NSUInteger i;

  for (i = 0; i < [all count]; i++)
    [arguments appendFormat:@"%@%@:%@", i == 0 ? @"With" : @" ", i == 0 ? OASCapitalized([all[i] name]) : [all[i] name], [all[i] name]];
  [arguments appendFormat:@"%@%@:%@", [all count] ? @" " : @"With", [all count] ? last : OASCapitalized(last), value];
  return arguments;
}

- (void)writeOperation:(OASOperation *)operation names:(NSMutableSet *)methodNames
{
  NSString *method = [self methodNameOf:operation];
  NSString *base = OASCapitalized(method ?: @"");
  NSMutableArray *parameters = [NSMutableArray array];
  NSMutableSet *used = [NSMutableSet setWithObjects:@"action", @"completion", @"error", @"target", nil];
  OASGenParameter *body = nil;
  NSString *bodyType = nil, *responseType = nil, *resultDeclaration, *decode, *requestSignature, *summary, *completionType, *targetSignature;
  OASRequestBody *requestBody = [operation requestBody] ? [_document resolve:[operation requestBody]] : nil;
  OASGenType *result = nil;
  NSMutableString *build = [NSMutableString string];

  if (method == nil || [methodNames containsObject:method])
    {
      [self problem:operation format:@"the operation %@ makes no method name of its own", [operation operationId] ?: [operation path]];
      return;
    }
  [methodNames addObject:method];
  for (OASParameter *parameter in [operation effectiveParameters])
    {
      OASGenParameter *generated = [[OASGenParameter alloc] init];
      NSString *name = OASMemberName([parameter name] ?: @"");
      OASParameterLocation location = OASParameterInQuery;
      OASParameterStyle style = OASParameterStyleDefault;
      OASSchema *schema = [parameter schema];

      if (name == nil || !OASParameterLocationNamed([parameter location], &location) || !OASParameterStyleNamed([parameter style], &style)
          || !OASParameterStyleFits(style, location))
        {
          [self problem:parameter format:@"the parameter %@ has no place and style a request can carry", [parameter name]];
          continue;
        }
      if ([parameter content] != nil)
        {
          NSString *type = [[[parameter content] keys] firstObject];

          if (!OASIsJSONType(type))
            {
              [self problem:parameter format:@"the parameter %@ is %@: oas-gen sends parameters' content as JSON only", [parameter name], type];
              continue;
            }
          schema = [[[parameter content] objectForKey:type] schema];
          [generated setAsJSON:YES];
          _usesJSONText = YES;
        }
      if ([OASMethodVariables rangeOfString:[NSString stringWithFormat:@" %@ ", name]].location != NSNotFound)
        name = [name stringByAppendingString:@"Value"];
      while ([used containsObject:name])
        name = [name stringByAppendingString:@"_"];
      [used addObject:name];
      [generated setParameter:parameter];
      [generated setName:name];
      [generated setLocation:location];
      [generated setStyle:style];
      [generated setExplode:[parameter explode] ? [[parameter explode] boolValue]
                                                 : (style == OASParameterStyleDefault ? (location == OASParameterInQuery || location == OASParameterInCookie)
                                                                                      : style == OASParameterStyleForm)];
      [generated setRequired:[[parameter required] boolValue] || location == OASParameterInPath];
      [generated setType:[self typeOf:schema named:[base stringByAppendingString:[OASGenerator typeNameOf:[parameter name]]]]];
      [parameters addObject:generated];
    }
  if (requestBody != nil && [[requestBody content] count] > 0)
    {
      NSString *type = OASChosenMediaType([requestBody content]);
      OASMediaType *media = [[requestBody content] objectForKey:type];
      NSString *bare = OASMediaTypeOf(type);

      body = [[OASGenParameter alloc] init];
      [body setName:@"body"];
      [body setRequired:[[requestBody required] boolValue]];
      bodyType = type;
      if ([media encoding] != nil && [[[media encoding] keys] count] > 0)
        [self problem:media format:@"oas-gen does not send a body's per-part encoding (%@)", [[[media encoding] keys] componentsJoinedByString:@", "]];
      if (OASIsJSONType(type) || [bare isEqualToString:@"application/x-www-form-urlencoded"] || [bare isEqualToString:@"multipart/form-data"])
        [body setType:[self typeOf:[media schema] named:[base stringByAppendingString:@"Body"]]];
      else
        [body setType:[OASGenType kind:OASGenBinary]];
    }
  for (NSString *status in [[[operation responses] keys] sortedArrayUsingSelector:@selector(compare:)])
    if ([status hasPrefix:@"2"])
      {
        OASResponse *response = [_document resolve:[[operation responses] objectForKey:status]];

        if ([[[response content] keys] count] > 0)
          {
            NSString *type = OASChosenMediaType([response content]);

            responseType = type;
            result = OASIsJSONType(type)
              ? [self typeOf:[[[response content] objectForKey:type] schema] named:[base stringByAppendingString:@"Response"]]
              : [OASGenType kind:OASGenBinary];
          }
        break;
      }
  resultDeclaration = result ? [[result declaration] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]] : @"OASHTTPResponse *";
  if (result == nil)
    decode = @"nil";
  else if (responseType != nil && !OASIsJSONType(responseType))
    decode = @"^id(OASHTTPResponse *response, NSError **error) {\n    return [response data];\n  }";
  else
    decode = [NSString stringWithFormat:@"^id(OASHTTPResponse *response, NSError **error) {\n    id json = [response JSONWithError:error];\n\n"
                                        @"    return json ? %@ : nil;\n  }", [result decode:@"json" where:@"@\"the response\"" error:@"error" depth:1]];

  summary = [operation summary] ?: [operation descriptionText];
  completionType = [NSString stringWithFormat:@"void (^)(%@%@result, OASHTTPResponse *_Nullable response, NSError *_Nullable error)",
                             resultDeclaration, [resultDeclaration hasSuffix:@"*"] ? @"_Nullable " : @" _Nullable "];
  requestSignature = [self signatureOf:parameters body:body last:@"error" lastType:@"NSError **"];
  targetSignature = [[self signatureOf:parameters body:body last:@"target" lastType:@"id"] stringByAppendingString:@" action:(SEL)action"];
  [_methodsHeader appendString:OASComment([NSString stringWithFormat:@"%@ %@%@", [[operation method] uppercaseString], [operation path],
                                                    summary ? [@": " stringByAppendingString:summary] : @""], @"")];
  [_methodsHeader appendFormat:@"- (void)%@%@;\n", method,
                               [self signatureOf:parameters body:body last:@"completion" lastType:completionType]];
  [_methodsHeader appendFormat:@"- (void)%@%@;\n", method, targetSignature];
  [_methodsHeader appendFormat:@"- (nullable %@)%@%@;\n", resultDeclaration, method, requestSignature];
  [_methodsHeader appendFormat:@"- (nullable OASRequest *)%@Request%@;\n\n", method, requestSignature];

  [build appendFormat:@"- (OASRequest *)%@Request%@\n{\n", method, requestSignature];
  [build appendFormat:@"  OASRequest *request = [OASRequest requestWithMethod:%@ path:%@];\n\n",
                      OASLiteral([[operation method] uppercaseString]), OASLiteral([operation path])];
  [build appendFormat:@"  [request setOperationId:%@];\n", OASLiteral([operation operationId] ?: method)];
  [build appendFormat:@"  [request setSecurity:%@];\n", [self securityLiteral:[operation effectiveSecurity]]];
  for (OASGenParameter *parameter in parameters)
    {
      NSString *value = [[parameter type] encode:[parameter name] depth:1];
      NSString *call;

      if ([parameter asJSON])
        value = [NSString stringWithFormat:@"OASJSONText(%@)", value];
      switch ([parameter location])
        {
        case OASParameterInPath:
          call = [NSString stringWithFormat:@"[request setValue:%@ forPathParameter:%@ style:%@ explode:%@ error:error]", value,
                           OASLiteral([[parameter parameter] name]), OASStyleName([parameter style]), [parameter explode] ? @"YES" : @"NO"];
          break;
        case OASParameterInQuery:
          call = [NSString stringWithFormat:@"[request addValue:%@ forQueryParameter:%@ style:%@ explode:%@ allowReserved:%@ error:error]", value,
                           OASLiteral([[parameter parameter] name]), OASStyleName([parameter style]), [parameter explode] ? @"YES" : @"NO",
                           [[[parameter parameter] allowReserved] boolValue] ? @"YES" : @"NO"];
          break;
        case OASParameterInHeader:
          call = [NSString stringWithFormat:@"[request setValue:%@ forHeader:%@ explode:%@ error:error]", value,
                           OASLiteral([[parameter parameter] name]), [parameter explode] ? @"YES" : @"NO"];
          break;
        default:
          call = [NSString stringWithFormat:@"[request addValue:%@ forCookie:%@ explode:%@ error:error]", value,
                           OASLiteral([[parameter parameter] name]), [parameter explode] ? @"YES" : @"NO"];
          break;
        }
      [build appendFormat:@"  if (%@ != nil && !%@)\n    return nil;\n", [parameter name], call];
    }
  if (body != nil)
    {
      NSString *bare = OASMediaTypeOf(bodyType);
      NSString *value = [[body type] encode:@"body" depth:1];

      if (OASIsJSONType(bodyType))
        [build appendFormat:@"  if (body != nil)\n    {\n      if (![request setJSONBody:%@ error:error])\n        return nil;\n"
                            @"      [request setContentType:%@];\n    }\n", value, OASLiteral(bodyType)];
      else if ([bare isEqualToString:@"application/x-www-form-urlencoded"])
        [build appendFormat:@"  if (body != nil)\n    [request setFormBody:%@];\n", value];
      else if ([bare isEqualToString:@"multipart/form-data"])
        [build appendFormat:@"  if (body != nil)\n    {\n      NSArray *parts = [OASBodyPart partsWithFields:%@ error:error];\n\n"
                            @"      if (parts == nil)\n        return nil;\n      [request setMultipartBody:parts];\n    }\n", value];
      else
        [build appendFormat:@"  if (body != nil)\n    {\n      [request setBody:body];\n      [request setContentType:%@];\n    }\n", OASLiteral(bodyType)];
    }
  [build appendString:@"  return request;\n}\n\n"];

  [build appendFormat:@"- (%@)%@%@\n{\n", resultDeclaration, method, requestSignature];
  [build appendFormat:@"  OASRequest *request = [self %@Request%@];\n\n", method, [self argumentsOf:parameters body:body last:@"error" value:@"error"]];
  [build appendFormat:@"  if (request == nil)\n    return nil;\n  return [_client send:request decode:%@ response:NULL error:error];\n}\n\n", decode];

  [build appendFormat:@"- (void)%@%@\n{\n", method,
                      [self signatureOf:parameters body:body last:@"completion" lastType:completionType]];
  [build appendFormat:@"  NSError *error = nil;\n  OASRequest *request = [self %@Request%@];\n\n", method,
                      [self argumentsOf:parameters body:body last:@"error" value:@"&error"]];
  [build appendString:@"  if (request == nil)\n    {\n      dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{\n"
                      @"        completion(nil, nil, error);\n      });\n      return;\n    }\n"];
  [build appendFormat:@"  [_client send:request decode:%@ done:^(id result, OASHTTPResponse *response, NSError *failure) {\n"
                      @"    completion(result, response, failure);\n  }];\n}\n\n", decode];

  [build appendFormat:@"- (void)%@%@\n{\n", method, targetSignature];
  [build appendFormat:@"  NSError *error = nil;\n  OASRequest *request = [self %@Request%@];\n\n", method,
                      [self argumentsOf:parameters body:body last:@"error" value:@"&error"]];
  [build appendFormat:@"  if (request == nil)\n    {\n      [_client sendResult:nil error:error toTarget:target action:action];\n      return;\n    }\n"
                      @"  [_client send:request decode:%@ target:target action:action];\n}\n\n", decode];
  [_methodsBody appendString:build];
}

#pragma mark The files

- (BOOL)generate
{
  NSMutableString *header = [NSMutableString string], *body = [NSMutableString string];
  NSMutableString *modelsHeader = [NSMutableString string], *modelsBody = [NSMutableString string];
  NSMutableSet *methodNames = [NSMutableSet set];
  NSMutableArray *schemes = [NSMutableArray array], *servers = [NSMutableArray array];
  NSMutableArray *written = [NSMutableArray array];
  OASMap *components = [[_document components] schemas];

  [_problems removeAllObjects];
  _models = [NSMutableDictionary dictionary];
  _modelOrder = [NSMutableArray array];
  _components = [NSMutableDictionary dictionary];
  _resolving = [NSMutableSet set];
  _methodsHeader = [NSMutableString string];
  _methodsBody = [NSMutableString string];
  _usesJSONText = NO;
  if ([[self class] typeNameOf:_name].length == 0)
    [self problem:nil format:@"%@ makes no class name", _name];
  for (NSString *name in [components keys])
    [self componentType:name at:[components objectForKey:name]];
  for (OASOperation *operation in [_document operations])
    [self writeOperation:operation names:methodNames];
  for (NSString *name in [[[_document components] securitySchemes] keys])
    {
      NSString *expression = [self schemeExpression:[[[_document components] securitySchemes] objectForKey:name] named:name];

      if (expression != nil)
        [schemes addObject:[NSString stringWithFormat:@"%@ : %@", OASLiteral(name), expression]];
    }
  for (OASServer *server in [_document servers])
    {
      NSURL *URL = [server URLWithVariables:nil];

      if (URL != nil)
        [servers addObject:[NSString stringWithFormat:@"[NSURL URLWithString:%@]", OASLiteral([URL absoluteString])]];
    }
  while ([written count] < [_modelOrder count])
    {
      NSUInteger before = [written count];

      for (NSString *name in _modelOrder)
        {
          OASGenModel *model = [_models objectForKey:name];

          if ([written containsObject:name] || ([model superclassName] != nil && ![written containsObject:[model superclassName]]))
            continue;
          [self writeModel:model header:modelsHeader body:modelsBody];
          [written addObject:name];
        }
      if ([written count] == before)
        {
          NSMutableArray *rest = [_modelOrder mutableCopy];

          [rest removeObjectsInArray:written];
          [self problem:nil format:@"the schemas of %@ extend each other in a circle", [rest componentsJoinedByString:@", "]];
          break;
        }
    }
  if ([_problems count] > 0)
    {
      _header = nil;
      _implementation = nil;
      return NO;
    }

  [header appendFormat:@"/* A client of %@ %@, made by oas-gen from its description on every build. */\n\n",
                       [[_document info] title] ?: _name, [[_document info] version] ?: @""];
  [header appendString:@"#import <Foundation/Foundation.h>\n#import <OASRuntime/OASRuntime.h>\n\nNS_ASSUME_NONNULL_BEGIN\n\n"];
  for (NSString *name in _modelOrder)
    [header appendFormat:@"@class %@;\n", name];
  if ([_modelOrder count] > 0)
    [header appendString:@"\n"];
  [header appendString:modelsHeader];
  [header appendString:OASComment([[_document info] descriptionText], @"")];
  [header appendFormat:@"@interface %@ : NSObject\n", _clientClassName];
  [header appendString:@"/* The description's servers, their variables at their defaults. */\n+ (NSArray<NSURL *> *)serverURLs;\n"];
  [header appendString:@"/* Its security schemes, by name. */\n+ (NSDictionary<NSString *, OASAuthScheme *> *)authSchemes;\n"];
  [header appendString:@"/* A service at baseURL (nil: the first server), with the schemes. */\n"
                       @"+ (OASService *)serviceWithBaseURL:(nullable NSURL *)baseURL;\n"];
  [header appendString:@"- (instancetype)initWithService:(OASService *)service NS_DESIGNATED_INITIALIZER;\n"
                       @"- (instancetype)initWithBaseURL:(nullable NSURL *)baseURL;\n"
                       @"- (instancetype)init NS_UNAVAILABLE;\n"
                       @"@property (nonatomic, readonly) OASService *service;\n"
                       @"@property (nonatomic, readonly) OASClient *client;\n\n"];
  [header appendString:_methodsHeader];
  [header appendString:@"@end\n\nNS_ASSUME_NONNULL_END\n"];

  [body appendFormat:@"/* A client of %@ %@, made by oas-gen from its description on every build. */\n\n",
                     [[_document info] title] ?: _name, [[_document info] version] ?: @""];
  [body appendFormat:@"#import \"%@.h\"\n\n", _name];
  if (_usesJSONText)
    [body appendString:@"/* A parameter's value as JSON text. */\nstatic NSString *OASJSONText(id value)\n{\n"
                       @"  NSData *data = [NSJSONSerialization dataWithJSONObject:@[ value ] options:0 error:NULL];\n\n"
                       @"  return data ? [[NSString alloc] initWithData:[data subdataWithRange:NSMakeRange(1, [data length] - 2)] encoding:NSUTF8StringEncoding] : @\"\";\n}\n\n"];
  [body appendString:modelsBody];
  [body appendFormat:@"@implementation %@\n\n", _clientClassName];
  [body appendFormat:@"+ (NSArray *)serverURLs\n{\n  return @[ %@ ];\n}\n\n", [servers componentsJoinedByString:@", "]];
  [body appendFormat:@"+ (NSDictionary *)authSchemes\n{\n  return @{ %@ };\n}\n\n", [schemes componentsJoinedByString:@",\n    "]];
  [body appendString:@"+ (OASService *)serviceWithBaseURL:(NSURL *)baseURL\n{\n"
                     @"  OASService *service = [[OASService alloc] initWithBaseURL:baseURL ?: [[self serverURLs] firstObject] ?: [NSURL URLWithString:@\"/\"]];\n\n"
                     @"  [service setSchemes:[self authSchemes]];\n  return service;\n}\n\n"];
  [body appendString:@"- (instancetype)initWithService:(OASService *)service\n{\n"
                     @"  if ((self = [super init]) != nil)\n    {\n      _service = service;\n"
                     @"      _client = [[OASClient alloc] initWithService:service];\n    }\n  return self;\n}\n\n"];
  [body appendString:@"- (instancetype)initWithBaseURL:(NSURL *)baseURL\n{\n  return [self initWithService:[[self class] serviceWithBaseURL:baseURL]];\n}\n\n"];
  [body appendString:@"- (instancetype)init\n{\n  [self doesNotRecognizeSelector:_cmd];\n  return [self initWithBaseURL:nil];\n}\n\n"];
  [body appendString:_methodsBody];
  [body appendString:@"@end\n"];
  _header = [header copy];
  _implementation = [body copy];
  return YES;
}

@end
