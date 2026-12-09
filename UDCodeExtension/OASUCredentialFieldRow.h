#import <AppKit/AppKit.h>
#import <OASRuntime/OASRuntime.h>

NS_ASSUME_NONNULL_BEGIN

/* One field of a credential in a form (OASUCredentialField.xib, a row for
 * each kind of field): its label, ✱ before it when it is needed, the
 * control its kind is entered with, its hint as the control's placeholder
 * and tooltip, and its problem in red under it. What is entered goes to the
 * credential at once. */
@interface OASUCredentialFieldRow : NSObject <NSTextFieldDelegate, NSTextViewDelegate, NSTableViewDataSource, NSTableViewDelegate>

- (nullable instancetype)initWithField:(OASCredentialField *)field credential:(OASCredential *)credential NS_DESIGNATED_INITIALIZER;
- (instancetype)init NS_UNAVAILABLE;

@property (nonatomic, readonly) OASCredentialField *field;
@property (nonatomic, readonly) NSView *view;
@property (nonatomic, readonly) NSTextField *label;
/* A line's text field, a number's, a choice's popup; nil for the others. */
@property (nonatomic, readonly, nullable) NSControl *control;
@property (nonatomic, readonly, nullable) NSTextView *textView;
@property (nonatomic, readonly, nullable) NSTableView *headersTable;
/* A file's: what is chosen. */
@property (nonatomic, readonly, nullable) NSTextField *fileStatus;
@property (nonatomic, readonly) NSTextField *problemLabel;
/* Told after each change of the value. */
@property (nonatomic, copy, nullable) void (^changed)(OASUCredentialFieldRow *row);

/* The height it needs, its problem shown or not. */
- (CGFloat)height;
- (void)showProblem:(nullable NSString *)problem;

/* A file's contents chosen, or none. */
- (void)setFileContents:(nullable NSData *)contents;

- (IBAction)controlChanged:(nullable id)sender;
- (IBAction)chooseFile:(nullable id)sender;
- (IBAction)clearFile:(nullable id)sender;
- (IBAction)addHeader:(nullable id)sender;
- (IBAction)removeHeader:(nullable id)sender;

@end

NS_ASSUME_NONNULL_END
