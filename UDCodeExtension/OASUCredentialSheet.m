#import "OASUCredentialSheet.h"
#import "OASUCredentialFieldRow.h"

/* Above the form (name, type) and below it (the buttons); the most the form
 * shows before it scrolls. */
static const CGFloat OASUSheetTop = 98, OASUSheetBottom = 60, OASUFormMost = 440;
/* Between rows, and above the first. */
static const CGFloat OASURowGap = 4, OASUFormMargin = 6;

@implementation OASUFormView

- (BOOL)isFlipped
{
  return YES;
}

@end

@interface OASUCredentialSheet ()
@property (nonatomic, readwrite, strong) IBOutlet NSWindow *sheet;
@property (nonatomic, readwrite, weak) IBOutlet NSTextField *nameField;
@property (nonatomic, readwrite, weak) IBOutlet NSTextField *nameProblem;
@property (nonatomic, readwrite, weak) IBOutlet NSPopUpButton *typePopup;
@property (nonatomic, weak) IBOutlet NSScrollView *formScroll;
@property (nonatomic, readwrite, weak) IBOutlet NSView *form;
@property (nonatomic, weak) IBOutlet NSButton *saveButton;
@end

@implementation OASUCredentialSheet
{
  NSArray *_nibObjects;
  NSWindow *_parent;
  void (^_done)(OASCredential *);
  id<OASSecretStoring> _store;
  /* What is edited: the credential's draft, of the type chosen. */
  OASCredential *_draft;
  NSArray<OASUCredentialFieldRow *> *_rows;
  BOOL _showsProblems;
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
  _store = store;
  _draft = [credential draft];
  [_form setAutoresizesSubviews:NO];
  [_nameProblem setTextColor:[NSColor respondsToSelector:@selector(systemRedColor)] ? [NSColor systemRedColor] : [NSColor redColor]];
  [_nameProblem setStringValue:@""];
  [_sheet setTitle:credential ? @"Edit Credential" : @"Add Credential"];
  [_saveButton setTitle:credential ? @"Save" : @"Add"];
  [_nameField setStringValue:[credential name] ?: @""];
  [_typePopup removeAllItems];
  for (Class type in [OASCredential credentialClasses])
    [_typePopup addItemWithTitle:[type displayName]];
  chosen = credential ? [[OASCredential credentialClasses] indexOfObject:[credential class]] : 0;
  [_typePopup selectItemAtIndex:chosen == NSNotFound ? 0 : (NSInteger)chosen];
  [self typeChosen:nil];
  [_sheet setInitialFirstResponder:_nameField];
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

- (NSArray *)rows
{
  return _rows;
}

- (OASUCredentialFieldRow *)rowForField:(NSString *)name
{
  for (OASUCredentialFieldRow *row in _rows)
    if ([[[row field] name] isEqualToString:name])
      return row;
  return nil;
}

- (IBAction)typeChosen:(id)sender
{
  Class type = [self credentialClass];
  NSMutableArray *rows = [NSMutableArray array];
  __weak OASUCredentialSheet *weakSelf = self;

  if (_draft == nil)
    _draft = [[type alloc] initWithName:@""];
  else if ([_draft class] != type)
    _draft = [_draft draftOfClass:type];
  for (OASUCredentialFieldRow *row in _rows)
    [[row view] removeFromSuperview];
  for (OASCredentialField *field in [type fields])
    {
      OASUCredentialFieldRow *row = [[OASUCredentialFieldRow alloc] initWithField:field credential:_draft];

      if (row == nil)
        continue;
      [row setChanged:^(OASUCredentialFieldRow *changed) {
        [weakSelf showProblems];
      }];
      [_form addSubview:[row view]];
      [rows addObject:row];
    }
  _rows = rows;
  [self showProblems];
  if ([_sheet respondsToSelector:@selector(recalculateKeyViewLoop)])
    [_sheet recalculateKeyViewLoop];
}

/* Each row's problem, once adding was tried; the rows laid out, the sheet
 * as tall as they need. */
- (void)showProblems
{
  NSString *name = [[_nameField stringValue] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
  CGFloat y = OASUFormMargin, width = NSWidth([[_formScroll contentView] bounds]), shown;
  NSRect frame;

  [_nameProblem setStringValue:_showsProblems && [name length] == 0 ? @"Name it: services choose it by its name." : @""];
  for (OASUCredentialFieldRow *row in _rows)
    {
      [row showProblem:_showsProblems ? [_draft problemOfField:[row field]] : nil];
      [[row view] setFrame:NSMakeRect(0, y, width, [row height])];
      y += [row height] + OASURowGap;
    }
  shown = MIN(y, OASUFormMost);
  [_form setFrame:NSMakeRect(0, 0, width, y)];
  frame = [_sheet frame];
  frame.size = [_sheet frameRectForContentRect:NSMakeRect(0, 0, NSWidth([[_sheet contentView] frame]),
                                                          OASUSheetTop + shown + OASUSheetBottom)].size;
  frame.origin.y = NSMaxY([_sheet frame]) - frame.size.height;
  [_sheet setFrame:frame display:[_sheet isVisible]];
  [_form setNeedsDisplay:YES];
}

- (void)controlTextDidChange:(NSNotification *)notification
{
  if (_showsProblems)
    [self showProblems];
}

- (OASCredential *)typedCredential
{
  NSString *name = [[_nameField stringValue] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];

  _showsProblems = YES;
  [self showProblems];
  if ([name length] == 0 || ![_draft isComplete])
    return nil;
  [_draft setName:name];
  [_draft moveSecretsToStore:_store];
  return _draft;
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

@end
