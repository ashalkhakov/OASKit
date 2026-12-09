#import "OASUCredentialFieldRow.h"

/* What the problem line under a control takes. */
static const CGFloat OASUProblemLine = 16;

static NSColor *OASUProblemColor(void)
{
  return [NSColor respondsToSelector:@selector(systemRedColor)] ? [NSColor systemRedColor] : [NSColor redColor];
}

static NSColor *OASUMarkColor(void)
{
  return [NSColor respondsToSelector:@selector(secondaryLabelColor)] ? [NSColor secondaryLabelColor] : [NSColor grayColor];
}

@interface OASUCredentialFieldRow ()
@property (nonatomic, strong) IBOutlet NSView *textRow;
@property (nonatomic, strong) IBOutlet NSView *secretRow;
@property (nonatomic, strong) IBOutlet NSView *numberRow;
@property (nonatomic, strong) IBOutlet NSView *choiceRow;
@property (nonatomic, strong) IBOutlet NSView *longTextRow;
@property (nonatomic, strong) IBOutlet NSView *fileRow;
@property (nonatomic, strong) IBOutlet NSView *headersRow;
@property (nonatomic, weak) IBOutlet NSTextView *longTextView;
@property (nonatomic, readwrite, strong, nullable) IBOutlet NSTableView *headersTable;
@end

@implementation OASUCredentialFieldRow
{
  NSArray *_nibObjects;
  OASCredential *_credential;
  CGFloat _fullHeight;
  NSString *_problem;
  /* Headers: [name, value] pairs as they are typed. */
  NSMutableArray<NSMutableArray *> *_pairs;
}

- (instancetype)initWithField:(OASCredentialField *)field credential:(OASCredential *)credential
{
  NSArray *objects = nil;
  NSNib *nib;

  if ((self = [super init]) == nil)
    return nil;
  nib = [[NSNib alloc] initWithNibNamed:@"OASUCredentialField" bundle:[NSBundle bundleForClass:[OASUCredentialFieldRow class]]];
  if (![nib instantiateWithOwner:self topLevelObjects:&objects])
    return nil;
  _nibObjects = objects;
  _field = field;
  _credential = credential;
  switch ([field kind])
    {
    case OASCredentialFieldSecret:
      _view = _secretRow;
      break;
    case OASCredentialFieldNumber:
      _view = _numberRow;
      break;
    case OASCredentialFieldChoice:
      _view = _choiceRow;
      break;
    case OASCredentialFieldLongText:
      _view = _longTextRow;
      _textView = _longTextView;
      break;
    case OASCredentialFieldSecretFile:
      _view = _fileRow;
      _fileStatus = [_view viewWithTag:2];
      break;
    case OASCredentialFieldHeaders:
      _view = _headersRow;
      break;
    default:
      _view = _textRow;
      break;
    }
  if (_view == nil)
    return nil;
  if ([field kind] != OASCredentialFieldHeaders)
    _headersTable = nil;
  if (_fileStatus == nil && _textView == nil && _headersTable == nil)
    _control = [_view viewWithTag:2];
  _label = [_view viewWithTag:1];
  _problemLabel = [_view viewWithTag:3];
  [_problemLabel setTextColor:OASUProblemColor()];
  [[_view viewWithTag:4] setStringValue:[field unit] ?: @""];
  _fullHeight = NSHeight([_view frame]);
  [self describe];
  [self load];
  [self showProblem:nil];
  return self;
}

/* The label, the hint, the choices. */
- (void)describe
{
  NSString *hint = [_field hint];

  [_label setToolTip:hint];
  [_control setToolTip:hint];
  [_textView setToolTip:hint];
  [_headersTable setToolTip:hint];
  [[_fileStatus superview] setToolTip:hint];
  if ([_control isKindOfClass:[NSTextField class]])
    [[(NSTextField *)_control cell] setPlaceholderString:[_field example] ?: hint];
  if ([_control isKindOfClass:[NSPopUpButton class]])
    {
      [(NSPopUpButton *)_control removeAllItems];
      for (NSString *title in [_field choiceTitles])
        [(NSPopUpButton *)_control addItemWithTitle:title];
    }
  if (_textView != nil)
    {
      [_textView setRichText:NO];
      [_textView setFont:[NSFont userFixedPitchFontOfSize:11]];
    }
}

- (void)showLabel
{
  NSMutableAttributedString *text = [[NSMutableAttributedString alloc] init];
  NSDictionary *plain = @{ NSFontAttributeName : [NSFont systemFontOfSize:[NSFont systemFontSize]],
                           NSForegroundColorAttributeName : _problem ? OASUProblemColor() : [NSColor controlTextColor] };

  NSMutableParagraphStyle *right = [[NSMutableParagraphStyle alloc] init];

  [right setAlignment:NSTextAlignmentRight];
  [right setLineBreakMode:NSLineBreakByTruncatingTail];
  if ([_field isRequired])
    [text appendAttributedString:[[NSAttributedString alloc] initWithString:@"✱ " attributes:@{
      NSFontAttributeName : [NSFont systemFontOfSize:[NSFont smallSystemFontSize]], NSForegroundColorAttributeName : OASUMarkColor() }]];
  [text appendAttributedString:[[NSAttributedString alloc] initWithString:[[_field label] stringByAppendingString:@":"]
                                                               attributes:plain]];
  [text addAttribute:NSParagraphStyleAttributeName value:right range:NSMakeRange(0, [text length])];
  [_label setAttributedStringValue:text];
}

/* The control shows the credential's value. */
- (void)load
{
  id value = [_credential valueOfField:_field];
  NSUInteger chosen;

  switch ([_field kind])
    {
    case OASCredentialFieldChoice:
      chosen = value != nil ? [[_field choices] indexOfObject:value] : 0;
      [(NSPopUpButton *)_control selectItemAtIndex:chosen == NSNotFound ? 0 : (NSInteger)chosen];
      break;
    case OASCredentialFieldLongText:
      [_textView setString:value ?: @""];
      break;
    case OASCredentialFieldSecretFile:
      [self showFile:value];
      break;
    case OASCredentialFieldHeaders:
      _pairs = [NSMutableArray array];
      for (NSArray *pair in value)
        [_pairs addObject:[pair mutableCopy]];
      [_headersTable reloadData];
      break;
    default:
      [_control setStringValue:value ?: @""];
      break;
    }
}

- (void)showFile:(NSData *)contents
{
  [_fileStatus setStringValue:[contents length] > 0
                 ? [NSString stringWithFormat:@"Chosen (%lu bytes)", (unsigned long)[contents length]]
                 : @"None chosen"];
}

/* What the control shows goes to the credential. */
- (void)store
{
  NSInteger chosen;

  switch ([_field kind])
    {
    case OASCredentialFieldChoice:
      chosen = [(NSPopUpButton *)_control indexOfSelectedItem];
      [_credential setValue:chosen >= 0 && (NSUInteger)chosen < [[_field choices] count]
                              ? [[_field choices] objectAtIndex:(NSUInteger)chosen] : nil
                    ofField:_field];
      break;
    case OASCredentialFieldLongText:
      [_credential setValue:[[_textView string] copy] ofField:_field];
      break;
    case OASCredentialFieldSecretFile:
      return;
    case OASCredentialFieldHeaders:
      [_credential setValue:_pairs ofField:_field];
      break;
    default:
      [_credential setValue:[_control stringValue] ofField:_field];
      break;
    }
  if (_changed != nil)
    _changed(self);
}

- (CGFloat)height
{
  return _fullHeight - (_problem != nil ? 0 : OASUProblemLine);
}

- (void)showProblem:(NSString *)problem
{
  _problem = [problem copy];
  [_problemLabel setStringValue:problem ?: @""];
  [_problemLabel setHidden:problem == nil];
  [self showLabel];
}

- (void)setFileContents:(NSData *)contents
{
  [_credential setValue:contents ofField:_field];
  [self showFile:contents];
  if (_changed != nil)
    _changed(self);
}

#pragma mark Actions

- (IBAction)controlChanged:(id)sender
{
  [self store];
}

- (void)controlTextDidChange:(NSNotification *)notification
{
  [self store];
}

- (void)textDidChange:(NSNotification *)notification
{
  [self store];
}

- (IBAction)chooseFile:(id)sender
{
  NSOpenPanel *panel = [NSOpenPanel openPanel];

  [panel setCanChooseDirectories:NO];
  [panel setAllowsMultipleSelection:NO];
  [panel setMessage:[_field hint]];
  if ([panel runModal] == NSModalResponseOK && [panel URL] != nil)
    [self setFileContents:[NSData dataWithContentsOfURL:[panel URL]]];
}

- (IBAction)clearFile:(id)sender
{
  [self setFileContents:nil];
}

- (IBAction)addHeader:(id)sender
{
  NSInteger row = (NSInteger)[_pairs count];

  [_pairs addObject:[NSMutableArray arrayWithObjects:@"", @"", nil]];
  [_headersTable reloadData];
  [_headersTable selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)row] byExtendingSelection:NO];
  if ([_headersTable window] != nil)
    [_headersTable editColumn:0 row:row withEvent:nil select:YES];
}

- (IBAction)removeHeader:(id)sender
{
  NSInteger row = [_headersTable selectedRow];

  if (row < 0 || (NSUInteger)row >= [_pairs count])
    return;
  [_headersTable abortEditing];
  [_pairs removeObjectAtIndex:(NSUInteger)row];
  [_headersTable reloadData];
  [self store];
}

#pragma mark The headers' table

- (NSInteger)numberOfRowsInTableView:(NSTableView *)table
{
  return (NSInteger)[_pairs count];
}

- (id)tableView:(NSTableView *)table objectValueForTableColumn:(NSTableColumn *)column row:(NSInteger)row
{
  if (row < 0 || (NSUInteger)row >= [_pairs count])
    return nil;
  return [[_pairs objectAtIndex:(NSUInteger)row] objectAtIndex:[[column identifier] isEqualToString:@"name"] ? 0 : 1];
}

- (void)tableView:(NSTableView *)table setObjectValue:(id)value forTableColumn:(NSTableColumn *)column row:(NSInteger)row
{
  if (row < 0 || (NSUInteger)row >= [_pairs count])
    return;
  [[_pairs objectAtIndex:(NSUInteger)row] replaceObjectAtIndex:[[column identifier] isEqualToString:@"name"] ? 0 : 1
                                                    withObject:[value description] ?: @""];
  [self store];
}

@end
