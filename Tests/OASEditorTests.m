#import "OASTestSupport.h"

@interface OASEditorTests : XCTestCase
@end

@implementation OASEditorTests
{
  NSUndoManager *_undo;
}

- (void)setUp
{
  _undo = [[NSUndoManager alloc] init];
  [_undo setGroupsByEvent:NO];
}

- (void)step:(OASEditor *)editor name:(NSString *)name block:(void (NS_NOESCAPE ^)(void))block
{
  [_undo beginUndoGrouping];
  [editor change:name block:block];
  [_undo endUndoGrouping];
}

/* A step, written; undone to the text read; redone to the same text; and
 * undone again. */
- (void)checkStep:(void (NS_NOESCAPE ^)(OASDocument *document))block fixture:(NSString *)name
{
  NSString *read = OASFixtureText(self, name);
  OASDocument *document = OASFixtureDocument(self, name);
  OASEditor *editor = [[OASEditor alloc] initWithDocument:document undoManager:_undo];
  NSString *after;

  [self step:editor name:@"Change" block:^{ block(document); }];
  after = [document text];
  XCTAssertNotEqualObjects(after, read);
  [_undo undo];
  XCTAssertEqualObjects([document text], read, @"undo");
  OASAssertRereads(document);
  [_undo redo];
  XCTAssertEqualObjects([document text], after, @"redo");
  [_undo undo];
  XCTAssertEqualObjects([document text], read, @"undo again");
}

- (void)testUndoGivesTheBytesBack
{
  [self checkStep:^(OASDocument *document) {
    [[document operationWithId:@"showPetById"] setValue:@"Show one pet" forField:@"summary"];
  } fixture:@"petstore.yaml"];
  [self checkStep:^(OASDocument *document) {
    [document removePath:@"/pets"];
  } fixture:@"petstore.yaml"];
  [self checkStep:^(OASDocument *document) {
    [document renameComponent:@"Pet" kind:@"schemas" to:@"Animal"];
  } fixture:@"petstore.yaml"];
  [self checkStep:^(OASDocument *document) {
    OASOperation *delete = [OASOperation newInDocument:document];

    [delete setValue:@"deletePet" forField:@"operationId"];
    [[document pathItemForPath:@"/pets/{petId}"] setOperation:delete forMethod:@"delete"];
    [[document operationWithId:@"listPets"] setValue:nil forField:@"parameters"];
  } fixture:@"petstore.yaml"];
  [self checkStep:^(OASDocument *document) {
    [document removeComponent:@"Pets" kind:@"schemas"];
    [[document schemaNamed:@"Pet"] setValue:@"A pet" forField:@"descriptionText"];
  } fixture:@"petstore.json"];
}

- (void)testUndoAfterTheTextWasWritten
{
  NSString *read = OASFixtureText(self, @"petstore.yaml");
  OASDocument *document = OASFixtureDocument(self, @"petstore.yaml");
  OASEditor *editor = [[OASEditor alloc] initWithDocument:document undoManager:_undo];

  [self step:editor name:@"Rename" block:^{ [document renamePath:@"/pets" to:@"/animals"]; }];
  [document text];
  [self step:editor name:@"Summary" block:^{ [[document operationWithId:@"listPets"] setValue:@"List animals" forField:@"summary"]; }];
  [document text];
  [_undo undo];
  [_undo undo];
  XCTAssertEqualObjects([document text], read);
  XCTAssertEqualObjects([_undo redoActionName], @"Rename");
}

- (void)testNothingChangedIsNoStep
{
  OASDocument *document = OASFixtureDocument(self, @"petstore.yaml");
  OASEditor *editor = [[OASEditor alloc] initWithDocument:document undoManager:_undo];
  NSString *summary = [[document operationWithId:@"listPets"] summary];
  __block NSUInteger changes = 0;
  id observer = [[NSNotificationCenter defaultCenter] addObserverForName:OASEditorDidChangeNotification
                                                                  object:editor
                                                                   queue:nil
                                                              usingBlock:^(NSNotification *note) { changes++; }];

  [editor change:@"Same" block:^{ [[document operationWithId:@"listPets"] setValue:summary forField:@"summary"]; }];
  XCTAssertEqual(changes, 0u);
  XCTAssertEqualObjects([document text], OASFixtureText(self, @"petstore.yaml"));
  [[NSNotificationCenter defaultCenter] removeObserver:observer];
}

- (void)testAChangePostsTheObjectsItTouched
{
  OASDocument *document = OASFixtureDocument(self, @"petstore.yaml");
  OASEditor *editor = [[OASEditor alloc] initWithDocument:document undoManager:_undo];
  OASOperation *list = [document operationWithId:@"listPets"];
  __block NSArray *touched = nil;
  id observer = [[NSNotificationCenter defaultCenter] addObserverForName:OASEditorDidChangeNotification
                                                                  object:editor
                                                                   queue:nil
                                                              usingBlock:^(NSNotification *note) {
    touched = [[note userInfo] objectForKey:OASEditorObjectsKey];
  }];

  [self step:editor name:@"Summary" block:^{ [list setValue:@"All" forField:@"summary"]; }];
  XCTAssertEqualObjects(touched, @[ list ]);
  [[NSNotificationCenter defaultCenter] removeObserver:observer];
}

@end
