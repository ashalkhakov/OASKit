#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/* What a journal keeps the record of: an object whose state -- its values
 * and the objects it holds -- it can take and put back. */
@protocol OASJournalElement <NSObject>
- (NSDictionary *)journalState;
- (void)restoreJournalState:(NSDictionary *)state;
@end

@protocol OASJournalModel <NSObject>
/* After an undo or a redo: the objects whose states were put back, to be
 * written when the text is next asked for. */
- (void)journalDidRestore:(NSArray<id<OASJournalElement>> *)elements;
@end

/*
 * What one editing step changed, to undo and redo it: each object it
 * touched, as it was before and after, recorded the first time it is
 * touched in the step. A step touches a few objects, so neither the step
 * nor its undo costs the size of the description. The text is not the
 * journal's: the writer writes what the objects say when the document is
 * next asked for its text.
 */
@interface OASJournalStep : NSObject
/* The objects the step touched, in the order it first touched them. */
@property (nonatomic, readonly, copy) NSArray<id<OASJournalElement>> *elements;
@end

@interface OASJournal : NSObject

- (instancetype)initWithModel:(id<OASJournalModel>)model;

/* A step begins; until it ends, what is touched is recorded. */
- (void)begin;
/* The step, with the objects' states after it; nil when nothing changed. */
- (nullable OASJournalStep *)end;
@property (nonatomic, readonly) BOOL isRecording;

/* Before an object's values change. */
- (void)willChange:(id<OASJournalElement>)element;

/* The step undone -- the objects as they were before it -- and the step
 * that redoes it. */
- (OASJournalStep *)undo:(OASJournalStep *)step;

/* The later step's changes made part of the earlier: for a burst of
 * typing undone at once. */
- (void)merge:(OASJournalStep *)later into:(OASJournalStep *)earlier;

@end

NS_ASSUME_NONNULL_END
