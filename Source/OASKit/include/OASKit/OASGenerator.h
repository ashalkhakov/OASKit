#import <OASKit/OASDocument.h>
#import <OASKit/OASProblem.h>

NS_ASSUME_NONNULL_BEGIN

/* A description's Objective-C client: one header and one implementation
 * with a model class per object schema (its properties read from JSON and
 * written back) and a client class with methods per operation, over
 * OASRuntime. What it cannot generate in full is a problem, and then it
 * generates nothing. */
@interface OASGenerator : NSObject

/* name: the files' (Name.h, Name.m) and, made a type name, the client's
 * (<prefix><Name>Client). */
- (instancetype)initWithDocument:(OASDocument *)document name:(NSString *)name prefix:(NSString *)prefix NS_DESIGNATED_INITIALIZER;
- (instancetype)init NS_UNAVAILABLE;

@property (nonatomic, readonly) NSString *name;
@property (nonatomic, readonly) NSString *prefix;
@property (nonatomic, readonly) NSString *clientClassName;

/* YES with the header and implementation made; NO with the problems. */
- (BOOL)generate;
@property (nonatomic, readonly, copy, nullable) NSString *header;
@property (nonatomic, readonly, copy, nullable) NSString *implementation;
@property (nonatomic, readonly, copy) NSArray<OASProblem *> *problems;

/* Text as a type name: its words, each capitalized, joined (pet-store → PetStore). */
+ (NSString *)typeNameOf:(NSString *)text;
@end

NS_ASSUME_NONNULL_END
