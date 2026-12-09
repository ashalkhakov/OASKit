#import <AppKit/AppKit.h>
#import <OASRuntime/OASRuntime.h>

NS_ASSUME_NONNULL_BEGIN

@class OASUServices, OASUService;

/* The API navigator (OASUNavigator.xib): the window's services, each with
 * its operations by tag (method, path, summary), and the user's
 * credentials. It adds, edits and removes them (OASUServiceSheet,
 * OASUCredentialSheet), opens a service's description, signs its
 * credentials in, and starts a request to an operation: an .oasreq
 * document set up from its parameters and a sample body. */
@interface OASUNavigatorViewController : NSViewController <NSOutlineViewDataSource, NSOutlineViewDelegate, OASSignInDelegate>

- (instancetype)initWithServices:(OASUServices *)services NS_DESIGNATED_INITIALIZER;
- (instancetype)initWithNibName:(nullable NSNibName)name bundle:(nullable NSBundle *)bundle NS_UNAVAILABLE;
- (instancetype)initWithCoder:(NSCoder *)coder NS_UNAVAILABLE;
@property (nonatomic, weak, readonly) OASUServices *services;

@property (nonatomic, weak, readonly) NSOutlineView *outlineView;
@property (nonatomic, readonly) NSMenu *addMenu;
@property (nonatomic, readonly) NSMenu *itemMenu;

/* The item chosen: an OASUService, an OASOperation, an OASCredential, or
 * nil. */
@property (nonatomic, readonly, nullable) id selectedItem;
- (void)selectItem:(nullable id)item;
/* The services' descriptions read again, the outline with them. */
- (void)reload;
/* The service the item is of: a service's own, an operation's. */
- (nullable OASUService *)serviceOfItem:(nullable id)item;

- (IBAction)showAddMenu:(nullable id)sender;
- (IBAction)addService:(nullable id)sender;
- (IBAction)addCredential:(nullable id)sender;
- (IBAction)editItem:(nullable id)sender;
- (IBAction)removeItem:(nullable id)sender;
- (IBAction)newRequest:(nullable id)sender;
- (IBAction)openDescription:(nullable id)sender;
- (IBAction)signIn:(nullable id)sender;
/* Requests imported from another tool's file or a curl command. */
- (IBAction)importRequests:(nullable id)sender;
/* The chosen service saved as a Postman collection. */
- (IBAction)exportToPostman:(nullable id)sender;

@end

NS_ASSUME_NONNULL_END
