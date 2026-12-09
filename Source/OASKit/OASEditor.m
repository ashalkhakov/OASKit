#import "OASEditor.h"
#import "OASValidator.h"

NSString *const OASEditorDidChangeNotification = @"OASEditorDidChangeNotification";
NSString *const OASEditorObjectsKey = @"OASEditorObjectsKey";

@implementation OASEditor
{
  NSArray *_problems;
}

- (instancetype)initWithDocument:(OASDocument *)document undoManager:(NSUndoManager *)undoManager
{
  if ((self = [super init]) != nil)
    {
      _document = document;
      _undoManager = undoManager;
      _journal = [[OASJournal alloc] initWithModel:document];
      [document setJournal:_journal];
    }
  return self;
}

- (void)dealloc
{
  if ([_document journal] == _journal)
    [_document setJournal:nil];
}

- (void)didChange:(NSArray *)objects
{
  _problems = nil;
  _version++;
  [[NSNotificationCenter defaultCenter] postNotificationName:OASEditorDidChangeNotification
                                                      object:self
                                                    userInfo:@{ OASEditorObjectsKey : objects }];
}

- (void)change:(NSString *)actionName block:(void (NS_NOESCAPE ^)(void))block
{
  OASJournalStep *step;

  if ([_journal isRecording])
    {
      block();
      return;
    }
  [_journal begin];
  @try
    {
      block();
    }
  @finally
    {
      step = [_journal end];
    }
  if (step == nil)
    return;
  [_undoManager registerUndoWithTarget:self selector:@selector(apply:) object:step];
  [_undoManager setActionName:actionName];
  [self didChange:[step elements]];
}

- (void)apply:(OASJournalStep *)step
{
  OASJournalStep *inverse = [_journal undo:step];

  [_undoManager registerUndoWithTarget:self selector:@selector(apply:) object:inverse];
  [self didChange:[step elements]];
}

- (NSArray *)problems
{
  if (_problems == nil)
    _problems = [[_document readingProblems] arrayByAddingObjectsFromArray:[OASValidator problemsInDocument:_document]];
  return _problems;
}

@end
