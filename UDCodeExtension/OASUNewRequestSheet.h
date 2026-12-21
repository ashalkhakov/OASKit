#import <AppKit/AppKit.h>

NS_ASSUME_NONNULL_BEGIN

@class OASOperation, OASUService, OASUServices;

/* File › New › File from Template…'s Request options (OASUNewRequestSheet.xib),
 * as Xcode's "Choose options for your new file": the window's service and
 * one of its operations. A window without services adds one here
 * (OASUServiceSheet). */
@interface OASUNewRequestSheet : NSObject

/* Its service chosen to start with; nil: the first. */
- (nullable instancetype)initWithServices:(OASUServices *)services service:(nullable OASUService *)service NS_DESIGNATED_INITIALIZER;
- (instancetype)init NS_UNAVAILABLE;
/* done: the service and operation chosen, or nils when cancelled or gone
 * back. */
- (void)beginSheetForWindow:(nullable NSWindow *)window
                       done:(void (^)(OASUService *_Nullable service, OASOperation *_Nullable operation))done;

/* Previous (Xcode's): run after the sheet ends, to go back to the template
 * chooser; nil: no Previous. */
@property (nonatomic, copy, nullable) void (^previous)(void);

@property (nonatomic, readonly) NSWindow *sheet;
@property (nonatomic, weak, readonly) NSPopUpButton *servicePopup;
@property (nonatomic, weak, readonly) NSPopUpButton *operationPopup;
@property (nonatomic, weak, readonly) NSTextField *problemLabel;
@property (nonatomic, weak, readonly) NSButton *createButton;
@property (nonatomic, weak, readonly) NSButton *previousButton;

@property (nonatomic, readonly, nullable) OASUService *chosenService;
@property (nonatomic, readonly, nullable) OASOperation *chosenOperation;
/* The service chosen, its operations listed. */
- (void)chooseService:(nullable OASUService *)service;

- (IBAction)serviceChosen:(nullable id)sender;
- (IBAction)operationChosen:(nullable id)sender;
- (IBAction)addService:(nullable id)sender;
- (IBAction)create:(nullable id)sender;
- (IBAction)cancel:(nullable id)sender;
- (IBAction)goPrevious:(nullable id)sender;

@end

NS_ASSUME_NONNULL_END
