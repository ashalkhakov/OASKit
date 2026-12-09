#import "OASObject.h"
#import "OASNode.h"

NS_ASSUME_NONNULL_BEGIN

@interface OASField ()
+ (instancetype)fieldWithKey:(NSString *)key name:(NSString *)name kind:(OASFieldKind)kind objectClass:(nullable Class)objectClass;
@end

/* A class's fields, written once. */
#define OAS_FIELD(KEY, NAME, KIND, CLASS) [OASField fieldWithKey:KEY name:NAME kind:KIND objectClass:CLASS]

@interface OASObject ()
- (instancetype)initWithDocument:(OASDocument *)document;
/* Its fields as its class declares them; +fields caches them. */
+ (NSArray<OASField *> *)declaredFields;
/* The carrier node it was read from or written to. */
@property (nonatomic, strong, nullable) OASNode *node;
/* To be written: changed since it was last written. */
@property (nonatomic) BOOL changed;
- (void)setOwner:(nullable OASObject *)owner;
/* The keys of fields that could not be read: the writer leaves them in the
 * text until they are set. */
@property (nonatomic, copy, nullable) NSSet<NSString *> *unreadKeys;
/* The objects a field's value holds. */
+ (NSArray<OASObject *> *)objectsInValue:(nullable id)value field:(OASField *)field;
@end

/* The writer: the objects into the carrier where they changed, and the
 * carrier into text. */
@interface OASWriter : NSObject
+ (NSString *)textOfDocument:(OASDocument *)document
                        root:(OASNode *_Nullable *_Nonnull)root
                      source:(nullable OASSource *)source
                      indent:(NSUInteger)indent;
/* A value (as OASNode's nodeWithValue: takes) as JSON, indented by two. */
+ (NSString *)JSONTextOfValue:(id)value;
@end

/* The reader: the carrier into objects. */
@interface OASReader : NSObject
+ (void)readObject:(OASObject *)object fromNode:(OASNode *)node problems:(NSMutableArray *)problems;
@end

NS_ASSUME_NONNULL_END
