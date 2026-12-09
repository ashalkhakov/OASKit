#import <AppKit/AppKit.h>
#import <OASRuntime/OASRuntime.h>

NS_ASSUME_NONNULL_BEGIN

/* A credential added or edited (OASUCredentialSheet.xib): its name, its
 * type, and a row for each setting and secret of its type, secrets typed
 * hidden. What it makes keeps its identifier; its secrets go to the store
 * given when it is saved. */
@interface OASUCredentialSheet : NSObject <NSTableViewDataSource, NSTableViewDelegate>

- (nullable instancetype)initWithCredential:(nullable OASCredential *)credential
                                secretStore:(id<OASSecretStoring>)store NS_DESIGNATED_INITIALIZER;
- (instancetype)init NS_UNAVAILABLE;
- (void)beginSheetForWindow:(nullable NSWindow *)window done:(void (^)(OASCredential *_Nullable credential))done;

@property (nonatomic, readonly) NSWindow *sheet;
@property (nonatomic, weak, readonly) NSTextField *nameField;
@property (nonatomic, weak, readonly) NSPopUpButton *typePopup;
@property (nonatomic, weak, readonly) NSTableView *settingsTable;
@property (nonatomic, weak, readonly) NSTextField *problemLabel;

/* The type chosen, and what is typed for each of its settings and
 * secrets. */
@property (nonatomic, readonly) Class credentialClass;
- (void)setValue:(nullable NSString *)value forRow:(NSString *)name;
/* The credential typed, its secrets in the store; nil, the problem shown,
 * when it is not complete. */
- (nullable OASCredential *)typedCredential;

- (IBAction)typeChosen:(nullable id)sender;
- (IBAction)save:(nullable id)sender;
- (IBAction)cancel:(nullable id)sender;

@end

NS_ASSUME_NONNULL_END
