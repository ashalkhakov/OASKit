#import <AppKit/AppKit.h>
#import <UDCodeKit/UDExtension.h>

NS_ASSUME_NONNULL_BEGIN

@class OASUServices;

/* UDCode's API Workbench extension (docs/UDCODE.md). A description (a
 * .yaml, .yml or .json file whose top level has openapi) opens as its
 * model (OASUDocument), edited in an outline and inspectors
 * (OASUEditorViewController); the API navigator lists the window's
 * services and the user's credentials (OASUServices); .oasreq documents
 * are requests built in a builder (OASUBuilderViewController), sent with
 * its Execute and UDCode's Editor > Run (⌘↩); the answers and the wire log
 * are its segment of the bottom area (OASUBottomViewController). */
@interface OASUExtension : NSObject <UDExtension>
/* A window's services, made the first time they are asked for. */
- (OASUServices *)servicesOf:(id<UDWorkbench>)workbench;
@end

NS_ASSUME_NONNULL_END
