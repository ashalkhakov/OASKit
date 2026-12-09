#import <AppKit/AppKit.h>

NS_ASSUME_NONNULL_BEGIN

@class UDCodeDocument, OASUServices, OASURequestFile;

/* An .oasreq document's tab (OASUBuilder.xib): its request built from its
 * service's description: the service and the operation chosen, a value
 * for each of its parameters, the body's media type and text. The request
 * line shows the URL it makes (or why it makes none); Execute (Editor >
 * Run, ⌘↩) sends it, Show curl and Copy curl give it as curl. What is
 * chosen and typed is written to the document's text as one edit, so the
 * text's undo undoes it; text typed in its text tab is read back. */
@interface OASUBuilderViewController : NSViewController <NSTableViewDataSource, NSTableViewDelegate, NSTextViewDelegate>

- (instancetype)initWithServices:(OASUServices *)services document:(UDCodeDocument *)document NS_DESIGNATED_INITIALIZER;
- (instancetype)initWithNibName:(nullable NSNibName)name bundle:(nullable NSBundle *)bundle NS_UNAVAILABLE;
- (instancetype)initWithCoder:(NSCoder *)coder NS_UNAVAILABLE;
@property (nonatomic, weak, readonly) OASUServices *services;
@property (nonatomic, readonly, strong) UDCodeDocument *document;

@property (nonatomic, weak, readonly) NSPopUpButton *servicePopup;
@property (nonatomic, weak, readonly) NSPopUpButton *operationPopup;
@property (nonatomic, weak, readonly) NSTextField *requestLabel;
@property (nonatomic, weak, readonly) NSButton *executeButton;
@property (nonatomic, weak, readonly) NSTableView *parametersTable;
@property (nonatomic, weak, readonly) NSPopUpButton *mediaTypePopup;
@property (nonatomic, readonly) NSTextView *bodyView;

/* The request as the document's text says, as edited. */
@property (nonatomic, readonly, copy) OASURequestFile *file;
/* The text read again. */
- (void)read;
/* The request written as the text, now. */
- (void)write;
/* The request as curl; nil when it makes none. */
- (nullable NSString *)curl;

- (IBAction)serviceChosen:(nullable id)sender;
- (IBAction)operationChosen:(nullable id)sender;
- (IBAction)mediaTypeChosen:(nullable id)sender;
- (IBAction)execute:(nullable id)sender;
- (IBAction)showCurl:(nullable id)sender;
- (IBAction)copyCurl:(nullable id)sender;

@end

NS_ASSUME_NONNULL_END
