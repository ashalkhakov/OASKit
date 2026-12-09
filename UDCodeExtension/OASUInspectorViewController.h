#import <AppKit/AppKit.h>
#import <OASKit/OASKit.h>

NS_ASSUME_NONNULL_BEGIN

/* The Element inspector of a description's editor (OASUInspector.xib): the
 * fields of the element chosen in its outline that hold values (text,
 * numbers, switches, JSON), each edited as one step of the editor. The
 * fields that hold objects are the outline's. */
@interface OASUInspectorViewController : NSViewController <NSTableViewDataSource, NSTableViewDelegate>

/* Its view OASUInspector.xib's. */
- (instancetype)init;

@property (nonatomic, weak, readonly) NSTextField *titleLabel;
@property (nonatomic, weak, readonly) NSTableView *fieldsTable;

/* The editor its changes are made in, and the element shown. */
@property (nonatomic, strong, nullable) OASEditor *editor;
@property (nonatomic, strong, nullable) OASObject *object;
/* The fields shown: the element's that hold values. */
@property (nonatomic, readonly, copy) NSArray<OASField *> *fields;
/* Shown again: its values changed. */
- (void)reload;

/* A field's value as text, and set from text as one step; NO when the text
 * is not a value of the field's kind. */
- (NSString *)textOfField:(OASField *)field;
- (BOOL)setText:(NSString *)text ofField:(OASField *)field;

@end

NS_ASSUME_NONNULL_END
