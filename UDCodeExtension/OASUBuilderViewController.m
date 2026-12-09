#import "OASUBuilderViewController.h"
#import "OASUServices.h"
#import <OASKit/OASRequestFile.h>
#import <UDCodeKit/UDCodeDocument.h>
#import <UDPieceTable/UDTextModel.h>

@interface OASUBuilderViewController ()
@property (nonatomic, readwrite, weak) IBOutlet NSPopUpButton *servicePopup;
@property (nonatomic, readwrite, weak) IBOutlet NSPopUpButton *operationPopup;
@property (nonatomic, readwrite, weak) IBOutlet NSTextField *requestLabel;
@property (nonatomic, readwrite, weak) IBOutlet NSButton *executeButton;
@property (nonatomic, readwrite, weak) IBOutlet NSTableView *parametersTable;
@property (nonatomic, readwrite, weak) IBOutlet NSPopUpButton *mediaTypePopup;
@property (nonatomic, readwrite, strong) IBOutlet NSTextView *bodyView;
@end

@implementation OASUBuilderViewController
{
  OASRequestFile *_file;
  /* The service's description, and the operation's parameters. */
  OASDocument *_description;
  NSArray<OASParameter *> *_parameters;
  BOOL _writing;
}

- (instancetype)initWithServices:(OASUServices *)services document:(UDCodeDocument *)document
{
  NSNotificationCenter *center = [NSNotificationCenter defaultCenter];

  if ((self = [super initWithNibName:@"OASUBuilder" bundle:[NSBundle bundleForClass:[OASUBuilderViewController class]]]) == nil)
    return nil;
  _services = services;
  _document = document;
  _parameters = @[];
  [self setTitle:@"Request"];
  [center addObserver:self selector:@selector(textModelDidChange:) name:UDTextModelDidChangeNotification object:[document textModel]];
  [center addObserver:self selector:@selector(servicesDidChange:) name:OASUServicesDidChangeNotification object:services];
  [self read];
  return self;
}

- (void)dealloc
{
  [[NSNotificationCenter defaultCenter] removeObserver:self];
  [NSObject cancelPreviousPerformRequestsWithTarget:self];
}

/* gnustep-gui has no -viewDidLoad. */
- (void)loadView
{
  [super loadView];
  [_bodyView setFont:[NSFont userFixedPitchFontOfSize:0]];
  [_requestLabel setFont:[NSFont userFixedPitchFontOfSize:11]];
#ifndef GNUSTEP
  [_bodyView setAutomaticQuoteSubstitutionEnabled:NO];
#endif
  [self show];
}

- (OASRequestFile *)file
{
  return [_file copy];
}

#pragma mark Reading

- (void)read
{
  NSData *data = [[[_document textModel] getValue] dataUsingEncoding:NSUTF8StringEncoding];
  OASRequestFile *file = [OASRequestFile fileWithData:data ?: [NSData data] error:NULL];

  _file = file ?: [OASRequestFile fileWithData:[NSData data] error:NULL];
  [self readDescription];
  [self show];
}

/* The chosen service's description, and the chosen operation's
 * parameters. */
- (void)readDescription
{
  OASUServices *services = _services;
  OASUService *service = [_file serviceName] ? [services serviceNamed:[_file serviceName]] : nil;
  OASOperation *operation;

  _description = service ? [services descriptionOfService:service error:NULL] : nil;
  operation = _description ? [_file operationIn:_description] : nil;
  _parameters = [operation effectiveParameters] ?: @[];
}

- (void)textModelDidChange:(NSNotification *)notification
{
  if (!_writing)
    [self read];
}

- (void)servicesDidChange:(NSNotification *)notification
{
  [self readDescription];
  [self show];
}

#pragma mark Showing

- (void)show
{
  OASUServices *services = _services;
  OASOperation *chosen = _description ? [_file operationIn:_description] : nil;
  OASRequestBody *body = [chosen requestBody] ? [_description resolve:[chosen requestBody]] : nil;

  if (![self isViewLoaded])
    return;
  [_servicePopup removeAllItems];
  for (OASUService *service in [services services])
    [_servicePopup addItemWithTitle:[service name]];
  if ([_file serviceName] && [_servicePopup indexOfItemWithTitle:[_file serviceName]] < 0)
    [_servicePopup addItemWithTitle:[_file serviceName]];
  if ([_file serviceName])
    [_servicePopup selectItemWithTitle:[_file serviceName]];
  else
    {
      [_servicePopup insertItemWithTitle:@"Choose a service" atIndex:0];
      [_servicePopup selectItemAtIndex:0];
    }

  [_operationPopup removeAllItems];
  for (OASOperation *operation in [_description operations])
    {
      NSString *title = [NSString stringWithFormat:@"%@ %@", [[operation method] uppercaseString], [operation path]];

      if ([operation operationId])
        title = [NSString stringWithFormat:@"%@ — %@", title, [operation operationId]];
      [_operationPopup addItemWithTitle:title];
      [[_operationPopup lastItem] setRepresentedObject:operation];
    }
  if (chosen != nil)
    [_operationPopup selectItemAtIndex:[_operationPopup indexOfItemWithRepresentedObject:chosen]];
  else
    {
      [_operationPopup insertItemWithTitle:[_file operationId] ? [NSString stringWithFormat:@"No operation %@", [_file operationId]]
                                                               : @"Choose an operation" atIndex:0];
      [_operationPopup selectItemAtIndex:0];
    }

  [_mediaTypePopup removeAllItems];
  for (NSString *type in [[body content] keys])
    [_mediaTypePopup addItemWithTitle:type];
  if ([_file mediaType] && [_mediaTypePopup indexOfItemWithTitle:[_file mediaType]] < 0)
    [_mediaTypePopup addItemWithTitle:[_file mediaType]];
  if ([_file mediaType])
    [_mediaTypePopup selectItemWithTitle:[_file mediaType]];
  [_mediaTypePopup setEnabled:[_mediaTypePopup numberOfItems] > 0];
  [_bodyView setEditable:body != nil || [[_file bodyText] length] > 0];
  if (![[_bodyView string] isEqualToString:[_file bodyText] ?: @""])
    [_bodyView setString:[_file bodyText] ?: @""];

  [_parametersTable reloadData];
  [self showRequestLine];
}

/* GET https://…, or why there is no request. */
- (void)showRequestLine
{
  OASUServices *services = _services;
  NSError *error = nil;
  NSURLRequest *request = [services URLRequestOfFile:_file error:&error];

  if (request != nil)
    {
      [_requestLabel setStringValue:[NSString stringWithFormat:@"%@ %@", [request HTTPMethod], [[request URL] absoluteString]]];
      [_requestLabel setTextColor:[NSColor labelColor]];
    }
  else
    {
      [_requestLabel setStringValue:[error localizedDescription] ?: @"No request."];
      [_requestLabel setTextColor:[NSColor secondaryLabelColor]];
    }
}

#pragma mark Writing

- (void)scheduleWrite
{
  [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(write) object:nil];
  [self performSelector:@selector(write) withObject:nil afterDelay:0.4];
  [self showRequestLine];
}

- (void)write
{
  UDTextModel *model = [_document textModel];
  NSString *text = [_file text];
  UDRange all;

  [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(write) object:nil];
  if ([text isEqualToString:[model getValue]])
    return;
  all = [model validateRange:(UDRange){ 1, 1, NSIntegerMax, NSIntegerMax }];
  _writing = YES;
  [model applyEdits:@[ [[UDTextModelEdit alloc] initWithRange:all text:text] ]];
  _writing = NO;
}

#pragma mark Parameters and the body

- (NSInteger)numberOfRowsInTableView:(NSTableView *)table
{
  return (NSInteger)[_parameters count];
}

- (OASParameter *)parameterAt:(NSInteger)row
{
  return row >= 0 && (NSUInteger)row < [_parameters count] ? [_parameters objectAtIndex:row] : nil;
}

- (id)tableView:(NSTableView *)table objectValueForTableColumn:(NSTableColumn *)column row:(NSInteger)row
{
  OASParameter *parameter = [self parameterAt:row];
  NSString *identifier = [column identifier];

  if ([identifier isEqualToString:@"name"])
    return [[parameter required] boolValue] ? [[parameter name] stringByAppendingString:@" *"] : [parameter name];
  if ([identifier isEqualToString:@"in"])
    return [parameter location];
  if ([identifier isEqualToString:@"about"])
    return [[[parameter descriptionText] componentsSeparatedByString:@"\n"] firstObject] ?: @"";
  return [[_file values] objectForKey:[parameter name]] ?: @"";
}

- (void)tableView:(NSTableView *)table setObjectValue:(id)value forTableColumn:(NSTableColumn *)column row:(NSInteger)row
{
  OASParameter *parameter = [self parameterAt:row];
  NSMutableDictionary *values;
  NSString *text = [value description] ?: @"";

  if (parameter == nil || ![[column identifier] isEqualToString:@"value"])
    return;
  values = [[_file values] mutableCopy];
  if ([text length] > 0)
    [values setObject:text forKey:[parameter name]];
  else
    [values removeObjectForKey:[parameter name]];
  [_file setValues:values];
  [self scheduleWrite];
}

- (void)textDidChange:(NSNotification *)notification
{
  if ([notification object] != _bodyView)
    return;
  [_file setBodyText:[[_bodyView string] copy]];
  [self scheduleWrite];
}

#pragma mark Actions

- (IBAction)serviceChosen:(id)sender
{
  OASUServices *services = _services;
  NSString *name = [_servicePopup titleOfSelectedItem];

  if ([services serviceNamed:name ?: @""] == nil || [name isEqualToString:[_file serviceName]])
    return;
  [_file setServiceName:name];
  [self readDescription];
  [self write];
  [self show];
}

/* Another operation: its request set up anew, its samples in. */
- (IBAction)operationChosen:(id)sender
{
  OASOperation *operation = [[_operationPopup selectedItem] representedObject];

  if (![operation isKindOfClass:[OASOperation class]] || operation == [_file operationIn:_description])
    return;
  _file = [OASRequestFile fileForOperation:operation service:[_file serviceName]];
  [self readDescription];
  [self write];
  [self show];
}

- (IBAction)mediaTypeChosen:(id)sender
{
  NSString *type = [_mediaTypePopup titleOfSelectedItem];

  if (type == nil || [type isEqualToString:[_file mediaType]])
    return;
  [_file setMediaType:type];
  [self write];
  [self showRequestLine];
}

- (IBAction)execute:(id)sender
{
  OASUServices *services = _services;
  NSError *error = nil;
  OASOperation *operation = _description ? [_file operationIn:_description] : nil;
  NSString *title = [_document displayName] ?: [operation operationId] ?: @"Request";

  [[[self view] window] makeFirstResponder:nil];
  [self write];
  if (![services sendRequestFile:_file title:title error:&error])
    {
      [_requestLabel setStringValue:[error localizedDescription] ?: @"No request."];
      [_requestLabel setTextColor:[NSColor systemRedColor]];
      NSBeep();
    }
}

- (NSString *)curl
{
  OASUServices *services = _services;
  NSURLRequest *request = [services URLRequestOfFile:_file error:NULL];

  return request ? [request oas_curlCommand] : nil;
}

- (IBAction)showCurl:(id)sender
{
  OASUServices *services = _services;
  NSString *curl = [self curl];
  NSString *name = [[[_document displayName] stringByDeletingPathExtension] ?: @"Request" stringByAppendingString:@" (curl)"];

  if (curl == nil)
    {
      NSBeep();
      return;
    }
  [[services workbench] openUntitledDocumentWithText:curl languageMode:@"bash" name:name];
}

- (IBAction)copyCurl:(id)sender
{
  NSString *curl = [self curl];
  NSPasteboard *board = [NSPasteboard generalPasteboard];

  if (curl == nil)
    {
      NSBeep();
      return;
    }
  [board declareTypes:@[ NSPasteboardTypeString ] owner:nil];
  [board setString:curl forType:NSPasteboardTypeString];
}

@end
