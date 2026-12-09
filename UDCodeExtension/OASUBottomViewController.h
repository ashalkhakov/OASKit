#import <AppKit/AppKit.h>

NS_ASSUME_NONNULL_BEGIN

@class OASUServices, OASUAnswer;

typedef NS_ENUM(NSInteger, OASUBottomPane) {
  OASUBottomResults = 0,
  OASUBottomWireLog
};

/* API Workbench's segment of the bottom area (OASUBottom.xib), behind a
 * switch of its own:
 *
 * - Results: the last answer, its headers beside its body;
 * - Wire Log: every exchange with the services, newest first, the chosen
 *   one's transcript beside them.
 *
 * The line beside the switch says what the answer was (200 OK, 143 ms,
 * 2.1 kB) or why there was none. */
@interface OASUBottomViewController : NSViewController <NSTableViewDataSource, NSTableViewDelegate>

- (instancetype)initWithServices:(OASUServices *)services NS_DESIGNATED_INITIALIZER;
- (instancetype)initWithNibName:(nullable NSNibName)name bundle:(nullable NSBundle *)bundle NS_UNAVAILABLE;
- (instancetype)initWithCoder:(NSCoder *)coder NS_UNAVAILABLE;
@property (nonatomic, weak, readonly) OASUServices *services;

@property (nonatomic, weak, readonly) NSSegmentedControl *paneSwitch;
@property (nonatomic, weak, readonly) NSTextField *statusLabel;
@property (nonatomic, weak, readonly) NSTableView *headersTable;
@property (nonatomic, readonly) NSTextView *bodyView;
@property (nonatomic, weak, readonly) NSTableView *logTable;
@property (nonatomic, readonly) NSTextView *exchangeView;

@property (nonatomic, readonly, nullable) OASUAnswer *answer;
- (void)showAnswer:(nullable OASUAnswer *)answer;
@property (nonatomic, readonly) OASUBottomPane pane;
- (void)showPane:(OASUBottomPane)pane;

- (IBAction)paneChanged:(nullable id)sender;
- (IBAction)clearLog:(nullable id)sender;

@end

NS_ASSUME_NONNULL_END
