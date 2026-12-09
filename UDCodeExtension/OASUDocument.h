#import <Foundation/Foundation.h>
#import <UDCodeKit/UDCustomDocument.h>
#import <OASKit/OASKit.h>

NS_ASSUME_NONNULL_BEGIN

@protocol UDFileSystemProvider;

/* An OpenAPI description open in UDCode, as its model (UDCustomDocument):
 * read once into an OASEditor on the document's undo manager, so undo and
 * redo put back the model's objects; written as JSON or YAML only when its
 * text is asked for (a text tab of it) or it is saved. Text typed in its
 * text tab becomes its model, as one step. */
@interface OASUDocument : NSObject <UDCustomDocument>

/* Whether data is an OpenAPI description: JSON or YAML whose top level has
 * openapi. Only its start is looked at. */
+ (BOOL)isDescription:(NSData *)data;
/* Whether it is Swagger 2.0's (top level swagger), which is not read. */
+ (BOOL)isSwagger:(NSData *)data;
/* The one open at the URL; nil when none is. */
+ (nullable OASUDocument *)openDocumentAtURL:(NSURL *)url;

/* The description at the URL, a file's or the provider's; nil, and why,
 * when what is there is not one that reads. */
- (nullable instancetype)initWithURL:(NSURL *)url fileSystemProvider:(nullable id<UDFileSystemProvider>)provider
                               error:(NSError **)error NS_DESIGNATED_INITIALIZER;
- (instancetype)init NS_UNAVAILABLE;

@property (nonatomic, readonly, copy) NSURL *URL;
/* The editor of its model: another once text is applied or it is reverted
 * (UDCustomDocumentDidChangeNotification). */
@property (nonatomic, readonly, strong) OASEditor *editor;
@property (nonatomic, readonly) OASDocument *document;

@end

NS_ASSUME_NONNULL_END
