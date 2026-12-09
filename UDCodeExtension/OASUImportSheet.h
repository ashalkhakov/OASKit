#import <AppKit/AppKit.h>
#import <OASKit/OASImport.h>

NS_ASSUME_NONNULL_BEGIN

@class OASUService, OASUServices;

/* Requests imported (OASUImportSheet.xib): from a Postman, Insomnia or HAR
 * file (a Postman environment with it, the host or environment chosen), or
 * from a curl command, into a new service (its name, the folder its files
 * go to, whether the project keeps it) or, a curl command's, into a
 * service there is. */
@interface OASUImportSheet : NSObject <NSTextFieldDelegate, NSTextViewDelegate, NSTabViewDelegate>

- (nullable instancetype)initWithServices:(OASUServices *)services NS_DESIGNATED_INITIALIZER;
- (instancetype)init NS_UNAVAILABLE;
/* Done with the service imported into and what was imported; nil, nil when
 * cancelled. */
- (void)beginSheetForWindow:(nullable NSWindow *)window
                       done:(void (^)(OASUService *_Nullable service, OASImport *_Nullable import))done;

@property (nonatomic, readonly) NSWindow *sheet;
@property (nonatomic, weak, readonly) NSTabView *tabView;
@property (nonatomic, weak, readonly) NSTextField *fileField;
@property (nonatomic, weak, readonly) NSTextField *environmentField;
@property (nonatomic, weak, readonly) NSTextField *choiceLabel;
@property (nonatomic, weak, readonly) NSPopUpButton *choicePopup;
@property (nonatomic, weak, readonly) NSTextField *summaryLabel;
@property (nonatomic, readonly) NSTextView *curlTextView;
@property (nonatomic, weak, readonly) NSPopUpButton *targetPopup;
@property (nonatomic, weak, readonly) NSTextField *nameField;
@property (nonatomic, weak, readonly) NSTextField *folderField;
@property (nonatomic, weak, readonly) NSButton *projectCheckbox;
@property (nonatomic, weak, readonly) NSTextField *problemLabel;

/* The file and the environment typed, read again: the choice they ask
 * for, what they hold, the name suggested. */
- (void)readFile;
/* The collection typed (the file's with its environment, or the command's);
 * nil, the problem shown, when it does not read. */
- (nullable OASCollection *)typedCollection;
/* The service a curl command goes to; nil: a new one. */
- (nullable OASUService *)targetService;

- (IBAction)chooseFile:(nullable id)sender;
- (IBAction)chooseEnvironment:(nullable id)sender;
- (IBAction)choiceChosen:(nullable id)sender;
- (IBAction)targetChosen:(nullable id)sender;
- (IBAction)import:(nullable id)sender;
- (IBAction)cancel:(nullable id)sender;

@end

NS_ASSUME_NONNULL_END
