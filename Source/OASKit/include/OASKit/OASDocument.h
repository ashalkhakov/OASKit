#import <OASKit/OASModel.h>
#import <OASKit/OASProblem.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, OASFormat) {
  OASFormatYAML,
  OASFormatJSON
};

OASKIT_EXPORT NSString *const OASErrorDomain;

/*
 * An OpenAPI 3.0 or 3.1 description as objects. Its text, JSON or YAML, is
 * read once, when it is made; from then on the objects are the model:
 * every change is made to them, and the text is written from them only
 * when it is asked for (-text, -data), where they changed. What the
 * objects do not hold, and every part of the text that did not change,
 * comments too, is written as it was read.
 *
 * Making, finding and removing what it holds is its own; the objects'
 * values are set on them (-[OASObject setValue:forField:]). While a journal
 * records (OASEditor's), each change is recorded for undo.
 */
@interface OASDocument : OASObject <OASJournalModel>

/* The description in a file's bytes: JSON when it begins with '{', YAML
 * otherwise. Nil, with an error naming the first problem, when the text
 * cannot be read as JSON or YAML; a description that can be read but is
 * not right otherwise has -readingProblems. */
+ (nullable instancetype)documentWithData:(NSData *)data error:(NSError **)error;
+ (nullable instancetype)documentWithText:(NSString *)text format:(OASFormat)format error:(NSError **)error;
/* A new description: openapi 3.1.0, its info's title and version, no
 * paths. */
+ (instancetype)documentWithTitle:(NSString *)title version:(NSString *)version format:(OASFormat)format;

@property (nonatomic, readonly) OASFormat format;
/* What could not be read into the objects: a field of the wrong type, an
 * object that is not one. Those parts stay in the text as they were. */
@property (nonatomic, readonly, copy) NSArray<OASProblem *> *readingProblems;

/* The text, written where the objects changed. */
- (NSString *)text;
- (NSData *)data;

/* The journal recording changes, while an editor has one. */
@property (nonatomic, weak, nullable) OASJournal *journal;

#pragma mark The description

@property (nonatomic, readonly, copy, nullable) NSString *openapi;
@property (nonatomic, readonly, strong, nullable) OASInfo *info;
@property (nonatomic, readonly, copy, nullable) NSString *jsonSchemaDialect;
@property (nonatomic, readonly, copy, nullable) NSArray<OASServer *> *servers;
@property (nonatomic, readonly, copy, nullable) OASMap<NSString *, OASPathItem *> *paths;
@property (nonatomic, readonly, copy, nullable) OASMap<NSString *, OASPathItem *> *webhooks;
@property (nonatomic, readonly, strong, nullable) OASComponents *components;
@property (nonatomic, readonly, copy, nullable) NSArray *security;
@property (nonatomic, readonly, copy, nullable) NSArray<OASTag *> *tags;
@property (nonatomic, readonly, strong, nullable) OASExternalDocs *externalDocs;

/* 3.0.x or 3.1.x, by openapi. */
@property (nonatomic, readonly) BOOL isVersion30;

#pragma mark Finding

/* Every operation, in path order, then method order. */
- (NSArray<OASOperation *> *)operations;
- (nullable OASOperation *)operationWithId:(NSString *)operationId;
- (nullable OASPathItem *)pathItemForPath:(NSString *)path;
- (nullable OASSchema *)schemaNamed:(NSString *)name;
/* What a reference names in this document ("#/components/schemas/Pet");
 * nil for one in another document, or that names nothing. */
- (nullable OASObject *)objectForReference:(NSString *)reference;
/* The object, through its reference if it is one (and the references that
 * names), to what is not a reference; nil when a reference names nothing. */
- (nullable id)resolve:(OASObject *)object;
/* Every object whose $ref names the pointer or something in it. */
- (NSArray<OASObject *> *)objectsReferringTo:(NSString *)pointer;
/* Every object in the tree, the document first, depth first. */
- (NSArray<OASObject *> *)allObjects;

#pragma mark Making and removing

/* The path item for a path, made when there is none. */
- (OASPathItem *)addPath:(NSString *)path;
- (void)removePath:(NSString *)path;
/* NO when the new path is taken. */
- (BOOL)renamePath:(NSString *)path to:(NSString *)newPath;

/* The components, made when there are none. */
- (OASComponents *)ensureComponents;
/* A component of a kind (schemas, responses, parameters, ...), made
 * empty when there is none of that name. */
- (OASObject *)addComponent:(NSString *)name kind:(NSString *)kind;
/* Removed; references to it stay, and name nothing until it is back. */
- (void)removeComponent:(NSString *)name kind:(NSString *)kind;
/* Renamed, and every reference to it with it. NO when the name is
 * taken, or there is none of that name. */
- (BOOL)renameComponent:(NSString *)name kind:(NSString *)kind to:(NSString *)newName;

@end

NS_ASSUME_NONNULL_END
