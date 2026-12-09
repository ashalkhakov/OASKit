#import "OASImport.h"
#import "OASNode.h"

NS_ASSUME_NONNULL_BEGIN

/* An import's error, in OASErrorDomain. */
OAS_PRIVATE NSError *OASImportError(NSString *format, ...) NS_FORMAT_FUNCTION(1, 2);
/* A string, a number or a boolean as text; nil for anything else. */
OAS_PRIVATE NSString *_Nullable OASImportString(id _Nullable value);
/* A header's value among pairs, its name in any case. */
OAS_PRIVATE NSString *_Nullable OASImportHeader(NSArray<NSArray<NSString *> *> *pairs, NSString *name);
/* A query's pairs, percent-decoded. */
OAS_PRIVATE NSArray<NSArray<NSString *> *> *OASImportQueryPairs(NSString *query);
/* JSON text as values whose objects keep their keys' order (OASMap); nil
 * when it is not JSON. */
OAS_PRIVATE id _Nullable OASImportJSONValue(NSString *text);

/* The readers' lists of what a file asks to choose. */
OAS_PRIVATE NSArray<NSString *> *OASHARHosts(NSData *data);
OAS_PRIVATE NSArray<NSString *> *OASInsomniaEnvironments(NSData *data);

NS_ASSUME_NONNULL_END
