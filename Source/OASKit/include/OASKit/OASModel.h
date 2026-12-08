#import <OASKit/OASObject.h>
#import <OASKit/OASMap.h>

NS_ASSUME_NONNULL_BEGIN

/*
 * The objects of an OpenAPI 3.0 or 3.1 description, one class per object
 * the specification names, each property one of its fields (+fields). A
 * field the specification calls "description" is descriptionText, "in" is
 * location, "$ref" is ref; JSON Schema's "default", "enum", "const", "not",
 * "nullable", "required" and "$defs" are defaultValue, enumValues,
 * constValue, notSchema, allowsNull, requiredProperties and defs. Unset is
 * nil. What the classes do not hold -- x- extensions, keywords not listed --
 * stays in the text as it was.
 */

@class OASSchema, OASParameter, OASHeader, OASRequestBody, OASResponse, OASMediaType,
  OASExample, OASLink, OASCallback, OASPathItem, OASSecurityScheme, OASServer, OASExternalDocs;

@interface OASContact : OASObject
@property (nonatomic, readonly, copy, nullable) NSString *name;
@property (nonatomic, readonly, copy, nullable) NSString *url;
@property (nonatomic, readonly, copy, nullable) NSString *email;
@end

@interface OASLicense : OASObject
@property (nonatomic, readonly, copy, nullable) NSString *name;
@property (nonatomic, readonly, copy, nullable) NSString *identifier;
@property (nonatomic, readonly, copy, nullable) NSString *url;
@end

@interface OASInfo : OASObject
@property (nonatomic, readonly, copy, nullable) NSString *title;
@property (nonatomic, readonly, copy, nullable) NSString *summary;
@property (nonatomic, readonly, copy, nullable) NSString *descriptionText;
@property (nonatomic, readonly, copy, nullable) NSString *termsOfService;
@property (nonatomic, readonly, strong, nullable) OASContact *contact;
@property (nonatomic, readonly, strong, nullable) OASLicense *license;
@property (nonatomic, readonly, copy, nullable) NSString *version;
@end

@interface OASServerVariable : OASObject
@property (nonatomic, readonly, copy, nullable) id enumValues;
@property (nonatomic, readonly, copy, nullable) NSString *defaultValue;
@property (nonatomic, readonly, copy, nullable) NSString *descriptionText;
@end

@interface OASServer : OASObject
@property (nonatomic, readonly, copy, nullable) NSString *url;
@property (nonatomic, readonly, copy, nullable) NSString *descriptionText;
@property (nonatomic, readonly, copy, nullable) OASMap<NSString *, OASServerVariable *> *variables;
@end

@interface OASExternalDocs : OASObject
@property (nonatomic, readonly, copy, nullable) NSString *descriptionText;
@property (nonatomic, readonly, copy, nullable) NSString *url;
@end

@interface OASTag : OASObject
@property (nonatomic, readonly, copy, nullable) NSString *name;
@property (nonatomic, readonly, copy, nullable) NSString *descriptionText;
@property (nonatomic, readonly, strong, nullable) OASExternalDocs *externalDocs;
@end

@interface OASDiscriminator : OASObject
@property (nonatomic, readonly, copy, nullable) NSString *propertyName;
@property (nonatomic, readonly, copy, nullable) id mapping;
@end

/* A JSON Schema (2020-12 in 3.1; 3.0's subset, with nullable). A schema
 * that is true or false (3.1) is booleanSchema, its other fields unset. */
@interface OASSchema : OASObject
@property (nonatomic, readonly, copy, nullable) NSNumber *booleanSchema;
/* Journalled, as -setValue:forField: is. */
- (void)setBooleanSchema:(nullable NSNumber *)value;
@property (nonatomic, readonly, copy, nullable) NSString *ref;
/* A string, or in 3.1 an array of them. */
@property (nonatomic, readonly, copy, nullable) id type;
@property (nonatomic, readonly, copy, nullable) NSString *format;
@property (nonatomic, readonly, copy, nullable) NSString *title;
@property (nonatomic, readonly, copy, nullable) NSString *descriptionText;
@property (nonatomic, readonly, copy, nullable) id defaultValue;
@property (nonatomic, readonly, copy, nullable) id enumValues;
@property (nonatomic, readonly, copy, nullable) id constValue;
@property (nonatomic, readonly, copy, nullable) id example;
@property (nonatomic, readonly, copy, nullable) id examples;
@property (nonatomic, readonly, copy, nullable) NSNumber *allowsNull;
@property (nonatomic, readonly, copy, nullable) NSNumber *readOnly;
@property (nonatomic, readonly, copy, nullable) NSNumber *writeOnly;
@property (nonatomic, readonly, copy, nullable) NSNumber *deprecated;
@property (nonatomic, readonly, copy, nullable) NSNumber *multipleOf;
@property (nonatomic, readonly, copy, nullable) NSNumber *maximum;
/* A boolean in 3.0, a number in 3.1. */
@property (nonatomic, readonly, copy, nullable) id exclusiveMaximum;
@property (nonatomic, readonly, copy, nullable) NSNumber *minimum;
@property (nonatomic, readonly, copy, nullable) id exclusiveMinimum;
@property (nonatomic, readonly, copy, nullable) NSNumber *maxLength;
@property (nonatomic, readonly, copy, nullable) NSNumber *minLength;
@property (nonatomic, readonly, copy, nullable) NSString *pattern;
@property (nonatomic, readonly, copy, nullable) NSNumber *maxItems;
@property (nonatomic, readonly, copy, nullable) NSNumber *minItems;
@property (nonatomic, readonly, copy, nullable) NSNumber *uniqueItems;
@property (nonatomic, readonly, copy, nullable) NSNumber *maxProperties;
@property (nonatomic, readonly, copy, nullable) NSNumber *minProperties;
@property (nonatomic, readonly, copy, nullable) NSArray<NSString *> *requiredProperties;
@property (nonatomic, readonly, copy, nullable) OASMap<NSString *, OASSchema *> *properties;
@property (nonatomic, readonly, copy, nullable) OASMap<NSString *, OASSchema *> *patternProperties;
@property (nonatomic, readonly, strong, nullable) OASSchema *additionalProperties;
@property (nonatomic, readonly, strong, nullable) OASSchema *items;
@property (nonatomic, readonly, copy, nullable) NSArray<OASSchema *> *prefixItems;
@property (nonatomic, readonly, copy, nullable) NSArray<OASSchema *> *allOf;
@property (nonatomic, readonly, copy, nullable) NSArray<OASSchema *> *anyOf;
@property (nonatomic, readonly, copy, nullable) NSArray<OASSchema *> *oneOf;
@property (nonatomic, readonly, strong, nullable) OASSchema *notSchema;
@property (nonatomic, readonly, strong, nullable) OASDiscriminator *discriminator;
@property (nonatomic, readonly, copy, nullable) id xml;
@property (nonatomic, readonly, strong, nullable) OASExternalDocs *externalDocs;
@property (nonatomic, readonly, copy, nullable) NSString *contentMediaType;
@property (nonatomic, readonly, copy, nullable) NSString *contentEncoding;
@property (nonatomic, readonly, copy, nullable) OASMap<NSString *, OASSchema *> *defs;
@end

@interface OASExample : OASObject
@property (nonatomic, readonly, copy, nullable) NSString *ref;
@property (nonatomic, readonly, copy, nullable) NSString *summary;
@property (nonatomic, readonly, copy, nullable) NSString *descriptionText;
@property (nonatomic, readonly, copy, nullable) id value;
@property (nonatomic, readonly, copy, nullable) NSString *externalValue;
@end

@interface OASEncoding : OASObject
@property (nonatomic, readonly, copy, nullable) NSString *contentType;
@property (nonatomic, readonly, copy, nullable) OASMap<NSString *, OASHeader *> *headers;
@property (nonatomic, readonly, copy, nullable) NSString *style;
@property (nonatomic, readonly, copy, nullable) NSNumber *explode;
@property (nonatomic, readonly, copy, nullable) NSNumber *allowReserved;
@end

@interface OASMediaType : OASObject
@property (nonatomic, readonly, strong, nullable) OASSchema *schema;
@property (nonatomic, readonly, copy, nullable) id example;
@property (nonatomic, readonly, copy, nullable) OASMap<NSString *, OASExample *> *examples;
@property (nonatomic, readonly, copy, nullable) OASMap<NSString *, OASEncoding *> *encoding;
@end

@interface OASParameter : OASObject
@property (nonatomic, readonly, copy, nullable) NSString *ref;
@property (nonatomic, readonly, copy, nullable) NSString *name;
/* query, header, path or cookie. */
@property (nonatomic, readonly, copy, nullable) NSString *location;
@property (nonatomic, readonly, copy, nullable) NSString *descriptionText;
@property (nonatomic, readonly, copy, nullable) NSNumber *required;
@property (nonatomic, readonly, copy, nullable) NSNumber *deprecated;
@property (nonatomic, readonly, copy, nullable) NSNumber *allowEmptyValue;
@property (nonatomic, readonly, copy, nullable) NSString *style;
@property (nonatomic, readonly, copy, nullable) NSNumber *explode;
@property (nonatomic, readonly, copy, nullable) NSNumber *allowReserved;
@property (nonatomic, readonly, strong, nullable) OASSchema *schema;
@property (nonatomic, readonly, copy, nullable) id example;
@property (nonatomic, readonly, copy, nullable) OASMap<NSString *, OASExample *> *examples;
@property (nonatomic, readonly, copy, nullable) OASMap<NSString *, OASMediaType *> *content;
@end

@interface OASHeader : OASObject
@property (nonatomic, readonly, copy, nullable) NSString *ref;
@property (nonatomic, readonly, copy, nullable) NSString *descriptionText;
@property (nonatomic, readonly, copy, nullable) NSNumber *required;
@property (nonatomic, readonly, copy, nullable) NSNumber *deprecated;
@property (nonatomic, readonly, copy, nullable) NSString *style;
@property (nonatomic, readonly, copy, nullable) NSNumber *explode;
@property (nonatomic, readonly, strong, nullable) OASSchema *schema;
@property (nonatomic, readonly, copy, nullable) id example;
@property (nonatomic, readonly, copy, nullable) OASMap<NSString *, OASExample *> *examples;
@property (nonatomic, readonly, copy, nullable) OASMap<NSString *, OASMediaType *> *content;
@end

@interface OASRequestBody : OASObject
@property (nonatomic, readonly, copy, nullable) NSString *ref;
@property (nonatomic, readonly, copy, nullable) NSString *descriptionText;
@property (nonatomic, readonly, copy, nullable) OASMap<NSString *, OASMediaType *> *content;
@property (nonatomic, readonly, copy, nullable) NSNumber *required;
@end

@interface OASLink : OASObject
@property (nonatomic, readonly, copy, nullable) NSString *ref;
@property (nonatomic, readonly, copy, nullable) NSString *operationRef;
@property (nonatomic, readonly, copy, nullable) NSString *operationId;
@property (nonatomic, readonly, copy, nullable) id parameters;
@property (nonatomic, readonly, copy, nullable) id requestBody;
@property (nonatomic, readonly, copy, nullable) NSString *descriptionText;
@property (nonatomic, readonly, strong, nullable) OASServer *server;
@end

@interface OASResponse : OASObject
@property (nonatomic, readonly, copy, nullable) NSString *ref;
@property (nonatomic, readonly, copy, nullable) NSString *descriptionText;
@property (nonatomic, readonly, copy, nullable) OASMap<NSString *, OASHeader *> *headers;
@property (nonatomic, readonly, copy, nullable) OASMap<NSString *, OASMediaType *> *content;
@property (nonatomic, readonly, copy, nullable) OASMap<NSString *, OASLink *> *links;
@end

@interface OASOperation : OASObject
@property (nonatomic, readonly, copy, nullable) NSArray<NSString *> *tags;
@property (nonatomic, readonly, copy, nullable) NSString *summary;
@property (nonatomic, readonly, copy, nullable) NSString *descriptionText;
@property (nonatomic, readonly, strong, nullable) OASExternalDocs *externalDocs;
@property (nonatomic, readonly, copy, nullable) NSString *operationId;
@property (nonatomic, readonly, copy, nullable) NSArray<OASParameter *> *parameters;
@property (nonatomic, readonly, strong, nullable) OASRequestBody *requestBody;
/* By status code ("200", "4XX") or "default". */
@property (nonatomic, readonly, copy, nullable) OASMap<NSString *, OASResponse *> *responses;
@property (nonatomic, readonly, copy, nullable) OASMap<NSString *, OASCallback *> *callbacks;
@property (nonatomic, readonly, copy, nullable) NSNumber *deprecated;
/* Security requirements: an array of objects naming security schemes,
 * each with its scopes. */
@property (nonatomic, readonly, copy, nullable) NSArray *security;
@property (nonatomic, readonly, copy, nullable) NSArray<OASServer *> *servers;

/* Its HTTP method, lowercase, and the path of its path item; nil while
 * it is not in one. */
@property (nonatomic, readonly, nullable) NSString *method;
@property (nonatomic, readonly, nullable) NSString *path;
@property (nonatomic, readonly, nullable) OASPathItem *pathItem;
@end

@interface OASPathItem : OASObject
@property (nonatomic, readonly, copy, nullable) NSString *ref;
@property (nonatomic, readonly, copy, nullable) NSString *summary;
@property (nonatomic, readonly, copy, nullable) NSString *descriptionText;
@property (nonatomic, readonly, strong, nullable) OASOperation *getOperation;
@property (nonatomic, readonly, strong, nullable) OASOperation *putOperation;
@property (nonatomic, readonly, strong, nullable) OASOperation *postOperation;
@property (nonatomic, readonly, strong, nullable) OASOperation *deleteOperation;
@property (nonatomic, readonly, strong, nullable) OASOperation *optionsOperation;
@property (nonatomic, readonly, strong, nullable) OASOperation *headOperation;
@property (nonatomic, readonly, strong, nullable) OASOperation *patchOperation;
@property (nonatomic, readonly, strong, nullable) OASOperation *traceOperation;
@property (nonatomic, readonly, copy, nullable) NSArray<OASServer *> *servers;
@property (nonatomic, readonly, copy, nullable) NSArray<OASParameter *> *parameters;

/* get, put, post, delete, options, head, patch, trace. */
+ (NSArray<NSString *> *)methods;
- (nullable OASOperation *)operationForMethod:(NSString *)method;
/* Journalled, as -setValue:forField: is. */
- (void)setOperation:(nullable OASOperation *)operation forMethod:(NSString *)method;
/* Its operations, in the order of +methods. */
- (NSArray<OASOperation *> *)operations;
/* Its path in the document's paths or webhooks; nil elsewhere. */
@property (nonatomic, readonly, nullable) NSString *path;
@end

@interface OASCallback : OASObject
@property (nonatomic, readonly, copy, nullable) NSString *ref;
/* Path items by runtime expression. */
@property (nonatomic, readonly, copy, nullable) OASMap<NSString *, OASPathItem *> *expressions;
@end

@interface OASOAuthFlow : OASObject
@property (nonatomic, readonly, copy, nullable) NSString *authorizationUrl;
@property (nonatomic, readonly, copy, nullable) NSString *tokenUrl;
@property (nonatomic, readonly, copy, nullable) NSString *refreshUrl;
/* Scope names and what each allows. */
@property (nonatomic, readonly, copy, nullable) id scopes;
@end

@interface OASOAuthFlows : OASObject
@property (nonatomic, readonly, strong, nullable) OASOAuthFlow *implicit;
@property (nonatomic, readonly, strong, nullable) OASOAuthFlow *password;
@property (nonatomic, readonly, strong, nullable) OASOAuthFlow *clientCredentials;
@property (nonatomic, readonly, strong, nullable) OASOAuthFlow *authorizationCode;
@end

@interface OASSecurityScheme : OASObject
@property (nonatomic, readonly, copy, nullable) NSString *ref;
/* apiKey, http, mutualTLS, oauth2, openIdConnect. */
@property (nonatomic, readonly, copy, nullable) NSString *type;
@property (nonatomic, readonly, copy, nullable) NSString *descriptionText;
@property (nonatomic, readonly, copy, nullable) NSString *name;
@property (nonatomic, readonly, copy, nullable) NSString *location;
@property (nonatomic, readonly, copy, nullable) NSString *scheme;
@property (nonatomic, readonly, copy, nullable) NSString *bearerFormat;
@property (nonatomic, readonly, strong, nullable) OASOAuthFlows *flows;
@property (nonatomic, readonly, copy, nullable) NSString *openIdConnectUrl;
@end

@interface OASComponents : OASObject
@property (nonatomic, readonly, copy, nullable) OASMap<NSString *, OASSchema *> *schemas;
@property (nonatomic, readonly, copy, nullable) OASMap<NSString *, OASResponse *> *responses;
@property (nonatomic, readonly, copy, nullable) OASMap<NSString *, OASParameter *> *parameters;
@property (nonatomic, readonly, copy, nullable) OASMap<NSString *, OASExample *> *examples;
@property (nonatomic, readonly, copy, nullable) OASMap<NSString *, OASRequestBody *> *requestBodies;
@property (nonatomic, readonly, copy, nullable) OASMap<NSString *, OASHeader *> *headers;
@property (nonatomic, readonly, copy, nullable) OASMap<NSString *, OASSecurityScheme *> *securitySchemes;
@property (nonatomic, readonly, copy, nullable) OASMap<NSString *, OASLink *> *links;
@property (nonatomic, readonly, copy, nullable) OASMap<NSString *, OASCallback *> *callbacks;
@property (nonatomic, readonly, copy, nullable) OASMap<NSString *, OASPathItem *> *pathItems;
@end

NS_ASSUME_NONNULL_END
