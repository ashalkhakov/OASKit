#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/*
 * An immutable dictionary that keeps its keys in order: a JSON object as
 * the description has it (paths, properties, responses), whose order is the
 * author's. Two maps are equal when they have the same keys in the same
 * order and equal values.
 */
@interface OASMap<KeyType, ObjectType> : NSObject <NSCopying, NSFastEnumeration>

+ (instancetype)map;
+ (instancetype)mapWithObjects:(NSArray<ObjectType> *)objects forKeys:(NSArray<KeyType> *)keys;

@property (nonatomic, readonly) NSUInteger count;
@property (nonatomic, readonly, copy) NSArray<KeyType> *keys;
@property (nonatomic, readonly, copy) NSArray<ObjectType> *objects;

- (nullable ObjectType)objectForKey:(KeyType)key;
- (nullable ObjectType)objectForKeyedSubscript:(KeyType)key;
- (NSUInteger)indexOfKey:(KeyType)key;

/* A map with the key set to the object: in its place when it is there,
 * last when it is not. */
- (instancetype)mapBySettingObject:(ObjectType)object forKey:(KeyType)key;
- (instancetype)mapByInsertingObject:(ObjectType)object forKey:(KeyType)key atIndex:(NSUInteger)index;
- (instancetype)mapByRemovingKey:(KeyType)key;
/* The key renamed in its place; the same map when it is not there. */
- (instancetype)mapByRenamingKey:(KeyType)key to:(KeyType)newKey;

- (void)enumerateKeysAndObjectsUsingBlock:(void (NS_NOESCAPE ^)(KeyType key, ObjectType object, BOOL *stop))block;

@end

NS_ASSUME_NONNULL_END
