#import <AppKit/AppKit.h>
#import <UDCodeKit/UDExtension.h>

NS_ASSUME_NONNULL_BEGIN

@class OASUNewRequestSheet, OASUService, OASUServices;

/* UDCode's API Workbench extension (docs/UDCODE.md). A description (a
 * .yaml, .yml or .json file whose top level has openapi) opens as its
 * model (OASUDocument), edited in an outline and inspectors
 * (OASUEditorViewController); the API navigator lists the window's
 * services and the user's credentials (OASUServices); .oasreq documents
 * are requests built in a builder (OASUBuilderViewController), sent with
 * its Execute and UDCode's Editor > Run (⌘↩); the answers and the wire log
 * are its segment of the bottom area (OASUBottomViewController). */
/* "openapi.newRequest": File › New › File from Template…'s Request
 * (LanguageInfo.plist's contributes). */
FOUNDATION_EXPORT NSString *const OASUNewRequestCommand;

@interface OASUExtension : NSObject <UDExtension>
/* A window's services, made the first time they are asked for. */
- (OASUServices *)servicesOf:(id<UDWorkbench>)workbench;
/* The service a new request starts on: the open description's, else the
 * navigator's selection's; nil: the window's first. */
- (nullable OASUService *)currentServiceOf:(id<UDWorkbench>)workbench;
/* Request: its options (OASUNewRequestSheet) on the window, then the
 * request, untitled; their Previous runs New File… again, Request
 * selected. The options on show. */
- (OASUNewRequestSheet *)newRequestInWorkbench:(id<UDWorkbench>)workbench;
@end

NS_ASSUME_NONNULL_END
