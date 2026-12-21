#import "OASUNewRequestSheet.h"
#import "OASUServices.h"
#import "OASUServiceSheet.h"

@interface OASUNewRequestSheet ()
@property (nonatomic, readwrite, strong) IBOutlet NSWindow *sheet;
@property (nonatomic, readwrite, weak) IBOutlet NSPopUpButton *servicePopup;
@property (nonatomic, readwrite, weak) IBOutlet NSPopUpButton *operationPopup;
@property (nonatomic, readwrite, weak) IBOutlet NSTextField *problemLabel;
@property (nonatomic, readwrite, weak) IBOutlet NSButton *createButton;
@property (nonatomic, readwrite, weak) IBOutlet NSButton *previousButton;
@end

@implementation OASUNewRequestSheet
{
  NSArray *_nibObjects;
  NSWindow *_parent;
  void (^_done)(OASUService *, OASOperation *);
  __weak OASUServices *_services;
  OASUService *_service;
  /* Its description: its operations are of it. */
  OASDocument *_description;
  OASUServiceSheet *_serviceSheet;
}

- (instancetype)initWithServices:(OASUServices *)services service:(OASUService *)service
{
  NSArray *objects = nil;
  NSNib *nib;

  if ((self = [super init]) == nil)
    return nil;
  nib = [[NSNib alloc] initWithNibNamed:@"OASUNewRequestSheet" bundle:[NSBundle bundleForClass:[OASUNewRequestSheet class]]];
  if (![nib instantiateWithOwner:self topLevelObjects:&objects] || _sheet == nil)
    return nil;
  _nibObjects = objects;
  _services = services;
  [self chooseService:service ?: [[services services] firstObject]];
  return self;
}

- (void)beginSheetForWindow:(NSWindow *)window done:(void (^)(OASUService *, OASOperation *))done
{
  _done = [done copy];
  _parent = window;
  [_previousButton setHidden:_previous == nil];
  if (window != nil)
    [window beginSheet:_sheet completionHandler:nil];
  else
    {
      [_sheet center];
      [_sheet makeKeyAndOrderFront:nil];
    }
}

- (OASUService *)chosenService
{
  return _service;
}

- (OASOperation *)chosenOperation
{
  id operation = [[_operationPopup selectedItem] representedObject];

  return [operation isKindOfClass:[OASOperation class]] ? operation : nil;
}

- (void)chooseService:(OASUService *)service
{
  OASUServices *services = _services;
  NSError *error = nil;
  OASDocument *description = service ? [services descriptionOfService:service error:&error] : nil;

  _service = service;
  _description = description;
  [_servicePopup removeAllItems];
  for (OASUService *each in [services services])
    {
      [_servicePopup addItemWithTitle:[each name]];
      [[_servicePopup lastItem] setRepresentedObject:each];
    }
  if (service != nil)
    [_servicePopup selectItemAtIndex:[_servicePopup indexOfItemWithRepresentedObject:service]];
  [_servicePopup setEnabled:[[services services] count] > 0];

  [_operationPopup removeAllItems];
  for (OASOperation *operation in [description operations])
    {
      [_operationPopup addItemWithTitle:[operation choiceTitle]];
      [[_operationPopup lastItem] setRepresentedObject:operation];
    }
  [_operationPopup setEnabled:[[description operations] count] > 0];

  if ([[services services] count] == 0)
    [_problemLabel setStringValue:@"This window has no services: add one, with its OpenAPI description."];
  else if (description == nil)
    [_problemLabel setStringValue:error ? [error localizedDescription] : @"Its description does not read."];
  else if ([[description operations] count] == 0)
    [_problemLabel setStringValue:@"Its description has no operations."];
  else
    [_problemLabel setStringValue:@""];
  [_createButton setEnabled:[self chosenOperation] != nil];
}

- (IBAction)serviceChosen:(id)sender
{
  OASUService *service = [[_servicePopup selectedItem] representedObject];

  if (service != _service)
    [self chooseService:service];
}

- (IBAction)operationChosen:(id)sender
{
  [_createButton setEnabled:[self chosenOperation] != nil];
}

- (IBAction)addService:(id)sender
{
  OASUServices *services = _services;
  __weak OASUNewRequestSheet *weakSelf = self;

  _serviceSheet = [[OASUServiceSheet alloc] initWithService:nil services:services];
  [_serviceSheet beginSheetForWindow:_sheet done:^(OASUService *typed) {
    OASUNewRequestSheet *strongSelf = weakSelf;

    if (typed != nil)
      {
        [services addService:typed];
        [strongSelf chooseService:[services serviceNamed:[typed name]]];
      }
    if (strongSelf != nil)
      strongSelf->_serviceSheet = nil;
  }];
}

- (void)endWithService:(OASUService *)service operation:(OASOperation *)operation
{
  void (^done)(OASUService *, OASOperation *) = _done;

  _done = nil;
  if (_parent != nil)
    [_parent endSheet:_sheet];
  [_sheet orderOut:nil];
  if (done != nil)
    done(service, operation);
}

- (IBAction)create:(id)sender
{
  OASOperation *operation = [self chosenOperation];

  if (operation == nil)
    {
      NSBeep();
      return;
    }
  [self endWithService:_service operation:operation];
}

- (IBAction)cancel:(id)sender
{
  [self endWithService:nil operation:nil];
}

- (IBAction)goPrevious:(id)sender
{
  void (^previous)(void) = _previous;

  [self endWithService:nil operation:nil];
  if (previous != nil)
    previous();
}

@end
