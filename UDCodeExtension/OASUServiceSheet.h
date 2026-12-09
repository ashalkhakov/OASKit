#import <AppKit/AppKit.h>

NS_ASSUME_NONNULL_BEGIN

@class OASUService, OASUServices;

/* A service added or edited (OASUServiceSheet.xib): its name, its
 * description, where it is served (the description's first server when
 * left empty), the credential each of the description's security schemes
 * is filled by, and whether the project keeps it. */
@interface OASUServiceSheet : NSObject <NSTableViewDataSource, NSTableViewDelegate>

- (nullable instancetype)initWithService:(nullable OASUService *)service services:(OASUServices *)services NS_DESIGNATED_INITIALIZER;
- (instancetype)init NS_UNAVAILABLE;
- (void)beginSheetForWindow:(nullable NSWindow *)window done:(void (^)(OASUService *_Nullable service))done;

@property (nonatomic, readonly) NSWindow *sheet;
@property (nonatomic, weak, readonly) NSTextField *nameField;
@property (nonatomic, weak, readonly) NSTextField *descriptionField;
@property (nonatomic, weak, readonly) NSTextField *baseURLField;
@property (nonatomic, weak, readonly) NSTableView *credentialsTable;
@property (nonatomic, weak, readonly) NSButton *projectCheckbox;
@property (nonatomic, weak, readonly) NSTextField *problemLabel;

/* The description's security schemes, read again from the path typed. */
@property (nonatomic, readonly, copy) NSArray<NSString *> *schemeNames;
- (void)readSchemes;
/* The credential chosen for a scheme; nil: none. */
- (void)setCredentialName:(nullable NSString *)name forScheme:(NSString *)scheme;
/* The service typed; nil, the problem shown, when it is not complete. */
- (nullable OASUService *)typedService;

- (IBAction)chooseDescription:(nullable id)sender;
- (IBAction)save:(nullable id)sender;
- (IBAction)cancel:(nullable id)sender;

@end

NS_ASSUME_NONNULL_END
