#import <OASRuntime/OASRuntimeDefines.h>

NS_ASSUME_NONNULL_BEGIN

/* JSON values read as what a generated model holds, and written back. A
 * reading function answers nil, and why (where: the value's path, as
 * Pet.tags[2]), for a value of another kind. */
OASRUNTIME_EXPORT NSString *_Nullable OASJSONString(id value, NSString *where, NSError **error);
OASRUNTIME_EXPORT NSNumber *_Nullable OASJSONNumber(id value, NSString *where, NSError **error);
OASRUNTIME_EXPORT NSNumber *_Nullable OASJSONBool(id value, NSString *where, NSError **error);
/* RFC 3339's date-time: 2026-12-08T10:30:00Z, with a fraction, with an offset. */
OASRUNTIME_EXPORT NSDate *_Nullable OASJSONDate(id value, NSString *where, NSError **error);
OASRUNTIME_EXPORT NSData *_Nullable OASJSONBase64(id value, NSString *where, NSError **error);
OASRUNTIME_EXPORT NSDictionary *_Nullable OASJSONObject(id value, NSString *where, NSError **error);
OASRUNTIME_EXPORT NSArray *_Nullable OASJSONArray(id value, NSString *where, NSError **error,
                                                  id _Nullable (^item)(id value, NSString *where, NSError **error));
OASRUNTIME_EXPORT NSDictionary *_Nullable OASJSONMap(id value, NSString *where, NSError **error,
                                                     id _Nullable (^item)(id value, NSString *where, NSError **error));
/* The error for a required value that is not there. */
OASRUNTIME_EXPORT NSError *OASJSONMissing(NSString *where);

OASRUNTIME_EXPORT NSString *OASJSONDateText(NSDate *date);
OASRUNTIME_EXPORT NSString *OASJSONBase64Text(NSData *data);
OASRUNTIME_EXPORT NSArray *OASJSONMapArray(NSArray *array, id (^item)(id value));
OASRUNTIME_EXPORT NSDictionary *OASJSONMapValues(NSDictionary *dictionary, id (^item)(id value));

NS_ASSUME_NONNULL_END
