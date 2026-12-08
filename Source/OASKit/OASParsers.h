#import <Foundation/Foundation.h>
#import "OASNode.h"

NS_ASSUME_NONNULL_BEGIN

@class OASProblem;

/* Text into the carrier: a tree of nodes, each with where it was in the
 * source. Nil, with the problems, when the text cannot be read; the indent
 * is the source's step, for what the writer writes into it. */
@interface OASYAMLParser : NSObject
+ (nullable OASNode *)rootOfSource:(OASSource *)source
                          problems:(NSMutableArray<OASProblem *> *)problems
                            indent:(NSUInteger *)indent;
@end

@interface OASJSONParser : NSObject
+ (nullable OASNode *)rootOfSource:(OASSource *)source
                          problems:(NSMutableArray<OASProblem *> *)problems
                            indent:(NSUInteger *)indent;
@end

/* What a plain YAML scalar is, by YAML 1.2's core schema. */
OAS_PRIVATE OASScalarType OASPlainScalarType(NSString *text);

NS_ASSUME_NONNULL_END
