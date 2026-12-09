#import <Foundation/Foundation.h>
#import <OASKit/OASDefines.h>
#import <OASKit/OASJournal.h>

NS_ASSUME_NONNULL_BEGIN

@class OASDocument, OASMap;

typedef NS_ENUM(NSInteger, OASFieldKind) {
  /* NSString. */
  OASFieldString,
  /* NSNumber, a boolean. */
  OASFieldBool,
  /* NSNumber. */
  OASFieldNumber,
  /* Any JSON value: NSString, NSNumber, NSNull, OASMap, NSArray. */
  OASFieldValue,
  /* An object of the field's class. */
  OASFieldObject,
  /* NSArray of objects of the field's class. */
  OASFieldList,
  /* OASMap of objects of the field's class, by name. */
  OASFieldMap,
  /* The same, in a JSON object that may also have x- extensions (Paths,
   * Responses), which are not its entries. */
  OASFieldExtensibleMap,
  /* The object's own keys, other than its other fields and x-
   * extensions: OASMap of objects of the field's class (a Callback's
   * expressions). */
  OASFieldEntries
};

/* One of what an object of the description has: its key in the JSON, the
 * property that holds it, and what it holds. */
@interface OASField : NSObject
@property (nonatomic, readonly, copy) NSString *key;
@property (nonatomic, readonly, copy) NSString *name;
@property (nonatomic, readonly) OASFieldKind kind;
@property (nonatomic, readonly, nullable) Class objectClass;
/* An object, a list or a map of them. */
@property (nonatomic, readonly) BOOL holdsObjects;
@end

/*
 * An object of an OpenAPI description: Info, a Path Item, an Operation, a
 * Schema. Its values are properties named for its fields (+fields), set
 * through -setValue:forField:, which records the change for undo while the
 * document's journal records and marks it to be written. Its own objects
 * know it as their owner.
 */
@interface OASObject : NSObject <OASJournalElement>

/* One not yet in the document's tree: set it into a field to put it
 * there. */
+ (instancetype)newInDocument:(OASDocument *)document;

/* Its fields, in the order the specification lists them. */
+ (NSArray<OASField *> *)fields;
+ (nullable OASField *)fieldNamed:(NSString *)name;
+ (nullable OASField *)fieldForKey:(NSString *)key;

@property (nonatomic, readonly, weak) OASDocument *document;
@property (nonatomic, readonly, weak, nullable) OASObject *owner;

- (nullable id)valueForField:(NSString *)name;
- (void)setValue:(nullable id)value forField:(NSString *)name;

/* Where it was read: 1-based; 0 for one made since. */
@property (nonatomic, readonly) NSUInteger line;
@property (nonatomic, readonly) NSUInteger column;

/* Where it is in the document, as a JSON Pointer fragment
 * ("#/components/schemas/Pet"); nil while it is not in the tree. */
- (nullable NSString *)pointer;

/* The objects it holds directly, in field order. */
- (NSArray<OASObject *> *)children;

/* The owner's field that holds it, and its key there when that is a map;
 * nil when it has no owner. */
- (nullable OASField *)fieldInOwner;
- (nullable NSString *)keyInOwner;

/* What the specification calls its kind: Path Item, Schema. */
+ (NSString *)kindName;
/* It in a line: where it refers to, else its summary, title, type or the
 * first line of its description; nil when it has none of them. */
- (nullable NSString *)synopsis;

/* What it is called where it is: its key in a map; in a list its name (a
 * parameter's, a tag's) or URL (a server's), else its place; else its
 * field's key. */
- (NSString *)label;

/* Its fields an object can be added to: an object field that is empty, a
 * list, a map. */
- (NSArray<OASField *> *)addableFields;
/* A new object in the field: the field's object, the list's last, or the
 * map's under a key of its own ("new", "/new" for a path; numbered when
 * taken). */
- (OASObject *)addObjectInField:(NSString *)name;

/* Whether it is in an owner it can be taken out of. */
- (BOOL)isRemovable;
/* Takes it out of its owner: the field emptied, or the list or map
 * without it. */
- (void)remove;
/* A map entry given a new key in its place; NO when it is not one, or the
 * key is taken. A component's references, and a path's, follow it. */
- (BOOL)renameTo:(NSString *)key;

@end

NS_ASSUME_NONNULL_END
