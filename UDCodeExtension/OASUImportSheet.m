#import "OASUImportSheet.h"
#import "OASUServices.h"

@interface OASUImportSheet ()
@property (nonatomic, readwrite, strong) IBOutlet NSWindow *sheet;
@property (nonatomic, readwrite, weak) IBOutlet NSTabView *tabView;
@property (nonatomic, readwrite, weak) IBOutlet NSTextField *fileField;
@property (nonatomic, readwrite, weak) IBOutlet NSTextField *environmentField;
@property (nonatomic, readwrite, weak) IBOutlet NSTextField *choiceLabel;
@property (nonatomic, readwrite, weak) IBOutlet NSPopUpButton *choicePopup;
@property (nonatomic, readwrite, weak) IBOutlet NSTextField *summaryLabel;
@property (nonatomic, readwrite, strong) IBOutlet NSTextView *curlTextView;
@property (nonatomic, readwrite, weak) IBOutlet NSPopUpButton *targetPopup;
@property (nonatomic, readwrite, weak) IBOutlet NSTextField *nameField;
@property (nonatomic, readwrite, weak) IBOutlet NSTextField *folderField;
@property (nonatomic, readwrite, weak) IBOutlet NSButton *projectCheckbox;
@property (nonatomic, readwrite, weak) IBOutlet NSTextField *problemLabel;
@property (nonatomic, weak) IBOutlet NSButton *importButton;
@end

static NSString *OASUTrimmed(NSString *text)
{
  return [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

@implementation OASUImportSheet
{
  NSArray *_nibObjects;
  NSWindow *_parent;
  void (^_done)(OASUService *, OASImport *);
  __weak OASUServices *_services;
  /* The name and folder suggested last: replaced by the next suggestion
   * unless typed over. */
  NSString *_suggestedName;
  NSString *_suggestedFolder;
}

- (instancetype)initWithServices:(OASUServices *)services
{
  NSArray *objects = nil;
  NSNib *nib;
  BOOL hasProject = [[services workbench] project] != nil;

  if ((self = [super init]) == nil)
    return nil;
  nib = [[NSNib alloc] initWithNibNamed:@"OASUImportSheet" bundle:[NSBundle bundleForClass:[OASUImportSheet class]]];
  if (![nib instantiateWithOwner:self topLevelObjects:&objects] || _sheet == nil)
    return nil;
  _nibObjects = objects;
  _services = services;
  [_curlTextView setFont:[NSFont userFixedPitchFontOfSize:11]];
#ifndef GNUSTEP
  [_curlTextView setAutomaticQuoteSubstitutionEnabled:NO];
  [_curlTextView setAutomaticDashSubstitutionEnabled:NO];
#endif
  [_targetPopup removeAllItems];
  [_targetPopup addItemWithTitle:@"A New Service"];
  for (OASUService *service in [services services])
    [_targetPopup addItemWithTitle:[service name]];
  [_projectCheckbox setEnabled:hasProject];
  [_projectCheckbox setState:hasProject ? NSControlStateValueOn : NSControlStateValueOff];
  [_problemLabel setStringValue:@""];
  [self readFile];
  return self;
}

- (void)beginSheetForWindow:(NSWindow *)window done:(void (^)(OASUService *, OASImport *))done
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

- (BOOL)isCurl
{
  return [[[_tabView selectedTabViewItem] identifier] isEqual:@"curl"];
}

- (NSURL *)URLOfField:(NSTextField *)field
{
  OASUServices *services = _services;
  NSString *path = OASUTrimmed([field stringValue]);

  return [path length] ? [services URLOfPath:path] : nil;
}

- (NSData *)dataOfField:(NSTextField *)field
{
  NSURL *url = [self URLOfField:field];

  return url ? [NSData dataWithContentsOfURL:url] : nil;
}

/* The name a new service is given, and its folder, unless typed over. */
- (void)suggestName:(NSString *)name besideURL:(NSURL *)source
{
  OASUServices *services = _services;
  NSString *typed = OASUTrimmed([_nameField stringValue]);
  NSString *folder = OASUTrimmed([_folderField stringValue]);
  NSString *suggested;

  if ([name length] == 0)
    return;
  suggested = [services suggestedFolderNamed:name besideURL:source];
  if ([typed length] == 0 || [typed isEqualToString:_suggestedName ?: @""])
    [_nameField setStringValue:name];
  if ([folder length] == 0 || [folder isEqualToString:_suggestedFolder ?: @""])
    [_folderField setStringValue:suggested];
  _suggestedName = [name copy];
  _suggestedFolder = [suggested copy];
}

- (void)readFile
{
  NSData *data = [self dataOfField:_fileField];
  NSString *label = data ? [OASCollection choiceLabelOfData:data] : nil;
  NSArray *choices = data ? [OASCollection choicesInData:data] : @[];
  NSString *chosen = [_choicePopup titleOfSelectedItem];
  OASCollection *collection;
  NSError *error = nil;

  [_choiceLabel setStringValue:label ? [label stringByAppendingString:@":"] : @""];
  [_choiceLabel setHidden:label == nil];
  [_choicePopup setHidden:label == nil];
  [_choicePopup removeAllItems];
  [_choicePopup addItemsWithTitles:choices];
  if (chosen != nil && [choices containsObject:chosen])
    [_choicePopup selectItemWithTitle:chosen];
  if (data == nil)
    {
      [_summaryLabel setStringValue:[OASUTrimmed([_fileField stringValue]) length] ? @"There is no file there." : @""];
      return;
    }
  collection = [OASCollection collectionWithData:data choice:[_choicePopup titleOfSelectedItem] error:&error];
  if (collection == nil)
    {
      [_summaryLabel setStringValue:[error localizedDescription] ?: @"It is not a file API Workbench imports."];
      return;
    }
  [_summaryLabel setStringValue:[NSString stringWithFormat:@"%@: %lu request%@.", [collection name],
                                          (unsigned long)[[collection requests] count], [[collection requests] count] == 1 ? @"" : @"s"]];
  [self suggestName:[collection name] besideURL:[self URLOfField:_fileField]];
}

- (OASUService *)targetService
{
  OASUServices *services = _services;

  if (![self isCurl] || [_targetPopup indexOfSelectedItem] <= 0)
    return nil;
  return [services serviceNamed:[_targetPopup titleOfSelectedItem]];
}

- (void)showProblem:(NSString *)problem
{
  [_problemLabel setStringValue:problem ?: @""];
}

- (OASCollection *)typedCollection
{
  NSError *error = nil;
  OASCollection *collection;
  NSData *data, *environment;
  NSArray *variables;

  if ([self isCurl])
    {
      NSString *command = OASUTrimmed([_curlTextView string]);

      if ([command length] == 0)
        {
          [self showProblem:@"Paste a curl command: Copy as cURL in a browser's network tab makes one."];
          return nil;
        }
      collection = [OASCollection collectionWithCurlCommand:command error:&error];
    }
  else
    {
      if ([OASUTrimmed([_fileField stringValue]) length] == 0 || (data = [self dataOfField:_fileField]) == nil)
        {
          [self showProblem:[OASUTrimmed([_fileField stringValue]) length] ? @"There is no file there." : @"Choose the file to import."];
          return nil;
        }
      collection = [OASCollection collectionWithData:data choice:[_choicePopup titleOfSelectedItem] error:&error];
      if (collection != nil && [OASUTrimmed([_environmentField stringValue]) length] > 0)
        {
          environment = [self dataOfField:_environmentField];
          variables = environment ? [OASCollection variablesInPostmanEnvironment:environment error:&error] : nil;
          if (variables == nil)
            {
              [self showProblem:environment ? [error localizedDescription] : @"There is no environment file there."];
              return nil;
            }
          [collection addVariables:variables];
        }
    }
  if (collection == nil)
    [self showProblem:[error localizedDescription]];
  return collection;
}

- (NSString *)choosePath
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
    return nil;
  path = [[panel URL] path];
  if (folder != nil && [path hasPrefix:[folder stringByAppendingString:@"/"]])
    path = [path substringFromIndex:[folder length] + 1];
  return path;
}

- (IBAction)chooseFile:(id)sender
{
  NSString *path = [self choosePath];

  if (path == nil)
    return;
  [_fileField setStringValue:path];
  [self readFile];
}

- (IBAction)chooseEnvironment:(id)sender
{
  NSString *path = [self choosePath];

  if (path != nil)
    [_environmentField setStringValue:path];
}

- (IBAction)choiceChosen:(id)sender
{
  [self readFile];
}

- (IBAction)targetChosen:(id)sender
{
  BOOL new = [self targetService] == nil;
  OASUServices *services = _services;

  [_nameField setEnabled:new];
  [_folderField setEnabled:new];
  [_projectCheckbox setEnabled:new && [[services workbench] project] != nil];
}

- (void)finish:(OASUService *)service import:(OASImport *)import
{
  void (^done)(OASUService *, OASImport *) = _done;

  if (_parent != nil)
    [_parent endSheet:_sheet];
  [_sheet orderOut:nil];
  _done = nil;
  if (done != nil)
    done(service, import);
}

- (IBAction)import:(id)sender
{
  OASUServices *services = _services;
  OASCollection *collection;
  OASUService *target = [self targetService], *service;
  OASImport *import;
  NSString *name = OASUTrimmed([_nameField stringValue]), *folder = OASUTrimmed([_folderField stringValue]);
  NSError *error = nil;

  [_sheet makeFirstResponder:nil];
  if ((collection = [self typedCollection]) == nil)
    return;
  if (target != nil)
    {
      import = [services addCollection:collection toService:target error:&error];
      if (import == nil)
        {
          [self showProblem:[error localizedDescription]];
          return;
        }
      [self finish:target import:import];
      return;
    }
  if ([name length] == 0)
    {
      [self showProblem:@"Name the service: requests choose it by its name."];
      return;
    }
  if ([folder length] == 0)
    {
      [self showProblem:@"Type the folder its description and requests go to."];
      return;
    }
  import = [collection importAsService:name format:OASFormatYAML error:&error];
  service = import ? [services addServiceNamed:name import:import folder:folder
                                     inProject:[_projectCheckbox state] == NSControlStateValueOn error:&error] : nil;
  if (service == nil)
    {
      [self showProblem:[error localizedDescription]];
      return;
    }
  [self finish:service import:import];
}

- (IBAction)cancel:(id)sender
{
  [self finish:nil import:nil];
}

#pragma mark Delegates

- (void)controlTextDidEndEditing:(NSNotification *)notification
{
  if ([notification object] == _fileField)
    [self readFile];
}

- (void)textDidChange:(NSNotification *)notification
{
  NSString *command = OASUTrimmed([_curlTextView string]);
  OASCollection *collection = [command length] ? [OASCollection collectionWithCurlCommand:command error:NULL] : nil;
  NSURL *url = [NSURL URLWithString:[[[collection requests] firstObject] url] ?: @""];

  if ([[url host] length] > 0)
    [self suggestName:[url host] besideURL:nil];
}

- (void)tabView:(NSTabView *)tabView didSelectTabViewItem:(NSTabViewItem *)item
{
  [self showProblem:nil];
  [self targetChosen:nil];
}

@end
