#import "OASUExtension.h"
#import "OASUServices.h"
#import "OASUDocument.h"
#import "OASUEditorViewController.h"
#import "OASUNavigatorViewController.h"
#import "OASUBottomViewController.h"
#import "OASUBuilderViewController.h"
#import "OASUNewRequestSheet.h"
#import <UDCodeKit/UDCommands.h>
#import <UDCodeKit/UDCodeDocument.h>
#import <UDCodeKit/UDLanguageMode.h>
#import <UDCodeKit/UDFileSystemProvider.h>

NSString *const OASUNewRequestCommand = @"openapi.newRequest";

@implementation OASUExtension
{
  /* The New Request options on show. */
  OASUNewRequestSheet *_newRequestSheet;
  /* Each window's services, and their navigators. */
  NSMapTable *_windows;
  NSMapTable *_navigators;
  /* Each request document's builder (its tab's). */
  NSMapTable *_builders;
}

- (void)extensionDidLoad:(NSBundle *)bundle
{
  _windows = [NSMapTable weakToStrongObjectsMapTable];
  _navigators = [NSMapTable weakToStrongObjectsMapTable];
  _builders = [NSMapTable weakToWeakObjectsMapTable];
  __weak OASUExtension *weakSelf = self;
  [[UDCommandRegistry sharedRegistry] registerCommand:OASUNewRequestCommand
                                              handler:^id(id<UDWorkbench> workbench, NSArray *arguments) {
    if (workbench != nil)
      [weakSelf newRequestInWorkbench:workbench];
    return nil;
  }];
}

- (OASUService *)currentServiceOf:(id<UDWorkbench>)workbench
{
  OASUServices *services = [self servicesOf:workbench];
  NSURL *open = [[workbench selectedDocument] fileURL];
  OASUService *service = open ? [services serviceOfDescriptionURL:open] : nil;
  OASUNavigatorViewController *navigator = [_navigators objectForKey:services];

  if (service == nil && navigator != nil)
    service = [navigator serviceOfItem:[navigator selectedItem]];
  return service;
}

- (OASUNewRequestSheet *)newRequestInWorkbench:(id<UDWorkbench>)workbench
{
  OASUServices *services = [self servicesOf:workbench];
  OASUNewRequestSheet *sheet = [[OASUNewRequestSheet alloc] initWithServices:services service:[self currentServiceOf:workbench]];
  __weak OASUExtension *weakSelf = self;
  __weak id<UDWorkbench> weakWorkbench = workbench;

  _newRequestSheet = sheet;
  [sheet setPrevious:^{
    dispatch_async(dispatch_get_main_queue(), ^{
      [[UDCommandRegistry sharedRegistry] executeCommand:UDCommandShowNewFileEntries workbench:weakWorkbench
                                               arguments:@[ OASUNewRequestCommand ]];
    });
  }];
  [sheet beginSheetForWindow:[workbench window] done:^(OASUService *service, OASOperation *operation) {
    OASUExtension *strongSelf = weakSelf;

    if (operation != nil)
      [services openNewRequestForOperation:operation service:service];
    if (strongSelf != nil)
      strongSelf->_newRequestSheet = nil;
  }];
  return sheet;
}

- (void)extensionWillUnload:(NSBundle *)bundle
{
  _windows = nil;
  _navigators = nil;
  _builders = nil;
}

/* .oasreq documents' mode is LanguageInfo.plist's (its grammar the JSON
 * mode's). */
- (const void *)languageFuncForIdentifier:(NSString *)identifier
{
  return NULL;
}

- (OASUServices *)servicesOf:(id<UDWorkbench>)workbench
{
  OASUServices *services;

  if (_windows == nil)
    [self extensionDidLoad:[NSBundle bundleForClass:[self class]]];
  services = [_windows objectForKey:workbench];
  if (services == nil)
    {
      services = [[OASUServices alloc] initWithWorkbench:workbench];
      [services setExtension:self];
      [services setBottomPane:[[OASUBottomViewController alloc] initWithServices:services]];
      [_windows setObject:services forKey:workbench];
    }
  return services;
}

- (NSViewController *)navigatorViewControllerForWorkbench:(id<UDWorkbench>)workbench
{
  OASUServices *services = [self servicesOf:workbench];
  OASUNavigatorViewController *navigator = [_navigators objectForKey:services];

  if (navigator == nil)
    {
      navigator = [[OASUNavigatorViewController alloc] initWithServices:services];
      [_navigators setObject:navigator forKey:services];
    }
  return navigator;
}

/* The navigator's segment: braces, an API's; the bottom area's: a request
 * and its answer, an arrow each way. */
- (NSImage *)navigatorImage
{
  NSImage *image = [[NSImage alloc] initWithSize:NSMakeSize(16, 16)];
  NSBezierPath *braces = [NSBezierPath bezierPath];

  [image lockFocus];
  [[NSColor colorWithCalibratedWhite:0.3 alpha:1] setStroke];
  [braces setLineWidth:1.2];
  [braces setLineCapStyle:NSRoundLineCapStyle];
  [braces moveToPoint:NSMakePoint(6, 14)];
  [braces curveToPoint:NSMakePoint(4, 9.5) controlPoint1:NSMakePoint(3.5, 14) controlPoint2:NSMakePoint(4.5, 10)];
  [braces lineToPoint:NSMakePoint(2, 8)];
  [braces lineToPoint:NSMakePoint(4, 6.5)];
  [braces curveToPoint:NSMakePoint(6, 2) controlPoint1:NSMakePoint(4.5, 6) controlPoint2:NSMakePoint(3.5, 2)];
  [braces moveToPoint:NSMakePoint(10, 14)];
  [braces curveToPoint:NSMakePoint(12, 9.5) controlPoint1:NSMakePoint(12.5, 14) controlPoint2:NSMakePoint(11.5, 10)];
  [braces lineToPoint:NSMakePoint(14, 8)];
  [braces lineToPoint:NSMakePoint(12, 6.5)];
  [braces curveToPoint:NSMakePoint(10, 2) controlPoint1:NSMakePoint(11.5, 6) controlPoint2:NSMakePoint(12.5, 2)];
  [braces stroke];
  [image unlockFocus];
  [image setTemplate:YES];
  return image;
}

- (NSImage *)bottomAreaImage
{
  NSImage *image = [[NSImage alloc] initWithSize:NSMakeSize(16, 16)];
  NSBezierPath *arrows = [NSBezierPath bezierPath];

  [image lockFocus];
  [[NSColor colorWithCalibratedWhite:0.3 alpha:1] setStroke];
  [arrows setLineWidth:1.2];
  [arrows setLineCapStyle:NSRoundLineCapStyle];
  [arrows setLineJoinStyle:NSRoundLineJoinStyle];
  [arrows moveToPoint:NSMakePoint(2, 11)];
  [arrows lineToPoint:NSMakePoint(13, 11)];
  [arrows moveToPoint:NSMakePoint(10, 13.5)];
  [arrows lineToPoint:NSMakePoint(13, 11)];
  [arrows lineToPoint:NSMakePoint(10, 8.5)];
  [arrows moveToPoint:NSMakePoint(14, 5)];
  [arrows lineToPoint:NSMakePoint(3, 5)];
  [arrows moveToPoint:NSMakePoint(6, 7.5)];
  [arrows lineToPoint:NSMakePoint(3, 5)];
  [arrows lineToPoint:NSMakePoint(6, 2.5)];
  [arrows stroke];
  [image unlockFocus];
  [image setTemplate:YES];
  return image;
}

/* A description's model: a .yaml, .yml or .json file whose top level has
 * openapi. nil, its text, for any other; for a Swagger 2.0 one, and one
 * that does not read, with why. */
- (id<UDCustomDocument>)workbench:(id<UDWorkbench>)workbench
          openCustomDocumentAtURL:(NSURL *)url
               fileSystemProvider:(id<UDFileSystemProvider>)provider
                            error:(NSError *__autoreleasing *)outError
{
  NSString *extension = [[url pathExtension] lowercaseString];
  NSData *data;

  if (![@[ @"yaml", @"yml", @"json" ] containsObject:extension])
    return nil;
  data = provider ? [provider contentsOfURL:url error:NULL] : [NSData dataWithContentsOfURL:url];
  if ([OASUDocument isSwagger:data])
    {
      if (outError != NULL)
        *outError = [NSError errorWithDomain:OASErrorDomain code:5 userInfo:@{
          NSLocalizedDescriptionKey : @"This is a Swagger 2.0 description, which API Workbench does not read: it reads OpenAPI 3.0 and 3.1."
        }];
      return nil;
    }
  if (![OASUDocument isDescription:data])
    return nil;
  return [[OASUDocument alloc] initWithURL:url fileSystemProvider:provider error:outError];
}

/* A description's editor (its outline and inspectors), and an .oasreq
 * document's, the request builder (its text the request's JSON, still
 * shown as text by View > Open as Text). */
- (NSViewController *)workbench:(id<UDWorkbench>)workbench editorForDocument:(UDCodeDocument *)document
{
  OASUBuilderViewController *builder;

  if ([[document customDocument] isKindOfClass:[OASUDocument class]])
    return [[OASUEditorViewController alloc] initWithDocument:document services:[self servicesOf:workbench]];
  if (![[[document languageMode] identifier] isEqualToString:@"oasreq"])
    return nil;
  builder = [[OASUBuilderViewController alloc] initWithServices:[self servicesOf:workbench] document:document];
  [_builders setObject:builder forKey:document];
  return builder;
}

/* UDCode's Editor > Run (⌘↩) and Run All (⇧⌘↩): an .oasreq document's
 * request, its builder's, sent to its service. */
- (BOOL)workbench:(id<UDWorkbench>)workbench canRunDocument:(UDCodeDocument *)document
{
  return [_builders objectForKey:document] != nil;
}

- (void)workbench:(id<UDWorkbench>)workbench runDocument:(UDCodeDocument *)document selection:(NSRange)selection all:(BOOL)all
{
  [(OASUBuilderViewController *)[_builders objectForKey:document] execute:nil];
}

@end
