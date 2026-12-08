#import "OASModel.h"
#import "OASDocument.h"
#import "OASObject+Private.h"

#define S OASFieldString
#define B OASFieldBool
#define N OASFieldNumber
#define V OASFieldValue
#define O OASFieldObject
#define L OASFieldList
#define M OASFieldMap

@implementation OASContact
+ (NSArray *)declaredFields
{
  return @[ OAS_FIELD(@"name", @"name", S, nil), OAS_FIELD(@"url", @"url", S, nil), OAS_FIELD(@"email", @"email", S, nil) ];
}
@end

@implementation OASLicense
+ (NSArray *)declaredFields
{
  return @[ OAS_FIELD(@"name", @"name", S, nil), OAS_FIELD(@"identifier", @"identifier", S, nil),
            OAS_FIELD(@"url", @"url", S, nil) ];
}
@end

@implementation OASInfo
+ (NSArray *)declaredFields
{
  return @[ OAS_FIELD(@"title", @"title", S, nil), OAS_FIELD(@"summary", @"summary", S, nil),
            OAS_FIELD(@"description", @"descriptionText", S, nil), OAS_FIELD(@"termsOfService", @"termsOfService", S, nil),
            OAS_FIELD(@"contact", @"contact", O, [OASContact class]), OAS_FIELD(@"license", @"license", O, [OASLicense class]),
            OAS_FIELD(@"version", @"version", S, nil) ];
}
@end

@implementation OASServerVariable
+ (NSArray *)declaredFields
{
  return @[ OAS_FIELD(@"enum", @"enumValues", V, nil), OAS_FIELD(@"default", @"defaultValue", S, nil),
            OAS_FIELD(@"description", @"descriptionText", S, nil) ];
}
@end

@implementation OASServer
+ (NSArray *)declaredFields
{
  return @[ OAS_FIELD(@"url", @"url", S, nil), OAS_FIELD(@"description", @"descriptionText", S, nil),
            OAS_FIELD(@"variables", @"variables", M, [OASServerVariable class]) ];
}
@end

@implementation OASExternalDocs
+ (NSArray *)declaredFields
{
  return @[ OAS_FIELD(@"description", @"descriptionText", S, nil), OAS_FIELD(@"url", @"url", S, nil) ];
}
@end

@implementation OASTag
+ (NSArray *)declaredFields
{
  return @[ OAS_FIELD(@"name", @"name", S, nil), OAS_FIELD(@"description", @"descriptionText", S, nil),
            OAS_FIELD(@"externalDocs", @"externalDocs", O, [OASExternalDocs class]) ];
}
@end

@implementation OASDiscriminator
+ (NSArray *)declaredFields
{
  return @[ OAS_FIELD(@"propertyName", @"propertyName", S, nil), OAS_FIELD(@"mapping", @"mapping", V, nil) ];
}
@end

@implementation OASSchema
+ (NSArray *)declaredFields
{
  Class schema = [OASSchema class];

  return @[ OAS_FIELD(@"$ref", @"ref", S, nil),
            OAS_FIELD(@"type", @"type", V, nil),
            OAS_FIELD(@"format", @"format", S, nil),
            OAS_FIELD(@"title", @"title", S, nil),
            OAS_FIELD(@"description", @"descriptionText", S, nil),
            OAS_FIELD(@"default", @"defaultValue", V, nil),
            OAS_FIELD(@"enum", @"enumValues", V, nil),
            OAS_FIELD(@"const", @"constValue", V, nil),
            OAS_FIELD(@"example", @"example", V, nil),
            OAS_FIELD(@"examples", @"examples", V, nil),
            OAS_FIELD(@"nullable", @"allowsNull", B, nil),
            OAS_FIELD(@"readOnly", @"readOnly", B, nil),
            OAS_FIELD(@"writeOnly", @"writeOnly", B, nil),
            OAS_FIELD(@"deprecated", @"deprecated", B, nil),
            OAS_FIELD(@"multipleOf", @"multipleOf", N, nil),
            OAS_FIELD(@"maximum", @"maximum", N, nil),
            OAS_FIELD(@"exclusiveMaximum", @"exclusiveMaximum", V, nil),
            OAS_FIELD(@"minimum", @"minimum", N, nil),
            OAS_FIELD(@"exclusiveMinimum", @"exclusiveMinimum", V, nil),
            OAS_FIELD(@"maxLength", @"maxLength", N, nil),
            OAS_FIELD(@"minLength", @"minLength", N, nil),
            OAS_FIELD(@"pattern", @"pattern", S, nil),
            OAS_FIELD(@"maxItems", @"maxItems", N, nil),
            OAS_FIELD(@"minItems", @"minItems", N, nil),
            OAS_FIELD(@"uniqueItems", @"uniqueItems", B, nil),
            OAS_FIELD(@"maxProperties", @"maxProperties", N, nil),
            OAS_FIELD(@"minProperties", @"minProperties", N, nil),
            OAS_FIELD(@"required", @"requiredProperties", V, nil),
            OAS_FIELD(@"properties", @"properties", M, schema),
            OAS_FIELD(@"patternProperties", @"patternProperties", M, schema),
            OAS_FIELD(@"additionalProperties", @"additionalProperties", O, schema),
            OAS_FIELD(@"items", @"items", O, schema),
            OAS_FIELD(@"prefixItems", @"prefixItems", L, schema),
            OAS_FIELD(@"allOf", @"allOf", L, schema),
            OAS_FIELD(@"anyOf", @"anyOf", L, schema),
            OAS_FIELD(@"oneOf", @"oneOf", L, schema),
            OAS_FIELD(@"not", @"notSchema", O, schema),
            OAS_FIELD(@"discriminator", @"discriminator", O, [OASDiscriminator class]),
            OAS_FIELD(@"xml", @"xml", V, nil),
            OAS_FIELD(@"externalDocs", @"externalDocs", O, [OASExternalDocs class]),
            OAS_FIELD(@"contentMediaType", @"contentMediaType", S, nil),
            OAS_FIELD(@"contentEncoding", @"contentEncoding", S, nil),
            OAS_FIELD(@"$defs", @"defs", M, schema) ];
}

- (void)setBooleanSchema:(NSNumber *)value
{
  OASJournal *journal = [[self document] journal];

  if ([journal isRecording])
    [journal willChange:self];
  _booleanSchema = [value copy];
  [self setChanged:YES];
}

- (NSDictionary *)journalState
{
  NSMutableDictionary *state = [[super journalState] mutableCopy];

  [state setObject:_booleanSchema ?: [NSNull null] forKey:@"booleanSchema"];
  return state;
}

- (void)restoreJournalState:(NSDictionary *)state
{
  id value = [state objectForKey:@"booleanSchema"];

  [super restoreJournalState:state];
  _booleanSchema = value == [NSNull null] ? nil : value;
}
@end

@implementation OASExample
+ (NSArray *)declaredFields
{
  return @[ OAS_FIELD(@"$ref", @"ref", S, nil), OAS_FIELD(@"summary", @"summary", S, nil),
            OAS_FIELD(@"description", @"descriptionText", S, nil), OAS_FIELD(@"value", @"value", V, nil),
            OAS_FIELD(@"externalValue", @"externalValue", S, nil) ];
}
@end

@implementation OASEncoding
+ (NSArray *)declaredFields
{
  return @[ OAS_FIELD(@"contentType", @"contentType", S, nil), OAS_FIELD(@"headers", @"headers", M, [OASHeader class]),
            OAS_FIELD(@"style", @"style", S, nil), OAS_FIELD(@"explode", @"explode", B, nil),
            OAS_FIELD(@"allowReserved", @"allowReserved", B, nil) ];
}
@end

@implementation OASMediaType
+ (NSArray *)declaredFields
{
  return @[ OAS_FIELD(@"schema", @"schema", O, [OASSchema class]), OAS_FIELD(@"example", @"example", V, nil),
            OAS_FIELD(@"examples", @"examples", M, [OASExample class]),
            OAS_FIELD(@"encoding", @"encoding", M, [OASEncoding class]) ];
}
@end

@implementation OASParameter
+ (NSArray *)declaredFields
{
  return @[ OAS_FIELD(@"$ref", @"ref", S, nil), OAS_FIELD(@"name", @"name", S, nil), OAS_FIELD(@"in", @"location", S, nil),
            OAS_FIELD(@"description", @"descriptionText", S, nil), OAS_FIELD(@"required", @"required", B, nil),
            OAS_FIELD(@"deprecated", @"deprecated", B, nil), OAS_FIELD(@"allowEmptyValue", @"allowEmptyValue", B, nil),
            OAS_FIELD(@"style", @"style", S, nil), OAS_FIELD(@"explode", @"explode", B, nil),
            OAS_FIELD(@"allowReserved", @"allowReserved", B, nil), OAS_FIELD(@"schema", @"schema", O, [OASSchema class]),
            OAS_FIELD(@"example", @"example", V, nil), OAS_FIELD(@"examples", @"examples", M, [OASExample class]),
            OAS_FIELD(@"content", @"content", M, [OASMediaType class]) ];
}
@end

@implementation OASHeader
+ (NSArray *)declaredFields
{
  return @[ OAS_FIELD(@"$ref", @"ref", S, nil), OAS_FIELD(@"description", @"descriptionText", S, nil),
            OAS_FIELD(@"required", @"required", B, nil), OAS_FIELD(@"deprecated", @"deprecated", B, nil),
            OAS_FIELD(@"style", @"style", S, nil), OAS_FIELD(@"explode", @"explode", B, nil),
            OAS_FIELD(@"schema", @"schema", O, [OASSchema class]), OAS_FIELD(@"example", @"example", V, nil),
            OAS_FIELD(@"examples", @"examples", M, [OASExample class]),
            OAS_FIELD(@"content", @"content", M, [OASMediaType class]) ];
}
@end

@implementation OASRequestBody
+ (NSArray *)declaredFields
{
  return @[ OAS_FIELD(@"$ref", @"ref", S, nil), OAS_FIELD(@"description", @"descriptionText", S, nil),
            OAS_FIELD(@"content", @"content", M, [OASMediaType class]), OAS_FIELD(@"required", @"required", B, nil) ];
}
@end

@implementation OASLink
+ (NSArray *)declaredFields
{
  return @[ OAS_FIELD(@"$ref", @"ref", S, nil), OAS_FIELD(@"operationRef", @"operationRef", S, nil),
            OAS_FIELD(@"operationId", @"operationId", S, nil), OAS_FIELD(@"parameters", @"parameters", V, nil),
            OAS_FIELD(@"requestBody", @"requestBody", V, nil), OAS_FIELD(@"description", @"descriptionText", S, nil),
            OAS_FIELD(@"server", @"server", O, [OASServer class]) ];
}
@end

@implementation OASResponse
+ (NSArray *)declaredFields
{
  return @[ OAS_FIELD(@"$ref", @"ref", S, nil), OAS_FIELD(@"description", @"descriptionText", S, nil),
            OAS_FIELD(@"headers", @"headers", M, [OASHeader class]), OAS_FIELD(@"content", @"content", M, [OASMediaType class]),
            OAS_FIELD(@"links", @"links", M, [OASLink class]) ];
}
@end

@implementation OASOperation
+ (NSArray *)declaredFields
{
  return @[ OAS_FIELD(@"tags", @"tags", V, nil), OAS_FIELD(@"summary", @"summary", S, nil),
            OAS_FIELD(@"description", @"descriptionText", S, nil),
            OAS_FIELD(@"externalDocs", @"externalDocs", O, [OASExternalDocs class]),
            OAS_FIELD(@"operationId", @"operationId", S, nil),
            OAS_FIELD(@"parameters", @"parameters", L, [OASParameter class]),
            OAS_FIELD(@"requestBody", @"requestBody", O, [OASRequestBody class]),
            OAS_FIELD(@"responses", @"responses", OASFieldExtensibleMap, [OASResponse class]),
            OAS_FIELD(@"callbacks", @"callbacks", M, [OASCallback class]),
            OAS_FIELD(@"deprecated", @"deprecated", B, nil), OAS_FIELD(@"security", @"security", V, nil),
            OAS_FIELD(@"servers", @"servers", L, [OASServer class]) ];
}

- (OASPathItem *)pathItem
{
  OASObject *owner = [self owner];

  if (![owner isKindOfClass:[OASPathItem class]] || ![[(OASPathItem *)owner operations] containsObject:self])
    return nil;
  return (OASPathItem *)owner;
}

- (NSString *)method
{
  OASPathItem *item = [self pathItem];

  for (NSString *method in [OASPathItem methods])
    if ([item operationForMethod:method] == self)
      return method;
  return nil;
}

- (NSString *)path
{
  return [[self pathItem] path];
}
@end

@implementation OASPathItem
+ (NSArray *)declaredFields
{
  Class operation = [OASOperation class];

  return @[ OAS_FIELD(@"$ref", @"ref", S, nil), OAS_FIELD(@"summary", @"summary", S, nil),
            OAS_FIELD(@"description", @"descriptionText", S, nil),
            OAS_FIELD(@"get", @"getOperation", O, operation), OAS_FIELD(@"put", @"putOperation", O, operation),
            OAS_FIELD(@"post", @"postOperation", O, operation), OAS_FIELD(@"delete", @"deleteOperation", O, operation),
            OAS_FIELD(@"options", @"optionsOperation", O, operation), OAS_FIELD(@"head", @"headOperation", O, operation),
            OAS_FIELD(@"patch", @"patchOperation", O, operation), OAS_FIELD(@"trace", @"traceOperation", O, operation),
            OAS_FIELD(@"servers", @"servers", L, [OASServer class]),
            OAS_FIELD(@"parameters", @"parameters", L, [OASParameter class]) ];
}

+ (NSArray *)methods
{
  return @[ @"get", @"put", @"post", @"delete", @"options", @"head", @"patch", @"trace" ];
}

- (OASOperation *)operationForMethod:(NSString *)method
{
  OASField *field = [[self class] fieldForKey:[method lowercaseString]];

  return [field kind] == OASFieldObject && [field objectClass] == [OASOperation class] ? [self valueForKey:[field name]] : nil;
}

- (void)setOperation:(OASOperation *)operation forMethod:(NSString *)method
{
  OASField *field = [[self class] fieldForKey:[method lowercaseString]];

  NSAssert([field objectClass] == [OASOperation class], @"%@ is not an HTTP method", method);
  [self setValue:operation forField:[field name]];
}

- (NSArray *)operations
{
  NSMutableArray *operations = [NSMutableArray array];

  for (NSString *method in [OASPathItem methods])
    {
      OASOperation *operation = [self operationForMethod:method];

      if (operation != nil)
        [operations addObject:operation];
    }
  return operations;
}

- (NSString *)path
{
  OASObject *owner = [self owner];

  for (NSString *name in @[ @"paths", @"webhooks", @"expressions" ])
    {
      if ([[owner class] fieldNamed:name] == nil)
        continue;
      OASMap *map = [owner valueForKey:name];
      NSUInteger at = [[map objects] indexOfObjectIdenticalTo:self];

      if (at != NSNotFound)
        return [[map keys] objectAtIndex:at];
    }
  return nil;
}
@end

@implementation OASCallback
+ (NSArray *)declaredFields
{
  return @[ OAS_FIELD(@"$ref", @"ref", S, nil), OAS_FIELD(@"", @"expressions", OASFieldEntries, [OASPathItem class]) ];
}
@end

@implementation OASOAuthFlow
+ (NSArray *)declaredFields
{
  return @[ OAS_FIELD(@"authorizationUrl", @"authorizationUrl", S, nil), OAS_FIELD(@"tokenUrl", @"tokenUrl", S, nil),
            OAS_FIELD(@"refreshUrl", @"refreshUrl", S, nil), OAS_FIELD(@"scopes", @"scopes", V, nil) ];
}
@end

@implementation OASOAuthFlows
+ (NSArray *)declaredFields
{
  Class flow = [OASOAuthFlow class];

  return @[ OAS_FIELD(@"implicit", @"implicit", O, flow), OAS_FIELD(@"password", @"password", O, flow),
            OAS_FIELD(@"clientCredentials", @"clientCredentials", O, flow),
            OAS_FIELD(@"authorizationCode", @"authorizationCode", O, flow) ];
}
@end

@implementation OASSecurityScheme
+ (NSArray *)declaredFields
{
  return @[ OAS_FIELD(@"$ref", @"ref", S, nil), OAS_FIELD(@"type", @"type", S, nil),
            OAS_FIELD(@"description", @"descriptionText", S, nil), OAS_FIELD(@"name", @"name", S, nil),
            OAS_FIELD(@"in", @"location", S, nil), OAS_FIELD(@"scheme", @"scheme", S, nil),
            OAS_FIELD(@"bearerFormat", @"bearerFormat", S, nil), OAS_FIELD(@"flows", @"flows", O, [OASOAuthFlows class]),
            OAS_FIELD(@"openIdConnectUrl", @"openIdConnectUrl", S, nil) ];
}
@end

@implementation OASComponents
+ (NSArray *)declaredFields
{
  return @[ OAS_FIELD(@"schemas", @"schemas", M, [OASSchema class]),
            OAS_FIELD(@"responses", @"responses", M, [OASResponse class]),
            OAS_FIELD(@"parameters", @"parameters", M, [OASParameter class]),
            OAS_FIELD(@"examples", @"examples", M, [OASExample class]),
            OAS_FIELD(@"requestBodies", @"requestBodies", M, [OASRequestBody class]),
            OAS_FIELD(@"headers", @"headers", M, [OASHeader class]),
            OAS_FIELD(@"securitySchemes", @"securitySchemes", M, [OASSecurityScheme class]),
            OAS_FIELD(@"links", @"links", M, [OASLink class]),
            OAS_FIELD(@"callbacks", @"callbacks", M, [OASCallback class]),
            OAS_FIELD(@"pathItems", @"pathItems", M, [OASPathItem class]) ];
}
@end
