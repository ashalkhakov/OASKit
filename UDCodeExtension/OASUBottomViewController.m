#import "OASUBottomViewController.h"
#import "OASUServices.h"

@interface OASUBottomViewController ()
@property (nonatomic, readwrite, weak) IBOutlet NSSegmentedControl *paneSwitch;
@property (nonatomic, readwrite, weak) IBOutlet NSTextField *statusLabel;
@property (nonatomic, weak) IBOutlet NSTabView *tabView;
@property (nonatomic, readwrite, weak) IBOutlet NSTableView *headersTable;
@property (nonatomic, readwrite, strong) IBOutlet NSTextView *bodyView;
@property (nonatomic, readwrite, weak) IBOutlet NSTableView *logTable;
@property (nonatomic, readwrite, strong) IBOutlet NSTextView *exchangeView;
@property (nonatomic, weak) IBOutlet NSButton *clearButton;
@end

@implementation OASUBottomViewController
{
  NSArray<NSString *> *_headerNames;
  NSDateFormatter *_times;
}

- (instancetype)initWithServices:(OASUServices *)services
{
  NSNotificationCenter *center = [NSNotificationCenter defaultCenter];

  if ((self = [super initWithNibName:@"OASUBottom" bundle:[NSBundle bundleForClass:[OASUBottomViewController class]]]) == nil)
    return nil;
  _services = services;
  _headerNames = @[];
  _times = [[NSDateFormatter alloc] init];
  [_times setDateFormat:@"HH:mm:ss"];
  [self setTitle:@"API"];
  [center addObserver:self selector:@selector(answerCame:) name:OASUAnswerNotification object:services];
  [center addObserver:self selector:@selector(exchangesChanged:) name:OASUExchangeLogDidChangeNotification object:services];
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
  for (NSTextView *text in @[ _bodyView, _exchangeView ])
    {
      [text setFont:[NSFont userFixedPitchFontOfSize:11]];
      [[text textContainer] setWidthTracksTextView:YES];
    }
  [self showAnswer:[_services lastAnswer]];
  [self showExchange:nil];
  [_logTable reloadData];
}

#pragma mark The panes

- (OASUBottomPane)pane
{
  return (OASUBottomPane)MAX(0, [_paneSwitch selectedSegment]);
}

- (void)showPane:(OASUBottomPane)pane
{
  (void)[self view];
  [_paneSwitch setSelectedSegment:pane];
  [_tabView selectTabViewItemAtIndex:pane];
  [_clearButton setHidden:pane != OASUBottomWireLog];
  if (pane == OASUBottomWireLog)
    [_logTable reloadData];
}

- (IBAction)paneChanged:(id)sender
{
  [self showPane:[self pane]];
}

#pragma mark Results

- (void)answerCame:(NSNotification *)notification
{
  if ([self isViewLoaded])
    [self showAnswer:[[notification userInfo] objectForKey:OASUAnswerKey]];
}

- (void)showAnswer:(OASUAnswer *)answer
{
  _answer = answer;
  if (![self isViewLoaded])
    return;
  _headerNames = [[[answer headers] allKeys] sortedArrayUsingSelector:@selector(caseInsensitiveCompare:)] ?: @[];
  [_headersTable reloadData];
  [_bodyView setString:[answer text] ?: @""];
  [_bodyView scrollRangeToVisible:NSMakeRange(0, 0)];
  if (answer == nil)
    [_statusLabel setStringValue:@"No request sent yet: Execute, or Editor > Run (⌘↩), in an .oasreq builder."];
  else
    [_statusLabel setStringValue:[NSString stringWithFormat:@"%@ — %@ (%@)", [answer summary], [answer title], [answer serviceName]]];
  if (answer != nil)
    [self showPane:OASUBottomResults];
}

#pragma mark The wire log

- (void)exchangesChanged:(NSNotification *)notification
{
  NSArray *exchanges = [_services exchanges];
  OASExchange *shown;
  NSUInteger again;

  if (![self isViewLoaded])
    return;
  shown = [self exchangeAtRow:[_logTable selectedRow]];
  [_logTable reloadData];
  again = shown ? [exchanges indexOfObjectIdenticalTo:shown] : NSNotFound;
  if (again != NSNotFound)
    [_logTable selectRowIndexes:[NSIndexSet indexSetWithIndex:again] byExtendingSelection:NO];
  else
    [self showExchange:nil];
}

- (OASExchange *)exchangeAtRow:(NSInteger)row
{
  NSArray *exchanges = [_services exchanges];

  return row >= 0 && (NSUInteger)row < [exchanges count] ? [exchanges objectAtIndex:row] : nil;
}

- (void)showExchange:(OASExchange *)exchange
{
  [_exchangeView setString:exchange ? [exchange transcript] : @"Choose an exchange."];
  [_exchangeView scrollRangeToVisible:NSMakeRange(0, 0)];
}

- (IBAction)clearLog:(id)sender
{
  [_services clearExchanges];
}

#pragma mark NSTableViewDataSource

- (NSInteger)numberOfRowsInTableView:(NSTableView *)table
{
  if (table == _logTable)
    return (NSInteger)[[_services exchanges] count];
  return (NSInteger)[_headerNames count];
}

- (id)tableView:(NSTableView *)table objectValueForTableColumn:(NSTableColumn *)column row:(NSInteger)row
{
  NSString *identifier = [column identifier];

  if (table == _logTable)
    {
      OASExchange *exchange = [self exchangeAtRow:row];
      NSInteger status = [[exchange URLResponse] statusCode];

      if ([identifier isEqualToString:@"time"])
        return [_times stringFromDate:[exchange started]];
      if ([identifier isEqualToString:@"method"])
        return [[exchange request] HTTPMethod];
      if ([identifier isEqualToString:@"status"])
        return status ? [NSString stringWithFormat:@"%ld", (long)status] : ([exchange error] ? @"failed" : @"");
      return [[[exchange request] URL] absoluteString];
    }
  if (row < 0 || (NSUInteger)row >= [_headerNames count])
    return nil;
  if ([identifier isEqualToString:@"name"])
    return [_headerNames objectAtIndex:row];
  return [[_answer headers] objectForKey:[_headerNames objectAtIndex:row]];
}

- (void)tableViewSelectionDidChange:(NSNotification *)notification
{
  if ([notification object] == _logTable)
    [self showExchange:[self exchangeAtRow:[_logTable selectedRow]]];
}

@end
