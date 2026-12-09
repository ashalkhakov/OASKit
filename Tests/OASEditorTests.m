#import "OASTestSupport.h"

@interface OASEditorTests : XCTestCase
@end

@implementation OASEditorTests
{
  NSUndoManager *_undo;
  NSMutableArray<NSNotification *> *_changes;
}

- (void)setUp
{
  _undo = [[NSUndoManager alloc] init];
  [_undo setGroupsByEvent:NO];
  _changes = [NSMutableArray array];
}

- (void)tearDown
{
  [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)editorDidChange:(NSNotification *)notification
{
  [_changes addObject:notification];
}

- (void)observe:(OASEditor *)editor
{
  [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(editorDidChange:)
                                               name:OASEditorDidChangeNotification object:editor];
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

  [self observe:editor];
  [editor change:@"Same" block:^{ [[document operationWithId:@"listPets"] setValue:summary forField:@"summary"]; }];
  XCTAssertEqual([_changes count], 0u);
  XCTAssertEqualObjects([document text], OASFixtureText(self, @"petstore.yaml"));
}

- (void)testAChangePostsTheObjectsItTouched
{
  OASDocument *document = OASFixtureDocument(self, @"petstore.yaml");
  OASEditor *editor = [[OASEditor alloc] initWithDocument:document undoManager:_undo];
  OASOperation *list = [document operationWithId:@"listPets"];

  [self observe:editor];
  [self step:editor name:@"Summary" block:^{ [list setValue:@"All" forField:@"summary"]; }];
  XCTAssertEqual([_changes count], 1u);
  XCTAssertEqualObjects([[[_changes lastObject] userInfo] objectForKey:OASEditorObjectsKey], @[ list ]);
}

- (void)testAnObjectRemovesItselfFromItsOwner
{
  [self checkStep:^(OASDocument *document) {
    OASSchema *pet = [[[document components] schemas] objectForKey:@"Pet"];

    XCTAssertEqualObjects([[pet fieldInOwner] name], @"schemas");
    XCTAssertEqualObjects([pet keyInOwner], @"Pet");
    XCTAssertTrue([pet isRemovable]);
    [[[pet properties] objectForKey:@"tag"] remove];
    XCTAssertEqualObjects([[pet properties] keys], (@[ @"id", @"name" ]));
  } fixture:@"petstore.yaml"];
  [self checkStep:^(OASDocument *document) {
    OASPathItem *item = [document pathItemForPath:@"/pets/{petId}"];

    [[[item parameters] firstObject] remove];
    XCTAssertNil([item parameters]);
  } fixture:@"petstore.yaml"];
  [self checkStep:^(OASDocument *document) {
    [[document info] remove];
    XCTAssertNil([document info]);
  } fixture:@"petstore.yaml"];
  XCTAssertFalse([OASFixtureDocument(self, @"petstore.yaml") isRemovable]);
}

- (void)testAnEntryIsRenamedInItsPlace
{
  [self checkStep:^(OASDocument *document) {
    OASSchema *pet = [[[document components] schemas] objectForKey:@"Pet"];

    XCTAssertTrue([[[pet properties] objectForKey:@"tag"] renameTo:@"label"]);
    XCTAssertEqualObjects([[pet properties] keys], (@[ @"id", @"name", @"label" ]));
    XCTAssertFalse([[[pet properties] objectForKey:@"id"] renameTo:@"name"]);
    XCTAssertFalse([[document info] renameTo:@"about"]);
  } fixture:@"petstore.yaml"];
  [self checkStep:^(OASDocument *document) {
    XCTAssertTrue([[[[document components] schemas] objectForKey:@"Pet"] renameTo:@"Animal"]);
    XCTAssertEqualObjects([[[[document components] schemas] objectForKey:@"Pets"] valueForKeyPath:@"items.ref"],
                          @"#/components/schemas/Animal");
  } fixture:@"petstore.yaml"];
  [self checkStep:^(OASDocument *document) {
    XCTAssertTrue([[document pathItemForPath:@"/pets"] renameTo:@"/animals"]);
    XCTAssertNotNil([document pathItemForPath:@"/animals"]);
  } fixture:@"petstore.yaml"];
}

- (void)testObjectsAreAddedWhereTheyGo
{
  [self checkStep:^(OASDocument *document) {
    OASSchema *pet = [[[document components] schemas] objectForKey:@"Pet"];
    OASPathItem *item = [document pathItemForPath:@"/pets/{petId}"];
    NSArray *names = [[item addableFields] valueForKey:@"key"];

    XCTAssertTrue([names containsObject:@"put"]);
    XCTAssertFalse([names containsObject:@"get"]);
    XCTAssertTrue([names containsObject:@"parameters"]);
    XCTAssertEqualObjects([[pet addObjectInField:@"properties"] label], @"new");
    XCTAssertEqualObjects([[pet addObjectInField:@"properties"] label], @"new2");
    XCTAssertEqualObjects([[document addObjectInField:@"paths"] label], @"/new");
    XCTAssertEqualObjects([[item addObjectInField:@"putOperation"] label], @"put");
    XCTAssertEqualObjects([[[item parameters] firstObject] label], @"petId");
    XCTAssertEqualObjects([[item addObjectInField:@"parameters"] label], @"parameters 2");
    XCTAssertEqualObjects([OASPathItem kindName], @"Path Item");
    XCTAssertEqualObjects([[[[document components] schemas] objectForKey:@"Pets"] synopsis], @"array");
    XCTAssertEqualObjects([[document operationWithId:@"listPets"] synopsis], @"List pets");
    XCTAssertEqualObjects([[[[document operationWithId:@"listPets"] responses] objectForKey:@"default"] synopsis],
                          @"\u2192 #/components/responses/Error");
  } fixture:@"petstore.yaml"];
}

@end
