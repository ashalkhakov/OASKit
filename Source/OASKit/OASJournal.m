#import "OASJournal.h"

@interface OASJournalStep ()
{
@public
  NSMutableArray *_touched;
  NSMapTable *_before;
  NSMapTable *_after;
}
@end

@implementation OASJournalStep

- (instancetype)init
{
  if ((self = [super init]) != nil)
    {
      _touched = [NSMutableArray array];
      _before = [NSMapTable mapTableWithKeyOptions:NSPointerFunctionsObjectPointerPersonality | NSPointerFunctionsStrongMemory
                                      valueOptions:NSPointerFunctionsStrongMemory];
      _after = [NSMapTable mapTableWithKeyOptions:NSPointerFunctionsObjectPointerPersonality | NSPointerFunctionsStrongMemory
                                     valueOptions:NSPointerFunctionsStrongMemory];
    }
  return self;
}

- (NSArray *)elements
{
  return [_touched copy];
}

@end

@implementation OASJournal
{
  __weak id<OASJournalModel> _model;
  OASJournalStep *_step;
}

- (instancetype)initWithModel:(id<OASJournalModel>)model
{
  if ((self = [super init]) != nil)
    _model = model;
  return self;
}

- (BOOL)isRecording
{
  return _step != nil;
}

- (void)begin
{
  NSAssert(_step == nil, @"a journal step is already recording");
  _step = [[OASJournalStep alloc] init];
}

- (void)willChange:(id<OASJournalElement>)element
{
  if (_step == nil || [_step->_before objectForKey:element] != nil)
    return;
  [_step->_touched addObject:element];
  [_step->_before setObject:[element journalState] forKey:element];
}

- (OASJournalStep *)end
{
  OASJournalStep *step = _step;
  BOOL changed = NO;

  NSAssert(step != nil, @"no journal step is recording");
  _step = nil;
  for (id<OASJournalElement> element in step->_touched)
    {
      NSDictionary *after = [element journalState];

      [step->_after setObject:after forKey:element];
      if (![after isEqual:[step->_before objectForKey:element]])
        changed = YES;
    }
  return changed ? step : nil;
}

- (OASJournalStep *)undo:(OASJournalStep *)step
{
  OASJournalStep *redo = [[OASJournalStep alloc] init];
  NSEnumerator *e = [step->_touched reverseObjectEnumerator];
  id<OASJournalElement> element;

  while ((element = [e nextObject]) != nil)
    [element restoreJournalState:[step->_before objectForKey:element]];
  for (element in step->_touched)
    {
      [redo->_touched addObject:element];
      [redo->_before setObject:[step->_after objectForKey:element] forKey:element];
      [redo->_after setObject:[step->_before objectForKey:element] forKey:element];
    }
  [_model journalDidRestore:step->_touched];
  return redo;
}

- (void)merge:(OASJournalStep *)later into:(OASJournalStep *)earlier
{
  for (id<OASJournalElement> element in later->_touched)
    {
      if ([earlier->_before objectForKey:element] == nil)
        {
          [earlier->_touched addObject:element];
          [earlier->_before setObject:[later->_before objectForKey:element] forKey:element];
        }
      [earlier->_after setObject:[later->_after objectForKey:element] forKey:element];
    }
}

@end
