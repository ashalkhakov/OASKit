#import <AppKit/AppKit.h>
#import <UDCodeKit/UDEditorPanes.h>
#import <OASKit/OASKit.h>

NS_ASSUME_NONNULL_BEGIN

@class UDCodeDocument, OASUDocument, OASUServices, OASUInspectorViewController;

/* A description's tab (OASUEditor.xib): its elements in an outline, the
 * one chosen in the Element inspector (UDEditorPanes), its problems among
 * the document's diagnostics (the Issues navigator). Its element menu adds
 * to the element chosen what it can hold, renames a map's entry in place,
 * removes the element, and starts a request to an operation. Every change
 * is a step of the document's editor; Undo and Redo are its document's. */
@interface OASUEditorViewController : NSViewController <UDEditorPanes, NSOutlineViewDataSource, NSOutlineViewDelegate, NSMenuDelegate>

- (instancetype)initWithDocument:(UDCodeDocument *)document services:(OASUServices *)services NS_DESIGNATED_INITIALIZER;
- (instancetype)initWithNibName:(nullable NSNibName)name bundle:(nullable NSBundle *)bundle NS_UNAVAILABLE;
- (instancetype)initWithCoder:(NSCoder *)coder NS_UNAVAILABLE;

@property (nonatomic, readonly, strong) UDCodeDocument *document;
@property (nonatomic, readonly, strong) OASUDocument *model;
@property (nonatomic, weak, readonly) OASUServices *services;
@property (nonatomic, readonly, strong) OASUInspectorViewController *inspector;

@property (nonatomic, weak, readonly) NSOutlineView *outlineView;
@property (nonatomic, readonly) NSMenu *elementMenu;
@property (nonatomic, readonly) NSMenu *addMenu;

/* The element chosen; the description's root when none is. */
@property (nonatomic, readonly, nullable) OASObject *selectedObject;
/* The element chosen, its owners expanded. */
- (void)selectObject:(nullable OASObject *)object;
/* Its problems as the document's diagnostics, found again. */
- (void)findIssues;

- (IBAction)addElement:(nullable id)sender;
- (IBAction)renameElement:(nullable id)sender;
- (IBAction)removeElement:(nullable id)sender;
- (IBAction)newRequest:(nullable id)sender;
- (IBAction)showAsText:(nullable id)sender;
- (IBAction)undo:(nullable id)sender;
- (IBAction)redo:(nullable id)sender;

@end

NS_ASSUME_NONNULL_END
