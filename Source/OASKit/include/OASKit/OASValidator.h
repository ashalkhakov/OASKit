#import <OASKit/OASDocument.h>

NS_ASSUME_NONNULL_BEGIN

/*
 * What the specification asks of a description that its objects can say
 * is wrong: the fields it requires, operation ids used once, path
 * parameters declared for each template, references that name something,
 * security requirements that name a scheme. Each problem names the object
 * it is about, and where it was read.
 */
@interface OASValidator : NSObject
+ (NSArray<OASProblem *> *)problemsInDocument:(OASDocument *)document;
@end

NS_ASSUME_NONNULL_END
