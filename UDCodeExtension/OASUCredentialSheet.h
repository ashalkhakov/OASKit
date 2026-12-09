#import <AppKit/AppKit.h>
#import <OASRuntime/OASRuntime.h>

NS_ASSUME_NONNULL_BEGIN

@class OASUCredentialFieldRow;

/* A credential added or edited (OASUCredentialSheet.xib): its name, its
 * type, and a form of its type's fields, a row each. It edits a draft:
 * nothing is kept until it is added or saved, its secrets then going to
 * the store given. Problems show once adding is tried, and follow what is
 * typed from then on. */
@interface OASUCredentialSheet : NSObject <NSTextFieldDelegate>

- (nullable instancetype)initWithCredential:(nullable OASCredential *)credential
                                secretStore:(id<OASSecretStoring>)store NS_DESIGNATED_INITIALIZER;
- (instancetype)init NS_UNAVAILABLE;
- (void)beginSheetForWindow:(nullable NSWindow *)window done:(void (^)(OASCredential *_Nullable credential))done;

@property (nonatomic, readonly) NSWindow *sheet;
@property (nonatomic, weak, readonly) NSTextField *nameField;
@property (nonatomic, weak, readonly) NSTextField *nameProblem;
@property (nonatomic, weak, readonly) NSPopUpButton *typePopup;
@property (nonatomic, weak, readonly) NSView *form;

/* The type chosen, and the rows of its fields. */
@property (nonatomic, readonly) Class credentialClass;
@property (nonatomic, readonly, copy) NSArray<OASUCredentialFieldRow *> *rows;
- (nullable OASUCredentialFieldRow *)rowForField:(NSString *)name;
/* The credential typed, its secrets in the store; nil, the problems shown,
 * when it is not complete. */
- (nullable OASCredential *)typedCredential;

- (IBAction)typeChosen:(nullable id)sender;
- (IBAction)save:(nullable id)sender;
- (IBAction)cancel:(nullable id)sender;

@end

/* A form's rows, laid from the top down. */
@interface OASUFormView : NSView
@end

NS_ASSUME_NONNULL_END
