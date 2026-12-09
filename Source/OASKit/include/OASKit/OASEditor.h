#import <OASKit/OASDocument.h>

NS_ASSUME_NONNULL_BEGIN

/* Posted after each change, undo and redo; userInfo's OASEditorObjectsKey
 * has the objects it touched. */
OASKIT_EXPORT NSString *const OASEditorDidChangeNotification;
OASKIT_EXPORT NSString *const OASEditorObjectsKey;

/*
 * An editing session over a document: each change is made to the objects
 * as one journalled step, which the undo manager undoes and redoes by
 * putting the objects' states back. The text is written only when the
 * document is asked for it.
 */
@interface OASEditor : NSObject

- (instancetype)initWithDocument:(OASDocument *)document undoManager:(nullable NSUndoManager *)undoManager;

@property (nonatomic, readonly, strong) OASDocument *document;
@property (nonatomic, readonly, strong) OASJournal *journal;
@property (nonatomic, readonly, strong, nullable) NSUndoManager *undoManager;

/* The block's changes as one step, named for the Edit menu. A change made
 * within another is part of it. */
- (void)change:(NSString *)actionName block:(void (NS_NOESCAPE ^)(void))block;

/* How many changes, undos and redos it has made: a document is edited
 * since it was saved when this has moved. */
@property (nonatomic, readonly) NSUInteger version;
/* What is wrong with the description now: what could not be read, and
 * what the validator finds. */
- (NSArray<OASProblem *> *)problems;

@end

NS_ASSUME_NONNULL_END
