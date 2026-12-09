#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/* The library's own C functions: not exported. */
#if defined(_WIN32)
#define OAS_PRIVATE
#else
#define OAS_PRIVATE __attribute__((visibility("hidden")))
#endif

/*
 * The carrier: the description's JSON or YAML as a tree of nodes, read once
 * when the document is opened, with where each node was in the text read.
 * The model's objects each keep the node they were read from; the writer
 * sets into the tree what changed in them, and writes the tree, copying
 * from the text read every node, entry and item that is as it was, so
 * comments and layout stay where nothing changed.
 */

typedef NS_ENUM(NSInteger, OASNodeKind) {
  OASNodeScalar,
  OASNodeMapping,
  OASNodeSequence
};

typedef NS_ENUM(NSInteger, OASScalarType) {
  OASScalarString,
  OASScalarNull,
  OASScalarBool,
  OASScalarInteger,
  OASScalarFloat
};

typedef NS_ENUM(NSInteger, OASScalarStyle) {
  OASScalarPlain,
  OASScalarSingleQuoted,
  OASScalarDoubleQuoted,
  OASScalarLiteral,
  OASScalarFolded
};

/* The text a tree was read from: where its lines start, and what a line
 * ends with. */
@interface OASSource : NSObject
- (instancetype)initWithText:(NSString *)text;
@property (nonatomic, readonly, copy) NSString *text;
@property (nonatomic, readonly, copy) NSString *newline;
/* 1-based. */
- (NSUInteger)lineOfIndex:(NSUInteger)index;
- (NSUInteger)columnOfIndex:(NSUInteger)index;
/* 0-based, as the writer indents. */
- (NSUInteger)indentOfIndex:(NSUInteger)index;
- (NSUInteger)lineStartOfIndex:(NSUInteger)index;
/* Where the line after the index's begins (the text's length on the last). */
- (NSUInteger)nextLineStartOfIndex:(NSUInteger)index;
@end

@class OASNode;

/* A mapping's key and value, or a sequence's item (no key). Immutable: a
 * changed value is a new entry. A block collection's entry read from the
 * text has the lines it was on: from its key or dash to the next one's
 * line, the comments after it included. */
@interface OASNodeEntry : NSObject
+ (instancetype)entryWithKey:(nullable OASNode *)key value:(OASNode *)value;
@property (nonatomic, readonly, strong, nullable) OASNode *key;
@property (nonatomic, readonly, strong) OASNode *value;
@property (nonatomic) NSRange range;
/* The comment lines just above its key or dash, which are about it; and
 * the comment after its value on the key's line. Kept when the entry is
 * written again. */
@property (nonatomic) NSRange comments;
@property (nonatomic) NSRange lineComment;
@property (nonatomic, readonly, nullable) NSString *keyText;
@end

@interface OASNode : NSObject

+ (instancetype)scalarWithText:(NSString *)text type:(OASScalarType)type;
+ (instancetype)mapping;
+ (instancetype)sequence;
/* A tree for a value: NSString, NSNumber, NSNull, OASMap, NSDictionary
 * (keys sorted), NSArray. */
+ (instancetype)nodeWithValue:(id)value;

@property (nonatomic, readonly) OASNodeKind kind;

/* Where it was read; nil and NSNotFound for a node made since. */
@property (nonatomic, strong, nullable) OASSource *source;
@property (nonatomic) NSRange range;
/* Where its first key, dash or character is: where an object read from it
 * is said to be. */
@property (nonatomic) NSUInteger start;
- (NSUInteger)position;
/* A block collection's comment lines before its first entry. */
@property (nonatomic) NSRange leadingRange;
/* Where its first entry's key or dash was. */
@property (nonatomic) NSUInteger column;
@property (nonatomic) BOOL flow;
@property (nonatomic) BOOL multiline;
/* A flow collection on one line written "{ a: 1 }", not "{a: 1}". */
@property (nonatomic) BOOL padded;
/* A copy an alias made of what its anchor names: as it was while it is. */
@property (nonatomic) BOOL fromAlias;
@property (nonatomic, copy, nullable) NSString *anchor;
@property (nonatomic, copy, nullable) NSString *tag;

/* A scalar's. */
@property (nonatomic, readonly, copy) NSString *text;
@property (nonatomic) OASScalarType scalarType;
@property (nonatomic) OASScalarStyle style;

/* A collection's. */
@property (nonatomic, copy) NSArray<OASNodeEntry *> *entries;
@property (nonatomic, readonly, copy) NSArray<OASNodeEntry *> *originalEntries;
/* After reading: the entries as they are now are those it was read with. */
- (void)keepAsOriginal;

- (nullable OASNodeEntry *)entryForKey:(NSString *)key;
- (nullable OASNode *)nodeForKey:(NSString *)key;
- (nullable OASNodeEntry *)originalEntryForKey:(NSString *)key;
- (BOOL)isOriginalEntry:(OASNodeEntry *)entry;

/* Its value: NSString, NSNumber, NSNull, OASMap, NSArray. */
- (id)plainValue;
- (BOOL)isBlockCollection;
- (BOOL)isBlockScalar;

/* As it was read, and all under it: its text can be copied. Answered once
 * per pass of the writer. */
- (BOOL)isCleanInPass:(NSUInteger)pass;
- (BOOL)isCopyableInPass:(NSUInteger)pass;

- (OASNode *)deepCopyFromAlias;

@end

/* Whether a number is a boolean: @YES, @NO, a JSON true or false. */
OAS_PRIVATE BOOL OASNumberIsBool(id number);

NS_ASSUME_NONNULL_END
