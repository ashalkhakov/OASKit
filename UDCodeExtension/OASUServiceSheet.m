#import "OASUServiceSheet.h"
#import "OASUServices.h"

@interface OASUServiceSheet ()
@property (nonatomic, readwrite, strong) IBOutlet NSWindow *sheet;
@property (nonatomic, readwrite, weak) IBOutlet NSTextField *nameField;
@property (nonatomic, readwrite, weak) IBOutlet NSTextField *descriptionField;
@property (nonatomic, readwrite, weak) IBOutlet NSTextField *baseURLField;
@property (nonatomic, readwrite, weak) IBOutlet NSTableView *credentialsTable;
@property (nonatomic, readwrite, weak) IBOutlet NSButton *projectCheckbox;
@property (nonatomic, readwrite, weak) IBOutlet NSTextField *problemLabel;
@property (nonatomic, weak) IBOutlet NSButton *saveButton;
@property (nonatomic, readwrite, copy) NSArray<NSString *> *schemeNames;
@end

@implementation OASUServiceSheet
{
  NSArray *_nibObjects;
  NSWindow *_parent;
  void (^_done)(OASUService *);
  __weak OASUServices *_services;
  NSMutableDictionary<NSString *, NSString *> *_credentialNames;
}

- (instancetype)initWithService:(OASUService *)service services:(OASUServices *)services
{
  NSArray *objects = nil;
  NSNib *nib;
  BOOL hasProject = [[services workbench] project] != nil;
  NSPopUpButtonCell *choices;

  if ((self = [super init]) == nil)
    return nil;
  nib = [[NSNib alloc] initWithNibNamed:@"OASUServiceSheet" bundle:[NSBundle bundleForClass:[OASUServiceSheet class]]];
  if (![nib instantiateWithOwner:self topLevelObjects:&objects] || _sheet == nil)
    return nil;
  _nibObjects = objects;
  _services = services;
  _credentialNames = [[service credentialNames] mutableCopy] ?: [NSMutableDictionary dictionary];
  _schemeNames = @[];
  [_sheet setTitle:service ? @"Edit Service" : @"Add Service"];
  [_saveButton setTitle:service ? @"Save" : @"Add"];
  [_nameField setStringValue:[service name] ?: @""];
  [_descriptionField setStringValue:[service descriptionPath] ?: @""];
  [_descriptionField setTarget:self];
  [_descriptionField setAction:@selector(descriptionTyped:)];
  [_baseURLField setStringValue:[[service baseURL] absoluteString] ?: @""];
  [_projectCheckbox setEnabled:hasProject];
  [_projectCheckbox setState:hasProject && (service ? [service inProject] : YES) ? NSControlStateValueOn : NSControlStateValueOff];
  [_problemLabel setStringValue:@""];
  choices = [[_credentialsTable tableColumnWithIdentifier:@"credential"] dataCell];
  [choices removeAllItems];
  [choices addItemWithTitle:@"None"];
  for (OASCredential *credential in [services credentials])
    [choices addItemWithTitle:[credential name]];
  [self readSchemes];
  return self;
}

- (void)beginSheetForWindow:(NSWindow *)window done:(void (^)(OASUService *))done
{
  _done = [done copy];
  _parent = window;
  if (window != nil)
    [window beginSheet:_sheet completionHandler:nil];
  else
    {
      [_sheet center];
      [_sheet makeKeyAndOrderFront:nil];
    }
}

/* The service as typed so far, its description where the path says. */
- (OASUService *)draft
{
  NSCharacterSet *space = [NSCharacterSet whitespaceAndNewlineCharacterSet];
  NSString *name = [[_nameField stringValue] stringByTrimmingCharactersInSet:space];
  NSString *path = [[_descriptionField stringValue] stringByTrimmingCharactersInSet:space];
  NSString *base = [[_baseURLField stringValue] stringByTrimmingCharactersInSet:space];
  OASUService *service = [OASUService serviceNamed:name description:path baseURL:[base length] ? [NSURL URLWithString:base] : nil
                                         inProject:[_projectCheckbox state] == NSControlStateValueOn];

  [service setCredentialNames:_credentialNames];
  return service;
}

- (void)readSchemes
{
  OASUServices *services = _services;
  OASUService *draft = [self draft];
  OASDocument *document = [[draft descriptionPath] length] ? [services descriptionOfService:draft error:NULL] : nil;

  [self setSchemeNames:[[[document authSchemes] allKeys] sortedArrayUsingSelector:@selector(compare:)] ?: @[]];
  [_credentialsTable reloadData];
}

- (void)descriptionTyped:(id)sender
{
  [self readSchemes];
}

- (void)setCredentialName:(NSString *)name forScheme:(NSString *)scheme
{
  if (name != nil)
    [_credentialNames setObject:name forKey:scheme];
  else
    [_credentialNames removeObjectForKey:scheme];
}

- (OASUService *)typedService
{
  OASUServices *services = _services;
  OASUService *service = [self draft];
  NSError *error = nil;
  NSURL *base = [service baseURL];
  NSMutableDictionary *names = [NSMutableDictionary dictionary];

  if ([[service name] length] == 0)
    {
      [_problemLabel setStringValue:@"Name it: requests choose it by its name."];
      return nil;
    }
  if ([[service descriptionPath] length] == 0 || [services descriptionOfService:service error:&error] == nil)
    {
      [_problemLabel setStringValue:error ? [error localizedDescription] : @"Choose its OpenAPI description."];
      return nil;
    }
  if ([[[_baseURLField stringValue] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]] length] > 0
      && ([[base scheme] length] == 0 || [[base host] length] == 0))
    {
      [_problemLabel setStringValue:@"Type where it is served: https://host/path, or nothing for its first server."];
      return nil;
    }
  for (NSString *scheme in _schemeNames)
    if ([_credentialNames objectForKey:scheme] != nil)
      [names setObject:[_credentialNames objectForKey:scheme] forKey:scheme];
  [service setCredentialNames:names];
  [_problemLabel setStringValue:@""];
  return service;
}

- (IBAction)chooseDescription:(id)sender
{
  OASUServices *services = _services;
  NSOpenPanel *panel = [NSOpenPanel openPanel];
  NSString *folder = [[[[services workbench] project] folderURL] path];
  NSString *path;

  [panel setCanChooseDirectories:NO];
  [panel setAllowsMultipleSelection:NO];
  if (folder != nil)
    [panel setDirectoryURL:[NSURL fileURLWithPath:folder]];
  if ([panel runModal] != NSModalResponseOK)
    return;
  path = [[panel URL] path];
  if (folder != nil && [path hasPrefix:[folder stringByAppendingString:@"/"]])
    path = [path substringFromIndex:[folder length] + 1];
  [_descriptionField setStringValue:path];
  if ([[_nameField stringValue] length] == 0)
    [_nameField setStringValue:[[path lastPathComponent] stringByDeletingPathExtension]];
  [self readSchemes];
}

- (void)finish:(OASUService *)service
{
  void (^done)(OASUService *) = _done;

  if (_parent != nil)
    [_parent endSheet:_sheet];
  [_sheet orderOut:nil];
  _done = nil;
  if (done != nil)
    done(service);
}

- (IBAction)save:(id)sender
{
  OASUService *service;

  [_sheet makeFirstResponder:nil];
  [self readSchemes];
  service = [self typedService];
  if (service != nil)
    [self finish:service];
}

- (IBAction)cancel:(id)sender
{
  [self finish:nil];
}

#pragma mark NSTableViewDataSource

- (NSInteger)numberOfRowsInTableView:(NSTableView *)table
{
  return (NSInteger)[_schemeNames count];
}

- (NSString *)schemeAt:(NSInteger)row
{
  return row >= 0 && (NSUInteger)row < [_schemeNames count] ? [_schemeNames objectAtIndex:row] : nil;
}

/* A scheme's credential as the popup's item: None first. */
- (id)tableView:(NSTableView *)table objectValueForTableColumn:(NSTableColumn *)column row:(NSInteger)row
{
  NSString *scheme = [self schemeAt:row];
  NSPopUpButtonCell *choices = [column dataCell];
  NSString *name = [_credentialNames objectForKey:scheme];
  NSInteger index;

  if (![[column identifier] isEqualToString:@"credential"])
    return scheme;
  index = name ? [choices indexOfItemWithTitle:name] : 0;
  return @(index < 0 ? 0 : index);
}

- (void)tableView:(NSTableView *)table setObjectValue:(id)value forTableColumn:(NSTableColumn *)column row:(NSInteger)row
{
  NSString *scheme = [self schemeAt:row];
  NSPopUpButtonCell *choices = [column dataCell];
  NSInteger index = [value integerValue];

  if (scheme == nil || ![[column identifier] isEqualToString:@"credential"])
    return;
  [self setCredentialName:index > 0 && index < [choices numberOfItems] ? [choices itemTitleAtIndex:index] : nil forScheme:scheme];
}

@end
