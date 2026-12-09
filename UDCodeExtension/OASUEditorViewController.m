#import "OASUEditorViewController.h"
#import "OASUInspectorViewController.h"
#import "OASUDocument.h"
#import "OASUServices.h"
#import <OASKit/OASRequestFile.h>
#import <objc/runtime.h>
#import <UDCodeKit/UDCodeDocument.h>
#import <UDCodeKit/UDWorkbench.h>

/* The description's problems, among the document's diagnostics. */
static UDDiagnosticSource const OASUIssueSource = @"openapi";

/* The tab's view (OASUEditor.xib): its controller after it in the chain,
 * wherever UDCode puts it, so the Editor menu's items and Undo reach the
 * tab. AppKit puts a view controller there by itself (since 10.10),
 * gnustep-gui does not; and a view put in another is given its superview
 * as the next responder again. */
@interface OASUEditorView : NSView
@property (nonatomic, weak) IBOutlet NSResponder *controller;
@end

@implementation OASUEditorView

- (void)setNextResponder:(NSResponder *)responder
{
  NSResponder *controller = [self controller];

  if (controller == nil || responder == controller)
    {
      [super setNextResponder:responder];
      return;
    }
  [controller setNextResponder:responder];
  [super setNextResponder:controller];
}

@end

@interface OASUEditorViewController ()
@property (nonatomic, readwrite, weak) IBOutlet NSOutlineView *outlineView;
@property (nonatomic, readwrite, strong) IBOutlet NSMenu *elementMenu;
@property (nonatomic, readwrite, strong) IBOutlet NSMenu *addMenu;
@end

@implementation OASUEditorViewController
{
  /* The editor whose changes are shown. */
  OASEditor *_editor;
  /* Each issue's element, by its diagnostic's line and message. */
  NSMapTable<NSString *, OASObject *> *_issueObjects;
}

- (instancetype)initWithDocument:(UDCodeDocument *)document services:(OASUServices *)services
{
  if ((self = [super initWithNibName:@"OASUEditor" bundle:[NSBundle bundleForClass:[OASUEditorViewController class]]]) == nil)
    return nil;
  _document = document;
  _model = (OASUDocument *)[document customDocument];
  _services = services;
  _inspector = [[OASUInspectorViewController alloc] init];
  _issueObjects = [NSMapTable strongToWeakObjectsMapTable];
  [self setTitle:[document displayName] ?: @"Description"];
  [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(modelDidChange:)
                                               name:UDCustomDocumentDidChangeNotification object:_model];
  [self showEditor:[_model editor]];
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
  [_outlineView setTarget:self];
  [_outlineView setDoubleAction:@selector(renameElement:)];
  [_outlineView reloadData];
  [self selectObject:nil];
}

#pragma mark The model

/* Its changes shown: the editor it has now (its text applied, reverted),
 * the element chosen kept where it still is. */
- (void)showEditor:(OASEditor *)editor
{
  NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
  NSString *chosen = [[self selectedObject] pointer];

  if (_editor != nil)
    [center removeObserver:self name:OASEditorDidChangeNotification object:_editor];
  _editor = editor;
  [center addObserver:self selector:@selector(editorDidChange:) name:OASEditorDidChangeNotification object:editor];
  [_inspector setEditor:editor];
  if ([self isViewLoaded])
    {
      [_outlineView reloadData];
      [self selectObject:chosen ? [[editor document] objectForReference:chosen] : nil];
    }
  [self scheduleIssues];
}

- (void)modelDidChange:(NSNotification *)notification
{
  if ([_model editor] != _editor)
    [self showEditor:[_model editor]];
}

- (void)editorDidChange:(NSNotification *)notification
{
  OASObject *chosen = [self selectedObject];

  if ([self isViewLoaded])
    {
      [_outlineView reloadData];
      [self selectObject:[chosen pointer] != nil ? chosen : nil];
    }
  [_inspector reload];
  [self scheduleIssues];
}

#pragma mark The outline

- (OASObject *)selectedObject
{
  NSInteger row = [_outlineView selectedRow];

  return row >= 0 ? [_outlineView itemAtRow:row] : nil;
}

- (void)selectObject:(OASObject *)object
{
  NSMutableArray *owners = [NSMutableArray array];
  OASObject *owner;
  NSInteger row;

  if (![self isViewLoaded])
    return;
  for (owner = [object owner]; owner != nil && owner != (id)[_editor document]; owner = [owner owner])
    [owners insertObject:owner atIndex:0];
  for (owner in owners)
    [_outlineView expandItem:owner];
  row = object ? [_outlineView rowForItem:object] : -1;
  if (row >= 0)
    {
      [_outlineView selectRowIndexes:[NSIndexSet indexSetWithIndex:row] byExtendingSelection:NO];
      [_outlineView scrollRowToVisible:row];
    }
  else
    [_outlineView deselectAll:nil];
  [_inspector setObject:row >= 0 ? object : [_editor document]];
}

- (NSArray *)childrenOf:(OASObject *)item
{
  return [item ?: [_editor document] children];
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
  return [[item children] count] > 0;
}

- (id)outlineView:(NSOutlineView *)outline objectValueForTableColumn:(NSTableColumn *)column byItem:(id)item
{
  NSString *identifier = [column identifier];

  if ([identifier isEqualToString:@"kind"])
    return [[item class] kindName];
  if ([identifier isEqualToString:@"summary"])
    return [item synopsis] ?: @"";
  return [item label];
}

- (BOOL)outlineView:(NSOutlineView *)outline shouldEditTableColumn:(NSTableColumn *)column item:(id)item
{
  return [[column identifier] isEqualToString:@"label"] && [item keyInOwner] != nil;
}

- (void)outlineView:(NSOutlineView *)outline setObjectValue:(id)value forTableColumn:(NSTableColumn *)column byItem:(id)item
{
  NSString *key = [value description];
  __block BOOL renamed = NO;

  if ([key length] == 0 || [key isEqualToString:[item keyInOwner]])
    return;
  [_editor change:[NSString stringWithFormat:@"Rename %@", [item label]] block:^{
    renamed = [item renameTo:key];
  }];
  if (!renamed)
    NSBeep();
}

- (void)outlineViewSelectionDidChange:(NSNotification *)notification
{
  [_inspector setObject:[self selectedObject] ?: [_editor document]];
}

#pragma mark Issues

/* Its problems found again a moment after it changes (a burst of changes
 * finds them once). */
- (void)scheduleIssues
{
  [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(findIssues) object:nil];
  [self performSelector:@selector(findIssues) withObject:nil afterDelay:0.5];
}

/* Each at the line its element was read from, the first line for one made
 * since. */
- (void)findIssues
{
  NSMutableArray *items = [NSMutableArray array];

  [_issueObjects removeAllObjects];
  for (OASProblem *problem in [_editor problems])
    {
      NSUInteger line = [problem line] ?: [[problem object] line];
      NSString *message = [problem message];
      UDDiagnosticSeverity severity = [problem severity] == OASProblemError ? UDDiagnosticSeverityError : UDDiagnosticSeverityWarning;

      if ([[problem object] pointer] != nil)
        message = [NSString stringWithFormat:@"%@: %@", [[problem object] pointer], message];
      line = MAX(line, (NSUInteger)1);
      [items addObject:[[UDDiagnosticItem alloc] initWithLine:(NSInteger)line column:(NSInteger)[problem column]
                                                      message:message severity:severity source:OASUIssueSource]];
      if ([problem object] != nil)
        [_issueObjects setObject:[problem object] forKey:[NSString stringWithFormat:@"%lu %@", (unsigned long)line, message]];
    }
  [[_document diagnosticStore] setDiagnostics:items forSource:OASUIssueSource];
}

#pragma mark The window's panes (UDEditorPanes)

- (NSArray<NSViewController *> *)inspectorViewControllers
{
  return @[ _inspector ];
}

/* Xcode's Attributes inspector's sliders, drawn: GNUstep has no SF
 * Symbols. */
- (NSImage *)imageForInspectorViewController:(NSViewController *)viewController
{
  NSImage *image = [[NSImage alloc] initWithSize:NSMakeSize(16, 16)];
  CGFloat knobs[] = { 10.5, 5.5, 8.5 };
  NSInteger row;

  [image lockFocus];
  [[NSColor colorWithCalibratedWhite:0.25 alpha:1] set];
  for (row = 0; row < 3; row++)
    {
      CGFloat y = 3.5 + 4.5 * row;
      NSBezierPath *track = [NSBezierPath bezierPath];

      [track moveToPoint:NSMakePoint(1.5, y)];
      [track lineToPoint:NSMakePoint(14.5, y)];
      [track setLineWidth:1.2];
      [track setLineCapStyle:NSRoundLineCapStyle];
      [track stroke];
      [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(knobs[row] - 1.8, y - 1.8, 3.6, 3.6)] fill];
    }
  [image unlockFocus];
  [image setTemplate:YES];
  return image;
}

- (void)revealDiagnostic:(UDDiagnosticItem *)diagnostic
{
  OASObject *object = [_issueObjects objectForKey:[NSString stringWithFormat:@"%ld %@", (long)[diagnostic line], [diagnostic message]]];

  if (object != nil)
    [self selectObject:object];
}

#pragma mark The element menu

/* The Add submenu: what the element chosen can hold. */
- (void)menuNeedsUpdate:(NSMenu *)menu
{
  OASObject *object = [self selectedObject] ?: [_editor document];

  if (menu != _addMenu)
    return;
  [menu removeAllItems];
  for (OASField *field in [object addableFields])
    {
      NSMenuItem *item = (NSMenuItem *)[menu addItemWithTitle:[field key] action:@selector(addElement:) keyEquivalent:@""];

      [item setTarget:self];
      [item setRepresentedObject:[field name]];
    }
  if ([menu numberOfItems] == 0)
    [[menu addItemWithTitle:@"Nothing" action:NULL keyEquivalent:@""] setEnabled:NO];
}

- (void)setAddMenu:(NSMenu *)menu
{
  _addMenu = menu;
  [menu setDelegate:self];
}

- (IBAction)addElement:(id)sender
{
  OASObject *object = [self selectedObject] ?: [_editor document];
  NSString *name = [sender representedObject];
  __block OASObject *added = nil;
  NSInteger row;

  if (![name isKindOfClass:[NSString class]] || [[object class] fieldNamed:name] == nil)
    return;
  [_editor change:[NSString stringWithFormat:@"Add %@", [[[object class] fieldNamed:name] key]] block:^{
    added = [object addObjectInField:name];
  }];
  [self selectObject:added];
  row = [_outlineView rowForItem:added];
  if (row >= 0 && [added keyInOwner] != nil && [_outlineView window] != nil)
    [_outlineView editColumn:0 row:row withEvent:nil select:YES];
}

- (IBAction)renameElement:(id)sender
{
  OASObject *object = [self selectedObject];
  NSInteger row = [_outlineView rowForItem:object];

  if (object == nil || [object keyInOwner] == nil || row < 0 || [_outlineView window] == nil)
    {
      NSBeep();
      return;
    }
  [_outlineView editColumn:0 row:row withEvent:nil select:YES];
}

- (IBAction)removeElement:(id)sender
{
  OASObject *object = [self selectedObject];
  OASObject *owner = [object owner];

  if (![object isRemovable])
    {
      NSBeep();
      return;
    }
  [_editor change:[NSString stringWithFormat:@"Remove %@", [object label]] block:^{
    [object remove];
  }];
  [self selectObject:owner != (id)[_editor document] ? owner : nil];
}

/* The operation the element chosen is, or is in. */
- (OASOperation *)selectedOperation
{
  OASObject *object;

  for (object = [self selectedObject]; object != nil; object = [object owner])
    if ([object isKindOfClass:[OASOperation class]])
      return (OASOperation *)object;
  return nil;
}

- (IBAction)newRequest:(id)sender
{
  OASOperation *operation = [self selectedOperation];
  OASUServices *services = _services;
  OASUService *service = [_document fileURL] ? [services serviceOfDescriptionURL:[_document fileURL]] : nil;
  OASRequestFile *file;

  if (operation == nil)
    {
      NSBeep();
      return;
    }
  file = [OASRequestFile fileForOperation:operation service:[service name]];
  [[services workbench] openUntitledDocumentWithText:[file text] languageMode:@"oasreq"
                                                name:[[operation operationId] ?: @"Request" stringByAppendingPathExtension:@"oasreq"]];
}

- (IBAction)showAsText:(id)sender
{
  [[_services workbench] showDocumentAsText:_document];
}

- (NSUndoManager *)undoManager
{
  return [_model undoManager];
}

- (IBAction)undo:(id)sender
{
  [[self undoManager] undo];
}

- (IBAction)redo:(id)sender
{
  [[self undoManager] redo];
}

- (BOOL)validateMenuItem:(NSMenuItem *)item
{
  SEL action = [item action];
  OASObject *object = [self selectedObject];

  if (sel_isEqual(action, @selector(undo:)))
    return [[self undoManager] canUndo];
  if (sel_isEqual(action, @selector(redo:)))
    return [[self undoManager] canRedo];
  if (sel_isEqual(action, @selector(renameElement:)))
    return [object keyInOwner] != nil;
  if (sel_isEqual(action, @selector(removeElement:)))
    return [object isRemovable];
  if (sel_isEqual(action, @selector(newRequest:)))
    return [self selectedOperation] != nil;
  return YES;
}

@end
