#import "OASCredential.h"
#import "OASRuntimePrivate.h"

NS_ASSUME_NONNULL_BEGIN

@interface OASCredential (Private)
/* Several secrets set at once: NSNull removes one. */
- (void)setSecrets:(NSDictionary<NSString *, id> *)changes;
- (NSError *)missing:(NSString *)what;
@end

OASRT_PRIVATE void OASAddQueryItem(NSMutableURLRequest *request, NSString *name, NSString *value);
OASRT_PRIVATE void OASAddCookie(NSMutableURLRequest *request, NSString *name, NSString *value);

NS_ASSUME_NONNULL_END
