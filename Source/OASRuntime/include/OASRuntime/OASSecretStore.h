#import <OASRuntime/OASRuntimeDefines.h>

NS_ASSUME_NONNULL_BEGIN

/* Where credentials' secrets are kept: by account, a credential's
 * identifier. Nil: none kept. Set nil: forgotten. */
@protocol OASSecretStoring <NSObject>
- (nullable NSDictionary<NSString *, NSString *> *)secretsForAccount:(NSString *)account;
- (BOOL)setSecrets:(nullable NSDictionary<NSString *, NSString *> *)secrets forAccount:(NSString *)account;
@end

/* The system's: the Keychain (a generic password of the service name); on
 * GNUstep, a property list only the user can read (0600), Application
 * Support/<service name>/Secrets.plist. */
@interface OASSecretStore : NSObject <OASSecretStoring>
- (instancetype)initWithServiceName:(NSString *)serviceName NS_DESIGNATED_INITIALIZER;
- (instancetype)init NS_UNAVAILABLE;
@property (nonatomic, readonly, copy) NSString *serviceName;
@end

/* Kept in memory only, for as long as the process runs. */
@interface OASMemorySecretStore : NSObject <OASSecretStoring>
@end

NS_ASSUME_NONNULL_END
