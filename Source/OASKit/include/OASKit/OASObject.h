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

@end

NS_ASSUME_NONNULL_END
