#import "OASMap.h"

@implementation OASMap
{
  NSArray *_keys;
  NSArray *_objects;
  NSDictionary *_index;
}

+ (instancetype)map
{
  return [[self alloc] initWithObjects:@[] keys:@[]];
}

+ (instancetype)mapWithObjects:(NSArray *)objects forKeys:(NSArray *)keys
{
  return [[self alloc] initWithObjects:objects keys:keys];
}

- (instancetype)initWithObjects:(NSArray *)objects keys:(NSArray *)keys
{
  NSParameterAssert([objects count] == [keys count]);
  if ((self = [super init]) != nil)
    {
      NSMutableDictionary *index = [NSMutableDictionary dictionaryWithCapacity:[keys count]];
      NSMutableArray *uniqueKeys = [NSMutableArray arrayWithCapacity:[keys count]];
      NSMutableArray *uniqueObjects = [NSMutableArray arrayWithCapacity:[keys count]];
      NSUInteger i;

      for (i = 0; i < [keys count]; i++)
        {
          id key = [keys objectAtIndex:i];
          NSNumber *at = [index objectForKey:key];

          if (at != nil)
            {
              [uniqueObjects replaceObjectAtIndex:[at unsignedIntegerValue] withObject:[objects objectAtIndex:i]];
              continue;
            }
          [index setObject:@([uniqueKeys count]) forKey:key];
          [uniqueKeys addObject:key];
          [uniqueObjects addObject:[objects objectAtIndex:i]];
        }
      _keys = [uniqueKeys copy];
      _objects = [uniqueObjects copy];
      _index = [index copy];
    }
  return self;
}

- (id)copyWithZone:(NSZone *)zone
{
  return self;
}

- (NSUInteger)count
{
  return [_keys count];
}

- (NSArray *)keys
{
  return _keys;
}

- (NSArray *)objects
{
  return _objects;
}

- (id)objectForKey:(id)key
{
  NSNumber *at = [_index objectForKey:key];

  return at == nil ? nil : [_objects objectAtIndex:[at unsignedIntegerValue]];
}

- (id)objectForKeyedSubscript:(id)key
{
  return [self objectForKey:key];
}

- (NSUInteger)indexOfKey:(id)key
{
  NSNumber *at = [_index objectForKey:key];

  return at == nil ? NSNotFound : [at unsignedIntegerValue];
}

- (instancetype)mapBySettingObject:(id)object forKey:(id)key
{
  NSUInteger at = [self indexOfKey:key];
  NSMutableArray *objects = [_objects mutableCopy];

  if (at == NSNotFound)
    {
      [objects addObject:object];
      return [[[self class] alloc] initWithObjects:objects keys:[_keys arrayByAddingObject:key]];
    }
  [objects replaceObjectAtIndex:at withObject:object];
  return [[[self class] alloc] initWithObjects:objects keys:_keys];
}

- (instancetype)mapByInsertingObject:(id)object forKey:(id)key atIndex:(NSUInteger)index
{
  OASMap *without = [self mapByRemovingKey:key];
  NSMutableArray *keys = [without->_keys mutableCopy];
  NSMutableArray *objects = [without->_objects mutableCopy];

  index = MIN(index, [keys count]);
  [keys insertObject:key atIndex:index];
  [objects insertObject:object atIndex:index];
  return [[[self class] alloc] initWithObjects:objects keys:keys];
}

- (instancetype)mapByRemovingKey:(id)key
{
  NSUInteger at = [self indexOfKey:key];
  NSMutableArray *keys, *objects;

  if (at == NSNotFound)
    return self;
  keys = [_keys mutableCopy];
  objects = [_objects mutableCopy];
  [keys removeObjectAtIndex:at];
  [objects removeObjectAtIndex:at];
  return [[[self class] alloc] initWithObjects:objects keys:keys];
}

- (instancetype)mapByRenamingKey:(id)key to:(id)newKey
{
  NSUInteger at = [self indexOfKey:key];
  NSMutableArray *keys;

  if (at == NSNotFound || [key isEqual:newKey])
    return self;
  keys = [_keys mutableCopy];
  [keys replaceObjectAtIndex:at withObject:newKey];
  return [[[self class] alloc] initWithObjects:_objects keys:keys];
}

- (void)enumerateKeysAndObjectsUsingBlock:(void (NS_NOESCAPE ^)(id, id, BOOL *))block
{
  BOOL stop = NO;
  NSUInteger i;

  for (i = 0; i < [_keys count] && !stop; i++)
    block([_keys objectAtIndex:i], [_objects objectAtIndex:i], &stop);
}

- (NSUInteger)countByEnumeratingWithState:(NSFastEnumerationState *)state
                                  objects:(id __unsafe_unretained [])buffer
                                    count:(NSUInteger)len
{
  return [_keys countByEnumeratingWithState:state objects:buffer count:len];
}

- (BOOL)isEqual:(id)other
{
  if (other == self)
    return YES;
  if (![other isKindOfClass:[OASMap class]])
    return NO;
  return [_keys isEqualToArray:((OASMap *)other)->_keys] && [_objects isEqualToArray:((OASMap *)other)->_objects];
}

- (NSUInteger)hash
{
  return [_keys hash];
}

- (NSString *)description
{
  NSMutableString *s = [NSMutableString stringWithString:@"{"];
  NSUInteger i;

  for (i = 0; i < [_keys count]; i++)
    [s appendFormat:@"%@%@ = %@", i ? @"; " : @" ", [_keys objectAtIndex:i], [_objects objectAtIndex:i]];
  [s appendString:@" }"];
  return s;
}

@end
