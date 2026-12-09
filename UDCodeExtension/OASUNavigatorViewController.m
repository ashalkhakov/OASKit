#import "OASUNavigatorViewController.h"
#import "OASUServices.h"
#import <OASKit/OASRequestFile.h>
#import "OASUServiceSheet.h"
#import "OASUCredentialSheet.h"
#import "OASUImportSheet.h"
#import <objc/runtime.h>

static NSString *const OASUServicesHeading = @"Services";
static NSString *const OASUCredentialsHeading = @"Credentials";

/* A service's operations of one tag. */
@interface OASUNavigatorTag : NSObject
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSArray<OASOperation *> *operations;
@property (nonatomic, weak) OASUService *service;
@end

@implementation OASUNavigatorTag
@end

@interface OASUNavigatorViewController ()
@property (nonatomic, readwrite, weak) IBOutlet NSOutlineView *outlineView;
@property (nonatomic, readwrite, strong) IBOutlet NSMenu *addMenu;
@property (nonatomic, readwrite, strong) IBOutlet NSMenu *itemMenu;
@property (nonatomic, weak) IBOutlet NSButton *addButton;
@property (nonatomic, weak) IBOutlet NSButton *removeButton;
@end

@implementation OASUNavigatorViewController
{
  /* Each service's description read, and its tags, by service name; the
   * tags kept from one reading to the next, so expanded ones stay so. */
  NSMutableDictionary<NSString *, OASDocument *> *_descriptions;
  NSMutableDictionary<NSString *, NSArray<OASUNavigatorTag *> *> *_tags;
  NSMutableDictionary<NSString *, OASUNavigatorTag *> *_keptTags;
  NSArray *_sheet;
}

- (instancetype)initWithServices:(OASUServices *)services
{
  if ((self = [super initWithNibName:@"OASUNavigator" bundle:[NSBundle bundleForClass:[OASUNavigatorViewController class]]]) == nil)
    return nil;
  _services = services;
  _descriptions = [NSMutableDictionary dictionary];
  _tags = [NSMutableDictionary dictionary];
  _keptTags = [NSMutableDictionary dictionary];
  [self setTitle:@"APIs"];
  [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(servicesDidChange:)
                                               name:OASUServicesDidChangeNotification object:services];
  [self readDescriptions];
  return self;
}

- (void)dealloc
{
  [[NSNotificationCenter defaultCenter] removeObserver:self];
}

/* gnustep-gui has no -viewDidLoad. */
- (void)loadView
{
  [super loadView];
  [_outlineView setTarget:self];
  [_outlineView setDoubleAction:@selector(openItem:)];
  [_outlineView reloadData];
  [_outlineView expandItem:OASUServicesHeading];
  [_outlineView expandItem:OASUCredentialsHeading];
}

#pragma mark The services

- (void)readDescriptions
{
  OASUServices *services = _services;

  [_descriptions removeAllObjects];
  [_tags removeAllObjects];
  for (OASUService *service in [services services])
    {
      OASDocument *document = [services descriptionOfService:service error:NULL];
      NSMutableArray *tags = [NSMutableArray array];
      NSMutableDictionary *byTag = [NSMutableDictionary dictionary];

      if (document == nil)
        continue;
      [_descriptions setObject:document forKey:[service name]];
      for (OASOperation *operation in [document operations])
        {
          NSString *name = [[operation tags] firstObject] ?: @"Other";
          NSMutableArray *operations = [byTag objectForKey:name];

          if (operations == nil)
            {
              NSString *key = [NSString stringWithFormat:@"%@\n%@", [service name], name];
              OASUNavigatorTag *tag = [_keptTags objectForKey:key] ?: [[OASUNavigatorTag alloc] init];

              [tag setName:name];
              [tag setService:service];
              [_keptTags setObject:tag forKey:key];
              [tags addObject:tag];
              operations = [NSMutableArray array];
              [byTag setObject:operations forKey:name];
            }
          [operations addObject:operation];
        }
      for (OASUNavigatorTag *tag in tags)
        [tag setOperations:[byTag objectForKey:[tag name]]];
      [_tags setObject:tags forKey:[service name]];
    }
}

- (void)reload
{
  id chosen = [self selectedItem];

  [self readDescriptions];
  if (![self isViewLoaded])
    return;
  [_outlineView reloadData];
  [self selectItem:chosen];
}

- (void)servicesDidChange:(NSNotification *)notification
{
  [self reload];
}

- (OASUService *)serviceOfItem:(id)item
{
  OASUServices *services = _services;

  if ([item isKindOfClass:[OASUService class]])
    return item;
  if ([item isKindOfClass:[OASUNavigatorTag class]])
    return [(OASUNavigatorTag *)item service];
  if ([item isKindOfClass:[OASOperation class]])
    for (OASUService *service in [services services])
      if ([_descriptions objectForKey:[service name]] == [item document])
        return service;
  return nil;
}

#pragma mark The outline

- (NSArray *)childrenOf:(id)item
{
  OASUServices *services = _services;

  if (item == nil)
    return @[ OASUServicesHeading, OASUCredentialsHeading ];
  if (item == OASUServicesHeading)
    return [services services];
  if (item == OASUCredentialsHeading)
    return [services credentials];
  if ([item isKindOfClass:[OASUService class]])
    {
      NSArray *tags = [_tags objectForKey:[item name]] ?: @[];

      return [tags count] == 1 ? [[tags firstObject] operations] : tags;
    }
  if ([item isKindOfClass:[OASUNavigatorTag class]])
    return [item operations];
  return @[];
}

- (id)selectedItem
{
  NSInteger row = [_outlineView selectedRow];
  id item = row >= 0 ? [_outlineView itemAtRow:row] : nil;

  return [item isKindOfClass:[NSString class]] || [item isKindOfClass:[OASUNavigatorTag class]] ? nil : item;
}

- (void)selectItem:(id)item
{
  NSInteger row;

  if ([item isKindOfClass:[OASOperation class]])
    for (OASOperation *operation in [[_descriptions objectForKey:[[self serviceOfItem:item] name]] operations])
      if ([[operation pointer] isEqualToString:[item pointer]])
        item = operation;
  row = item ? [_outlineView rowForItem:item] : -1;
  if (row >= 0)
    [_outlineView selectRowIndexes:[NSIndexSet indexSetWithIndex:row] byExtendingSelection:NO];
  else
    [_outlineView deselectAll:nil];
}

- (NSInteger)outlineView:(NSOutlineView *)outline numberOfChildrenOfItem:(id)item
{
  return (NSInteger)[[self childrenOf:item] count];
}

- (id)outlineView:(NSOutlineView *)outline child:(NSInteger)index ofItem:(id)item
{
  return [[self childrenOf:item] objectAtIndex:index];
}

- (BOOL)outlineView:(NSOutlineView *)outline isItemExpandable:(id)item
{
  return [item isKindOfClass:[NSString class]] || [item isKindOfClass:[OASUService class]] || [item isKindOfClass:[OASUNavigatorTag class]];
}

- (BOOL)outlineView:(NSOutlineView *)outline isGroupItem:(id)item
{
  return [item isKindOfClass:[NSString class]];
}

- (BOOL)outlineView:(NSOutlineView *)outline shouldSelectItem:(id)item
{
  return ![item isKindOfClass:[NSString class]];
}

- (id)outlineView:(NSOutlineView *)outline objectValueForTableColumn:(NSTableColumn *)column byItem:(id)item
{
  if ([item isKindOfClass:[NSString class]])
    return [item uppercaseString];
  if ([item isKindOfClass:[OASUService class]])
    return [_descriptions objectForKey:[item name]] ? [item name] : [NSString stringWithFormat:@"%@ (unread)", [item name]];
  if ([item isKindOfClass:[OASUNavigatorTag class]])
    return [item name];
  if ([item isKindOfClass:[OASCredential class]])
    return [NSString stringWithFormat:@"%@ — %@", [item name], [[item class] displayName]];
  if ([item isKindOfClass:[OASOperation class]])
    {
      NSString *line = [NSString stringWithFormat:@"%@ %@", [[item method] uppercaseString], [item path]];

      return [item summary] ? [NSString stringWithFormat:@"%@  %@", line, [item summary]] : line;
    }
  return [item description];
}

- (void)outlineViewSelectionDidChange:(NSNotification *)notification
{
  id item = [self selectedItem];

  [_removeButton setEnabled:[item isKindOfClass:[OASUService class]] || [item isKindOfClass:[OASCredential class]]];
}

#pragma mark Actions

- (NSWindow *)window
{
  return [[[self services] workbench] window];
}

- (IBAction)showAddMenu:(id)sender
{
  NSView *button = [sender isKindOfClass:[NSView class]] ? sender : _addButton;

  [_addMenu popUpMenuPositioningItem:nil atLocation:NSMakePoint(0, NSHeight([button bounds]) + 2) inView:button];
}

- (void)editService:(OASUService *)service
{
  OASUServices *services = _services;
  OASUServiceSheet *sheet = [[OASUServiceSheet alloc] initWithService:service services:services];
  __weak OASUNavigatorViewController *weakSelf = self;

  _sheet = sheet ? @[ sheet ] : nil;
  [sheet beginSheetForWindow:[self window] done:^(OASUService *typed) {
    OASUNavigatorViewController *strongSelf = weakSelf;

    if (typed != nil)
      {
        if (service != nil && ![[service name] isEqualToString:[typed name]])
          [services removeService:service];
        [services addService:typed];
        [strongSelf selectItem:[services serviceNamed:[typed name]]];
      }
    if (strongSelf != nil)
      strongSelf->_sheet = nil;
  }];
}

- (void)editCredential:(OASCredential *)credential
{
  OASUServices *services = _services;
  OASUCredentialSheet *sheet = [[OASUCredentialSheet alloc] initWithCredential:credential secretStore:[services secretStore]];
  __weak OASUNavigatorViewController *weakSelf = self;

  _sheet = sheet ? @[ sheet ] : nil;
  [sheet beginSheetForWindow:[self window] done:^(OASCredential *typed) {
    OASUNavigatorViewController *strongSelf = weakSelf;

    if (typed != nil)
      {
        [services addCredential:typed];
        [strongSelf selectItem:typed];
      }
    if (strongSelf != nil)
      strongSelf->_sheet = nil;
  }];
}

- (IBAction)addService:(id)sender
{
  [self editService:nil];
}

- (IBAction)addCredential:(id)sender
{
  [self editCredential:nil];
}

- (IBAction)editItem:(id)sender
{
  id item = [self selectedItem];

  if ([item isKindOfClass:[OASUService class]])
    [self editService:item];
  else if ([item isKindOfClass:[OASCredential class]])
    [self editCredential:item];
  else
    NSBeep();
}

- (IBAction)removeItem:(id)sender
{
  OASUServices *services = _services;
  id item = [self selectedItem];
  NSAlert *alert;

  if ([item isKindOfClass:[OASUService class]])
    {
      [services removeService:item];
      return;
    }
  if (![item isKindOfClass:[OASCredential class]])
    {
      NSBeep();
      return;
    }
  alert = [[NSAlert alloc] init];
  [alert setMessageText:[NSString stringWithFormat:@"Remove the credential “%@”?", [item name]]];
  [alert setInformativeText:@"Its secrets are forgotten, and the services that use it are left without it."];
  [alert addButtonWithTitle:@"Remove"];
  [alert addButtonWithTitle:@"Cancel"];
  if ([alert runModal] == NSAlertFirstButtonReturn)
    [services removeCredential:item];
}

- (IBAction)newRequest:(id)sender
{
  OASUServices *services = _services;
  id item = [self selectedItem];
  OASRequestFile *file;

  if (![item isKindOfClass:[OASOperation class]])
    {
      NSBeep();
      return;
    }
  file = [OASRequestFile fileForOperation:item service:[[self serviceOfItem:item] name]];
  [[services workbench] openUntitledDocumentWithText:[file text] languageMode:@"oasreq"
                                                name:[[item operationId] ?: @"Request" stringByAppendingPathExtension:@"oasreq"]];
}

- (IBAction)openDescription:(id)sender
{
  OASUServices *services = _services;
  OASUService *service = [self serviceOfItem:[self selectedItem]];

  if (service == nil)
    {
      NSBeep();
      return;
    }
  [[services workbench] showURL:[services descriptionURLOfService:service]];
}

/* An operation: a request to it; a service: its description; a
 * credential: its sheet. */
- (void)openItem:(id)sender
{
  id item = [self selectedItem];

  if ([item isKindOfClass:[OASOperation class]])
    [self newRequest:sender];
  else if ([item isKindOfClass:[OASUService class]])
    [self openDescription:sender];
  else if ([item isKindOfClass:[OASCredential class]])
    [self editCredential:item];
}

/* The schemes of the service chosen whose credentials sign in, each signed
 * in in turn. */
- (NSArray<NSString *> *)schemesToSignIn
{
  OASUServices *services = _services;
  OASUService *service = [self serviceOfItem:[self selectedItem]];
  NSMutableArray *schemes = [NSMutableArray array];

  for (NSString *scheme in [[[service credentialNames] allKeys] sortedArrayUsingSelector:@selector(compare:)])
    if ([[services credentialNamed:[[service credentialNames] objectForKey:scheme]] needsSignIn])
      [schemes addObject:scheme];
  return schemes;
}

- (void)signInTo:(OASUService *)service schemes:(NSArray<NSString *> *)schemes
{
  OASUServices *services = _services;
  NSString *scheme = [schemes firstObject];
  NSArray *rest;
  __weak OASUNavigatorViewController *weakSelf = self;

  if (scheme == nil)
    return;
  rest = [schemes subarrayWithRange:NSMakeRange(1, [schemes count] - 1)];
  [services signIn:[services credentialNamed:[[service credentialNames] objectForKey:scheme]] service:service scheme:scheme
          delegate:self done:^(NSError *error) {
    if (error != nil)
      {
        NSAlert *alert = [[NSAlert alloc] init];

        [alert setMessageText:[NSString stringWithFormat:@"Signing in to %@ failed.", [service name]]];
        [alert setInformativeText:[error localizedDescription]];
        [alert runModal];
        return;
      }
    [weakSelf signInTo:service schemes:rest];
  }];
}

- (IBAction)signIn:(id)sender
{
  NSArray *schemes = [self schemesToSignIn];

  if ([schemes count] == 0)
    {
      NSBeep();
      return;
    }
  [self signInTo:[self serviceOfItem:[self selectedItem]] schemes:schemes];
}

- (IBAction)importRequests:(id)sender
{
  OASUServices *services = _services;
  OASUImportSheet *sheet = [[OASUImportSheet alloc] initWithServices:services];
  __weak OASUNavigatorViewController *weakSelf = self;

  _sheet = sheet ? @[ sheet ] : nil;
  [sheet beginSheetForWindow:[self window] done:^(OASUService *service, OASImport *import) {
    OASUNavigatorViewController *strongSelf = weakSelf;
    OASNamedRequest *first = [[import requests] firstObject];
    BOOL added = [sheet targetService] != nil;

    if (service != nil)
      {
        [strongSelf selectItem:service];
        if (added && first != nil)
          [[services workbench] openUntitledDocumentWithText:[[first file] text] languageMode:@"oasreq"
                                                        name:[[first path] lastPathComponent]];
      }
    if (strongSelf != nil)
      strongSelf->_sheet = nil;
  }];
}

- (IBAction)exportToPostman:(id)sender
{
  OASUServices *services = _services;
  OASUService *service = [self serviceOfItem:[self selectedItem]];
  NSSavePanel *panel;
  NSData *data;
  NSError *error = nil;

  if (service == nil)
    {
      NSBeep();
      return;
    }
  data = [services postmanCollectionOfService:service error:&error];
  if (data != nil)
    {
      panel = [NSSavePanel savePanel];
      [panel setNameFieldStringValue:[[service name] stringByAppendingString:@".postman_collection.json"]];
      if ([panel runModal] != NSModalResponseOK)
        return;
      if ([data writeToURL:[panel URL] options:NSDataWritingAtomic error:&error])
        return;
    }
  [[NSAlert alertWithError:error] runModal];
}

- (BOOL)validateMenuItem:(NSMenuItem *)menuItem
{
  SEL action = [menuItem action];
  id item = [self selectedItem];

  if (sel_isEqual(action, @selector(newRequest:)))
    return [item isKindOfClass:[OASOperation class]];
  if (sel_isEqual(action, @selector(openDescription:)) || sel_isEqual(action, @selector(exportToPostman:)))
    return [self serviceOfItem:item] != nil;
  if (sel_isEqual(action, @selector(editItem:)) || sel_isEqual(action, @selector(removeItem:)))
    return [item isKindOfClass:[OASUService class]] || [item isKindOfClass:[OASCredential class]];
  if (sel_isEqual(action, @selector(signIn:)))
    return [[self schemesToSignIn] count] > 0;
  return YES;
}

#pragma mark OASSignInDelegate

- (void)credential:(OASCredential *)credential openSignInPage:(NSURL *)page
{
  [[NSWorkspace sharedWorkspace] openURL:page];
}

- (void)credential:(OASCredential *)credential showCode:(NSString *)code page:(NSURL *)page completePage:(NSURL *)completePage
{
  NSAlert *alert = [[NSAlert alloc] init];

  [alert setMessageText:[NSString stringWithFormat:@"Enter the code %@ to sign in.", code]];
  [alert setInformativeText:[NSString stringWithFormat:@"Open %@ in any browser, on any device, and enter the code there.",
                                                       [completePage ?: page absoluteString]]];
  [alert addButtonWithTitle:@"Open the Page"];
  [alert addButtonWithTitle:@"Close"];
  if ([alert runModal] == NSAlertFirstButtonReturn)
    [[NSWorkspace sharedWorkspace] openURL:completePage ?: page];
}

@end
