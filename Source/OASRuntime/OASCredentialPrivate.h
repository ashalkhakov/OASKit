#import "OASCredential.h"
#import "OASRuntimePrivate.h"

NS_ASSUME_NONNULL_BEGIN

@interface OASCredential (Private)
/* Several secrets set at once: NSNull removes one. */
- (void)setSecrets:(NSDictionary<NSString *, id> *)changes;
- (NSError *)missing:(NSString *)what;
@end

/* A field of a type's form; a choice, its first choice the default. */
OASRT_PRIVATE OASCredentialField *OASField(NSString *name, NSString *label, OASCredentialFieldKind kind, BOOL required, NSString *hint);
OASRT_PRIVATE OASCredentialField *OASChoiceField(NSString *name, NSString *label, NSString *hint, NSArray *choices,
                                                 NSArray *_Nullable titles);
/* User (needed) and password: Basic's and Digest's. */
OASRT_PRIVATE NSArray<OASCredentialField *> *OASUserAndPasswordFields(void);

OASRT_PRIVATE void OASAddQueryItem(NSMutableURLRequest *request, NSString *name, NSString *value);
OASRT_PRIVATE void OASAddCookie(NSMutableURLRequest *request, NSString *name, NSString *value);

NS_ASSUME_NONNULL_END
