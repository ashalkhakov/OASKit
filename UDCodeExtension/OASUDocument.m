#import "OASUDocument.h"
#import <UDCodeKit/UDFileSystemProvider.h>

@implementation OASUDocument
{
  id<UDFileSystemProvider> _provider;
  NSUndoManager *_undoManager;
  /* The editor and its version when it was read or saved. */
  OASEditor *_savedEditor;
  NSUInteger _savedVersion;
}

/* Whether JSON or YAML data has key at its top level: only its start is
 * looked at. */
static BOOL OASUHasTopLevelKey(NSData *data, NSString *key)
{
  NSData *head = [data subdataWithRange:NSMakeRange(0, MIN([data length], (NSUInteger)4096))];
  NSString *start = [[NSString alloc] initWithData:head encoding:NSUTF8StringEncoding]
    ?: [[NSString alloc] initWithData:head encoding:NSISOLatin1StringEncoding];
  NSString *quoted = [NSString stringWithFormat:@"\"%@\"", key];

  start = [start stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
  if ([start hasPrefix:@"{"])
    return [start rangeOfString:quoted].location != NSNotFound;
  for (NSString *line in [start componentsSeparatedByString:@"\n"])
    if ([line hasPrefix:[key stringByAppendingString:@":"]] || [line hasPrefix:[quoted stringByAppendingString:@":"]]
        || [line hasPrefix:[NSString stringWithFormat:@"'%@':", key]])
      return YES;
  return NO;
}

+ (BOOL)isDescription:(NSData *)data
{
  return OASUHasTopLevelKey(data, @"openapi");
}

+ (BOOL)isSwagger:(NSData *)data
{
  return OASUHasTopLevelKey(data, @"swagger");
}

/* The documents open, for +openDocumentAtURL:. */
static NSHashTable *OASUOpenDocuments(void)
{
  static NSHashTable *open;
  static dispatch_once_t once;

  dispatch_once(&once, ^{
    open = [NSHashTable weakObjectsHashTable];
  });
  return open;
}

+ (OASUDocument *)openDocumentAtURL:(NSURL *)url
{
  NSURL *wanted = [[url URLByStandardizingPath] URLByResolvingSymlinksInPath];

  for (OASUDocument *document in OASUOpenDocuments())
    if ([[[[document URL] URLByStandardizingPath] URLByResolvingSymlinksInPath] isEqual:wanted])
      return document;
  return nil;
}

/* The editor of a description's bytes; nil, and why, when they do not
 * read. */
+ (OASEditor *)editorOfData:(NSData *)data undoManager:(NSUndoManager *)undoManager error:(NSError **)error
{
  OASDocument *document = [OASDocument documentWithData:data error:error];

  return document ? [[OASEditor alloc] initWithDocument:document undoManager:undoManager] : nil;
}

- (instancetype)initWithURL:(NSURL *)url fileSystemProvider:(id<UDFileSystemProvider>)provider error:(NSError **)error
{
  if ((self = [super init]) != nil)
    {
      NSData *data;
      OASEditor *editor;

      _URL = [url copy];
      _provider = provider;
      _undoManager = [[NSUndoManager alloc] init];
      data = [self contentsError:error];
      editor = data ? [OASUDocument editorOfData:data undoManager:_undoManager error:error] : nil;
      if (editor == nil)
        return nil;
      [self takeEditor:editor];
      [self markSaved];
      [OASUOpenDocuments() addObject:self];
    }
  return self;
}

- (instancetype)init
{
  [self doesNotRecognizeSelector:_cmd];
  return [self initWithURL:[NSURL fileURLWithPath:@"/"] fileSystemProvider:nil error:NULL];
}

- (void)dealloc
{
  [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (NSUndoManager *)undoManager
{
  return _undoManager;
}

- (OASDocument *)document
{
  return [_editor document];
}

#pragma mark The file

- (NSData *)contentsError:(NSError **)error
{
  if (_provider != nil)
    return [_provider contentsOfURL:_URL error:error];
  return [NSData dataWithContentsOfURL:_URL options:0 error:error];
}

- (BOOL)writeTo:(NSURL *)url error:(NSError **)error
{
  NSData *data = [[_editor document] data];

  if (_provider != nil && [url isEqual:_URL])
    return [_provider writeContents:data toURL:url error:error];
  return [data writeToURL:url options:NSDataWritingAtomic error:error];
}

#pragma mark Its editor

- (void)changed
{
  [[NSNotificationCenter defaultCenter] postNotificationName:UDCustomDocumentDidChangeNotification object:self];
}

- (void)editorDidChange:(NSNotification *)notification
{
  [self changed];
}

- (void)takeEditor:(OASEditor *)editor
{
  NSNotificationCenter *center = [NSNotificationCenter defaultCenter];

  if (_editor != nil)
    [center removeObserver:self name:OASEditorDidChangeNotification object:_editor];
  _editor = editor;
  [center addObserver:self selector:@selector(editorDidChange:) name:OASEditorDidChangeNotification object:editor];
}

/* The editor made another, as a step: undone, the one before. */
- (void)replaceEditorWith:(OASEditor *)editor
{
  [[_undoManager prepareWithInvocationTarget:self] replaceEditorWith:_editor];
  [self takeEditor:editor];
  [self changed];
}

- (void)markSaved
{
  _savedEditor = _editor;
  _savedVersion = [_editor version];
}

#pragma mark UDCustomDocument

- (BOOL)isEdited
{
  return _editor != _savedEditor || [_editor version] != _savedVersion;
}

- (BOOL)saveCustomDocument:(NSError **)error
{
  if (![self writeTo:_URL error:error])
    return NO;
  [self markSaved];
  [self changed];
  return YES;
}

- (BOOL)saveCustomDocumentAsURL:(NSURL *)url error:(NSError **)error
{
  if (![self writeTo:url error:error])
    return NO;
  _URL = [url copy];
  _provider = nil;
  [self markSaved];
  [self changed];
  return YES;
}

- (BOOL)revertCustomDocument:(NSError **)error
{
  NSData *data = [self contentsError:error];
  OASEditor *editor = data ? [OASUDocument editorOfData:data undoManager:_undoManager error:error] : nil;

  if (editor == nil)
    return NO;
  [_undoManager removeAllActions];
  [self takeEditor:editor];
  [self markSaved];
  [self changed];
  return YES;
}

- (NSString *)textOfDocument
{
  return [[_editor document] text];
}

- (BOOL)applyText:(NSString *)text error:(NSError **)error
{
  OASDocument *document = [OASDocument documentWithText:text format:[[_editor document] format] error:error];

  if (document == nil)
    return NO;
  [self replaceEditorWith:[[OASEditor alloc] initWithDocument:document undoManager:_undoManager]];
  return YES;
}

- (void)closeCustomDocument
{
  [OASUOpenDocuments() removeObject:self];
  [[NSNotificationCenter defaultCenter] removeObserver:self];
  [_undoManager removeAllActions];
}

@end
