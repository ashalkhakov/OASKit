#import "OASObject+Private.h"
#import "OASModel.h"
#import "OASDocument.h"
#import "OASProblem.h"

@implementation OASReader

static BOOL OASIsExtension(NSString *key)
{
  return [key hasPrefix:@"x-"];
}

static void OASProblemAt(NSMutableArray *problems, OASNode *node, NSString *message)
{
  OASSource *source = [node source];
  NSUInteger at = [node position];

  [problems addObject:[OASProblem problemWithMessage:message
                                            severity:OASProblemError
                                                line:source && at != NSNotFound ? [source lineOfIndex:at] : 0
                                              column:source && at != NSNotFound ? [source columnOfIndex:at] : 0]];
}

+ (OASObject *)objectOfClass:(Class)objectClass node:(OASNode *)node owner:(OASObject *)owner problems:(NSMutableArray *)problems
{
  OASObject *object = [objectClass newInDocument:[owner document]];

  [object setOwner:owner];
  [self readObject:object fromNode:node problems:problems];
  return object;
}

+ (id)valueOfNode:(OASNode *)node field:(OASField *)field owner:(OASObject *)owner problems:(NSMutableArray *)problems
{
  NSString *key = [field key];

  switch ([field kind])
    {
    case OASFieldString:
      if ([node kind] != OASNodeScalar)
        {
          OASProblemAt(problems, node, [NSString stringWithFormat:@"'%@' should be a string", key]);
          return nil;
        }
      return [node scalarType] == OASScalarNull ? nil : [node text];
    case OASFieldBool:
      if ([node kind] != OASNodeScalar || [node scalarType] != OASScalarBool)
        {
          OASProblemAt(problems, node, [NSString stringWithFormat:@"'%@' should be true or false", key]);
          return nil;
        }
      return [node plainValue];
    case OASFieldNumber:
      if ([node kind] != OASNodeScalar || ([node scalarType] != OASScalarInteger && [node scalarType] != OASScalarFloat))
        {
          OASProblemAt(problems, node, [NSString stringWithFormat:@"'%@' should be a number", key]);
          return nil;
        }
      return [node plainValue];
    case OASFieldValue:
      return [node plainValue];
    case OASFieldObject:
      if ([node kind] != OASNodeMapping
          && !([field objectClass] == [OASSchema class] && [node kind] == OASNodeScalar && [node scalarType] == OASScalarBool))
        {
          OASProblemAt(problems, node, [NSString stringWithFormat:@"'%@' should be an object", key]);
          return nil;
        }
      return [self objectOfClass:[field objectClass] node:node owner:owner problems:problems];
    case OASFieldList:
      {
        NSMutableArray *list = [NSMutableArray array];

        if ([node kind] != OASNodeSequence)
          {
            OASProblemAt(problems, node, [NSString stringWithFormat:@"'%@' should be an array", key]);
            return nil;
          }
        for (OASNodeEntry *entry in [node entries])
          {
            OASNode *item = [entry value];

            if ([item kind] != OASNodeMapping
                && !([field objectClass] == [OASSchema class] && [item kind] == OASNodeScalar && [item scalarType] == OASScalarBool))
              {
                OASProblemAt(problems, item, [NSString stringWithFormat:@"each of '%@' should be an object", key]);
                return nil;
              }
            [list addObject:[self objectOfClass:[field objectClass] node:item owner:owner problems:problems]];
          }
        return list;
      }
    case OASFieldMap:
    case OASFieldExtensibleMap:
    case OASFieldEntries:
      {
        NSMutableArray *keys = [NSMutableArray array], *objects = [NSMutableArray array];
        BOOL entries = [field kind] == OASFieldEntries;

        if ([node kind] != OASNodeMapping)
          {
            OASProblemAt(problems, node, [NSString stringWithFormat:@"'%@' should be an object", key]);
            return nil;
          }
        for (OASNodeEntry *entry in [node entries])
          {
            NSString *name = [entry keyText];
            OASNode *item = [entry value];

            if (([field kind] != OASFieldMap && OASIsExtension(name))
                || (entries && [[owner class] fieldForKey:name] != nil))
              continue;
            if ([item kind] != OASNodeMapping
                && !([field objectClass] == [OASSchema class] && [item kind] == OASNodeScalar && [item scalarType] == OASScalarBool))
              {
                OASProblemAt(problems, item, [NSString stringWithFormat:@"'%@' should be an object", name]);
                return nil;
              }
            [keys addObject:name];
            [objects addObject:[self objectOfClass:[field objectClass] node:item owner:owner problems:problems]];
          }
        return [OASMap mapWithObjects:objects forKeys:keys];
      }
    }
  return nil;
}

+ (void)readObject:(OASObject *)object fromNode:(OASNode *)node problems:(NSMutableArray *)problems
{
  NSMutableSet *unread = [NSMutableSet set];

  [object setNode:node];
  if ([object isKindOfClass:[OASSchema class]] && [node kind] == OASNodeScalar)
    {
      [object setValue:[node plainValue] forKey:@"booleanSchema"];
      [object setChanged:NO];
      return;
    }
  if ([node kind] != OASNodeMapping)
    {
      OASProblemAt(problems, node, @"an object was expected");
      [object setChanged:NO];
      return;
    }
  for (OASField *field in [[object class] fields])
    {
      OASNode *valueNode = [field kind] == OASFieldEntries ? node : [node nodeForKey:[field key]];
      id value;

      if (valueNode == nil)
        continue;
      value = [self valueOfNode:valueNode field:field owner:object problems:problems];
      if (value == nil)
        [unread addObject:[field key]];
      [object setValue:value forKey:[field name]];
    }
  [object setUnreadKeys:unread];
  [object setChanged:NO];
}

@end
