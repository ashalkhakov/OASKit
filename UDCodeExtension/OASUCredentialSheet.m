#import "OASUCredentialSheet.h"

@interface OASUCredentialSheet ()
@property (nonatomic, readwrite, strong) IBOutlet NSWindow *sheet;
@property (nonatomic, readwrite, weak) IBOutlet NSTextField *nameField;
@property (nonatomic, readwrite, weak) IBOutlet NSPopUpButton *typePopup;
@property (nonatomic, readwrite, weak) IBOutlet NSTableView *settingsTable;
@property (nonatomic, strong) IBOutlet NSTableColumn *secretColumn;
@property (nonatomic, readwrite, weak) IBOutlet NSTextField *problemLabel;
@property (nonatomic, weak) IBOutlet NSButton *saveButton;
@end

@implementation OASUCredentialSheet
{
  NSArray *_nibObjects;
  NSWindow *_parent;
  void (^_done)(OASCredential *);
  OASCredential *_credential;
  id<OASSecretStoring> _store;
  /* The rows: the type's settings, then its secrets; what is typed. */
  NSArray<NSString *> *_rows;
  NSMutableDictionary<NSString *, NSString *> *_values;
}

- (instancetype)initWithCredential:(OASCredential *)credential secretStore:(id<OASSecretStoring>)store
{
  NSArray *objects = nil;
  NSNib *nib;
  NSUInteger chosen;

  if ((self = [super init]) == nil)
    return nil;
  nib = [[NSNib alloc] initWithNibNamed:@"OASUCredentialSheet" bundle:[NSBundle bundleForClass:[OASUCredentialSheet class]]];
  if (![nib instantiateWithOwner:self topLevelObjects:&objects] || _sheet == nil)
    return nil;
  _nibObjects = objects;
  _credential = credential;
  _store = store;
  _values = [NSMutableDictionary dictionary];
  [_settingsTable removeTableColumn:_secretColumn];
  [_sheet setTitle:credential ? @"Edit Credential" : @"Add Credential"];
  [_saveButton setTitle:credential ? @"Save" : @"Add"];
  [_nameField setStringValue:[credential name] ?: @""];
  [_problemLabel setStringValue:@""];
  [_typePopup removeAllItems];
  for (Class type in [OASCredential credentialClasses])
    [_typePopup addItemWithTitle:[type displayName]];
  chosen = credential ? [[OASCredential credentialClasses] indexOfObject:[credential class]] : 0;
  [_typePopup selectItemAtIndex:chosen == NSNotFound ? 0 : (NSInteger)chosen];
  for (NSString *name in [[credential class] settingNames])
    [_values setObject:[credential settingNamed:name] ?: @"" forKey:name];
  for (NSString *name in [[credential class] secretNames])
    [_values setObject:[credential secretNamed:name] ?: @"" forKey:name];
  [self typeChosen:nil];
  return self;
}

- (void)beginSheetForWindow:(NSWindow *)window done:(void (^)(OASCredential *))done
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

- (Class)credentialClass
{
  NSArray *classes = [OASCredential credentialClasses];
  NSInteger chosen = [_typePopup indexOfSelectedItem];

  return chosen >= 0 && (NSUInteger)chosen < [classes count] ? [classes objectAtIndex:chosen] : [classes firstObject];
}

- (IBAction)typeChosen:(id)sender
{
  Class type = [self credentialClass];

  _rows = [[type settingNames] arrayByAddingObjectsFromArray:[type secretNames]];
  [_settingsTable reloadData];
}

- (void)setValue:(NSString *)value forRow:(NSString *)name
{
  [_values setObject:value ?: @"" forKey:name];
}

- (OASCredential *)typedCredential
{
  NSCharacterSet *space = [NSCharacterSet whitespaceAndNewlineCharacterSet];
  NSString *name = [[_nameField stringValue] stringByTrimmingCharactersInSet:space];
  Class type = [self credentialClass];
  NSMutableDictionary *settings = [NSMutableDictionary dictionary];
  NSMutableDictionary *plist;
  OASCredential *credential;

  if ([name length] == 0)
    {
      [_problemLabel setStringValue:@"Name it: services choose it by its name."];
      return nil;
    }
  for (NSString *setting in [type settingNames])
    if ([[_values objectForKey:setting] length] > 0)
      [settings setObject:[_values objectForKey:setting] forKey:setting];
  plist = [NSMutableDictionary dictionaryWithObjectsAndKeys:[type type], @"type", name, @"name", settings, @"settings", nil];
  if (_credential != nil)
    [plist setObject:[_credential identifier] forKey:@"identifier"];
  credential = [OASCredential credentialWithPropertyList:plist];
  [credential setSecretStore:_store];
  for (NSString *secret in [type secretNames])
    [credential setSecret:[[_values objectForKey:secret] length] > 0 ? [_values objectForKey:secret] : nil named:secret];
  [_problemLabel setStringValue:@""];
  return credential;
}

- (void)finish:(OASCredential *)credential
{
  void (^done)(OASCredential *) = _done;

  if (_parent != nil)
    [_parent endSheet:_sheet];
  [_sheet orderOut:nil];
  _done = nil;
  if (done != nil)
    done(credential);
}

- (IBAction)save:(id)sender
{
  OASCredential *credential;

  [_sheet makeFirstResponder:nil];
  credential = [self typedCredential];
  if (credential != nil)
    [self finish:credential];
}

- (IBAction)cancel:(id)sender
{
  [self finish:nil];
}

#pragma mark NSTableViewDataSource

- (NSInteger)numberOfRowsInTableView:(NSTableView *)table
{
  return (NSInteger)[_rows count];
}

- (NSString *)rowAt:(NSInteger)row
{
  return row >= 0 && (NSUInteger)row < [_rows count] ? [_rows objectAtIndex:row] : nil;
}

- (id)tableView:(NSTableView *)table objectValueForTableColumn:(NSTableColumn *)column row:(NSInteger)row
{
  NSString *name = [self rowAt:row];

  if ([[column identifier] isEqualToString:@"name"])
    return name;
  return [_values objectForKey:name] ?: @"";
}

- (void)tableView:(NSTableView *)table setObjectValue:(id)value forTableColumn:(NSTableColumn *)column row:(NSInteger)row
{
  NSString *name = [self rowAt:row];

  if (name != nil && [[column identifier] isEqualToString:@"value"])
    [self setValue:[value description] forRow:name];
}

/* A secret's value typed hidden. */
- (NSCell *)tableView:(NSTableView *)table dataCellForTableColumn:(NSTableColumn *)column row:(NSInteger)row
{
  if (column != nil && [[column identifier] isEqualToString:@"value"]
      && [[[self credentialClass] secretNames] containsObject:[self rowAt:row]])
    return [_secretColumn dataCell];
  return [column dataCell];
}

@end
