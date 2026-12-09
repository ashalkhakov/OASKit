#import "OASDocument.h"
#import "OASObject+Private.h"
#import "OASParsers.h"

NSString *const OASErrorDomain = @"OASErrorDomain";

@implementation OASDocument
{
  OASSource *_source;
  NSUInteger _indent;
}

+ (NSArray *)declaredFields
{
  return @[ OAS_FIELD(@"openapi", @"openapi", OASFieldString, nil),
            OAS_FIELD(@"info", @"info", OASFieldObject, [OASInfo class]),
            OAS_FIELD(@"jsonSchemaDialect", @"jsonSchemaDialect", OASFieldString, nil),
            OAS_FIELD(@"servers", @"servers", OASFieldList, [OASServer class]),
            OAS_FIELD(@"paths", @"paths", OASFieldExtensibleMap, [OASPathItem class]),
            OAS_FIELD(@"webhooks", @"webhooks", OASFieldMap, [OASPathItem class]),
            OAS_FIELD(@"components", @"components", OASFieldObject, [OASComponents class]),
            OAS_FIELD(@"security", @"security", OASFieldValue, nil),
            OAS_FIELD(@"tags", @"tags", OASFieldList, [OASTag class]),
            OAS_FIELD(@"externalDocs", @"externalDocs", OASFieldObject, [OASExternalDocs class]) ];
}

- (instancetype)initWithDocumentFormat:(OASFormat)format
{
  if ((self = [super initWithDocument:self]) != nil)
    {
      _format = format;
      _readingProblems = @[];
      _indent = 2;
    }
  return self;
}

+ (instancetype)documentWithData:(NSData *)data error:(NSError **)error
{
  NSString *text = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
  NSUInteger i;

  if (text == nil)
    {
      if (error != NULL)
        *error = [NSError errorWithDomain:OASErrorDomain code:1
                                 userInfo:@{ NSLocalizedDescriptionKey : @"the description is not UTF-8 text" }];
      return nil;
    }
  for (i = 0; i < [text length]; i++)
    {
      unichar c = [text characterAtIndex:i];

      if (c == ' ' || c == '\t' || c == '\n' || c == '\r' || c == 0xFEFF)
        continue;
      return [self documentWithText:text format:c == '{' ? OASFormatJSON : OASFormatYAML error:error];
    }
  return [self documentWithText:text format:OASFormatYAML error:error];
}

+ (instancetype)documentWithText:(NSString *)text format:(OASFormat)format error:(NSError **)error
{
  OASSource *source = [[OASSource alloc] initWithText:text];
  NSMutableArray *problems = [NSMutableArray array];
  NSUInteger indent = 2;
  OASNode *root = format == OASFormatJSON
    ? [OASJSONParser rootOfSource:source problems:problems indent:&indent]
    : [OASYAMLParser rootOfSource:source problems:problems indent:&indent];
  OASDocument *document;

  if (root == nil)
    {
      if (error != NULL)
        *error = [NSError errorWithDomain:OASErrorDomain code:2
                                 userInfo:@{ NSLocalizedDescriptionKey : [[problems firstObject] description] ?: @"the description cannot be read",
                                             @"OASProblems" : problems }];
      return nil;
    }
  document = [[self alloc] initWithDocumentFormat:format];
  document->_source = source;
  document->_indent = indent;
  [OASReader readObject:document fromNode:root problems:problems];
  document->_readingProblems = [problems copy];
  return document;
}

+ (instancetype)documentWithTitle:(NSString *)title version:(NSString *)version format:(OASFormat)format
{
  OASDocument *document = [[self alloc] initWithDocumentFormat:format];
  OASInfo *info = [OASInfo newInDocument:document];

  [info setValue:title forField:@"title"];
  [info setValue:version forField:@"version"];
  [document setValue:@"3.1.0" forField:@"openapi"];
  [document setValue:info forField:@"info"];
  [document setValue:[OASMap map] forField:@"paths"];
  return document;
}

- (NSString *)text
{
  OASNode *root = nil;

  return [OASWriter textOfDocument:self root:&root source:_source indent:_indent];
}

- (NSData *)data
{
  return [[self text] dataUsingEncoding:NSUTF8StringEncoding];
}

- (BOOL)isVersion30
{
  return [[self openapi] hasPrefix:@"3.0"];
}

- (void)journalDidRestore:(NSArray *)elements
{
  for (OASObject *element in elements)
    [element setChanged:YES];
}

#pragma mark Finding

- (NSArray *)operations
{
  NSMutableArray *operations = [NSMutableArray array];

  for (OASPathItem *item in [[self paths] objects])
    [operations addObjectsFromArray:[item operations]];
  return operations;
}

- (OASOperation *)operationWithId:(NSString *)operationId
{
  for (OASOperation *operation in [self operations])
    if ([[operation operationId] isEqualToString:operationId])
      return operation;
  return nil;
}

- (OASPathItem *)pathItemForPath:(NSString *)path
{
  return [[self paths] objectForKey:path];
}

- (OASSchema *)schemaNamed:(NSString *)name
{
  return [[[self components] schemas] objectForKey:name];
}

static NSString *OASPointerUnescape(NSString *token)
{
  token = [token stringByRemovingPercentEncoding] ?: token;
  return [[token stringByReplacingOccurrencesOfString:@"~1" withString:@"/"]
           stringByReplacingOccurrencesOfString:@"~0" withString:@"~"];
}

- (OASObject *)objectForReference:(NSString *)reference
{
  id current = self;

  if (![reference hasPrefix:@"#"])
    return nil;
  reference = [reference substringFromIndex:1];
  if ([reference length] == 0)
    return self;
  if (![reference hasPrefix:@"/"])
    return nil;
  for (NSString *raw in [[reference substringFromIndex:1] componentsSeparatedByString:@"/"])
    {
      NSString *token = OASPointerUnescape(raw);

      if ([current isKindOfClass:[OASObject class]])
        {
          OASField *field = [[current class] fieldForKey:token];

          if (field != nil)
            current = [current valueForKey:[field name]];
          else
            {
              OASField *entries = nil;

              for (OASField *each in [[current class] fields])
                if ([each kind] == OASFieldEntries)
                  entries = each;
              current = entries ? [[current valueForKey:[entries name]] objectForKey:token] : nil;
            }
        }
      else if ([current isKindOfClass:[OASMap class]])
        current = [current objectForKey:token];
      else if ([current isKindOfClass:[NSArray class]])
        {
          NSInteger index = [token integerValue];

          current = index >= 0 && (NSUInteger)index < [current count] && [token length] > 0 ? [current objectAtIndex:index] : nil;
        }
      else
        return nil;
      if (current == nil)
        return nil;
    }
  return [current isKindOfClass:[OASObject class]] ? current : nil;
}

- (id)resolve:(OASObject *)object
{
  NSUInteger hops;

  for (hops = 0; object != nil && hops < 64; hops++)
    {
      NSString *reference = [[object class] fieldNamed:@"ref"] ? [object valueForKey:@"ref"] : nil;

      if (reference == nil)
        return object;
      object = [self objectForReference:reference];
    }
  return nil;
}

- (NSArray *)allObjects
{
  NSMutableArray *all = [NSMutableArray array], *stack = [NSMutableArray arrayWithObject:self];

  while ([stack count] > 0)
    {
      OASObject *object = [stack lastObject];

      [stack removeLastObject];
      [all addObject:object];
      [stack addObjectsFromArray:[[[object children] reverseObjectEnumerator] allObjects]];
    }
  return all;
}

- (NSArray *)objectsReferringTo:(NSString *)pointer
{
  NSMutableArray *found = [NSMutableArray array];
  NSString *inside = [pointer stringByAppendingString:@"/"];

  for (OASObject *object in [self allObjects])
    {
      NSString *reference = [[object class] fieldNamed:@"ref"] ? [object valueForKey:@"ref"] : nil;

      if ([reference isEqualToString:pointer] || [reference hasPrefix:inside])
        [found addObject:object];
    }
  return found;
}

#pragma mark Making and removing

- (OASPathItem *)addPath:(NSString *)path
{
  OASPathItem *item = [self pathItemForPath:path];

  if (item != nil)
    return item;
  item = [OASPathItem newInDocument:self];
  [self setValue:[[self paths] ?: [OASMap map] mapBySettingObject:item forKey:path] forField:@"paths"];
  return item;
}

- (void)removePath:(NSString *)path
{
  if ([self pathItemForPath:path] != nil)
    [self setValue:[[self paths] mapByRemovingKey:path] forField:@"paths"];
}

- (BOOL)renamePath:(NSString *)path to:(NSString *)newPath
{
  if ([self pathItemForPath:path] == nil || [self pathItemForPath:newPath] != nil)
    return NO;
  [self setValue:[[self paths] mapByRenamingKey:path to:newPath] forField:@"paths"];
  return YES;
}

- (OASComponents *)ensureComponents
{
  OASComponents *components = [self components];

  if (components == nil)
    {
      components = [OASComponents newInDocument:self];
      [self setValue:components forField:@"components"];
    }
  return components;
}

static OASField *OASComponentField(NSString *kind)
{
  OASField *field = [OASComponents fieldNamed:kind];

  NSCAssert(field != nil, @"%@ is not a kind of component", kind);
  return field;
}

- (OASObject *)addComponent:(NSString *)name kind:(NSString *)kind
{
  OASField *field = OASComponentField(kind);
  OASComponents *components = [self ensureComponents];
  OASMap *map = [components valueForKey:[field name]];
  OASObject *object = [map objectForKey:name];

  if (object != nil)
    return object;
  object = [[field objectClass] newInDocument:self];
  [components setValue:[map ?: [OASMap map] mapBySettingObject:object forKey:name] forField:[field name]];
  return object;
}

- (void)removeComponent:(NSString *)name kind:(NSString *)kind
{
  OASField *field = OASComponentField(kind);
  OASComponents *components = [self components];
  OASMap *map = [components valueForKey:[field name]];

  if ([map objectForKey:name] != nil)
    [components setValue:[map mapByRemovingKey:name] forField:[field name]];
}

static NSString *OASPointerEscape(NSString *token)
{
  return [[token stringByReplacingOccurrencesOfString:@"~" withString:@"~0"]
           stringByReplacingOccurrencesOfString:@"/" withString:@"~1"];
}

- (BOOL)renameComponent:(NSString *)name kind:(NSString *)kind to:(NSString *)newName
{
  OASField *field = OASComponentField(kind);
  OASComponents *components = [self components];
  OASMap *map = [components valueForKey:[field name]];
  NSString *from = [NSString stringWithFormat:@"#/components/%@/%@", kind, OASPointerEscape(name)];
  NSString *to = [NSString stringWithFormat:@"#/components/%@/%@", kind, OASPointerEscape(newName)];
  NSArray *referring;

  if ([map objectForKey:name] == nil || [map objectForKey:newName] != nil)
    return NO;
  referring = [self objectsReferringTo:from];
  [components setValue:[map mapByRenamingKey:name to:newName] forField:[field name]];
  for (OASObject *object in referring)
    {
      NSString *reference = [object valueForKey:@"ref"];

      [object setValue:[to stringByAppendingString:[reference substringFromIndex:[from length]]] forField:@"ref"];
    }
  return YES;
}

@end
