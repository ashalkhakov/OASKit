#import <XCTest/XCTest.h>
#import <objc/runtime.h>
#import <UDCodeKit/UDCodeKit.h>
#import <UDPieceTable/UDTextModel.h>
#import "OASFakeService.h"
#import "OASUServices.h"
#import "OASUDocument.h"
#import "OASURequestFile.h"
#import "OASUExtension.h"
#import "OASUEditorViewController.h"
#import "OASUInspectorViewController.h"
#import "OASUNavigatorViewController.h"
#import "OASUBuilderViewController.h"
#import "OASUBottomViewController.h"
#import "OASUServiceSheet.h"
#import "OASUCredentialSheet.h"

/* The window's side, as much of it as the extension asks of: its project
 * (a folder of the test's own, or none), its window, and what it was
 * asked to show. */
@interface OASUTestWorkbench : NSObject
@property (nonatomic, strong, nullable) UDProject *project;
@property (nonatomic, strong, nullable) NSWindow *window;
@property (nonatomic, strong) NSMutableArray<NSViewController *> *shownInBottomArea;
@property (nonatomic, strong) NSMutableArray<UDCodeDocument *> *opened;
@property (nonatomic, strong) NSMutableArray<NSURL *> *shownURLs;
@end

@implementation OASUTestWorkbench

- (instancetype)init
{
  if ((self = [super init]) != nil)
    {
      _shownInBottomArea = [NSMutableArray array];
      _opened = [NSMutableArray array];
      _shownURLs = [NSMutableArray array];
    }
  return self;
}

- (void)openUntitledDocumentWithText:(NSString *)text languageMode:(NSString *)mode name:(NSString *)name
{
  [_opened addObject:[[UDCodeDocument alloc] initWithText:text fileURL:nil languageMode:nil]];
}

- (void)showBottomAreaViewController:(NSViewController *)viewController title:(NSString *)title extension:(id)extension
{
  [_shownInBottomArea addObject:viewController];
}

- (void)showURL:(NSURL *)url
{
  [_shownURLs addObject:url];
}

- (void)showDocumentAsText:(UDCodeDocument *)document
{
}

@end

@interface OASUTests : XCTestCase
@end

@implementation OASUTests
{
  OASUTestWorkbench *_workbench;
  OASUServices *_services;
  NSString *_folder;
  NSURL *_description;
  NSMutableArray<OASUAnswer *> *_answers;
  NSDictionary *_defaultsBefore;
}

- (void)setUp
{
  NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
  NSMutableDictionary *before = [NSMutableDictionary dictionary];
  NSString *fixture = [[NSBundle bundleForClass:[self class]] pathForResource:@"petstore" ofType:@"yaml"];

  [super setUp];
  [NSApplication sharedApplication];
  for (NSString *key in @[ @"OASUServices", @"OASUCredentials" ])
    {
      if ([defaults objectForKey:key] != nil)
        [before setObject:[defaults objectForKey:key] forKey:key];
      [defaults removeObjectForKey:key];
    }
  _defaultsBefore = before;
  _folder = [NSTemporaryDirectory() stringByAppendingPathComponent:[[NSUUID UUID] UUIDString]];
  [[NSFileManager defaultManager] createDirectoryAtPath:_folder withIntermediateDirectories:YES attributes:nil error:NULL];
  _description = [NSURL fileURLWithPath:[_folder stringByAppendingPathComponent:@"petstore.yaml"]];
  XCTAssertTrue([[NSFileManager defaultManager] copyItemAtPath:fixture toPath:[_description path] error:NULL]);
  _workbench = [[OASUTestWorkbench alloc] init];
  _services = [[OASUServices alloc] initWithWorkbench:(id<UDWorkbench>)_workbench];
  _answers = [NSMutableArray array];
  [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(answerCame:) name:OASUAnswerNotification object:nil];
}

- (void)tearDown
{
  NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];

  [[NSNotificationCenter defaultCenter] removeObserver:self];
  for (NSString *key in @[ @"OASUServices", @"OASUCredentials" ])
    {
      if ([_defaultsBefore objectForKey:key] != nil)
        [defaults setObject:[_defaultsBefore objectForKey:key] forKey:key];
      else
        [defaults removeObjectForKey:key];
    }
  [[NSFileManager defaultManager] removeItemAtPath:_folder error:NULL];
  [super tearDown];
}

- (void)answerCame:(NSNotification *)notification
{
  [_answers addObject:[[notification userInfo] objectForKey:OASUAnswerKey]];
}

/* The run loop turned until the condition holds, five seconds at most. */
- (BOOL)waitFor:(BOOL (^)(void))condition
{
  NSDate *until = [NSDate dateWithTimeIntervalSinceNow:5];

  while (!condition() && [until timeIntervalSinceNow] > 0)
    [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
  return condition();
}

- (OASUService *)petstore
{
  OASUService *service = [OASUService serviceNamed:@"Petstore" description:[_description path]
                                           baseURL:[NSURL URLWithString:@"https://pets.example.com/v1"] inProject:NO];

  [_services addService:service];
  return [_services serviceNamed:@"Petstore"];
}

- (UDCodeDocument *)openDescription
{
  NSError *error = nil;
  OASUDocument *model = [[OASUDocument alloc] initWithURL:_description fileSystemProvider:nil error:&error];

  XCTAssertNotNil(model, @"%@", error);
  return [[UDCodeDocument alloc] initWithCustomDocument:model URL:_description fileSystemProvider:nil languageMode:nil];
}

#pragma mark The XIBs

- (void)testTheViewsAndMenusLoadConnected
{
  UDCodeDocument *document = [self openDescription];
  OASUEditorViewController *editor = [[OASUEditorViewController alloc] initWithDocument:document services:_services];
  OASUNavigatorViewController *navigator = [[OASUNavigatorViewController alloc] initWithServices:_services];
  OASUBottomViewController *bottom = [[OASUBottomViewController alloc] initWithServices:_services];
  UDCodeDocument *request = [[UDCodeDocument alloc] initWithText:@"" fileURL:nil languageMode:nil];
  OASUBuilderViewController *builder = [[OASUBuilderViewController alloc] initWithServices:_services document:request];
  OASUInspectorViewController *inspector = [editor inspector];
  OASUServiceSheet *serviceSheet = [[OASUServiceSheet alloc] initWithService:nil services:_services];
  OASUCredentialSheet *credentialSheet = [[OASUCredentialSheet alloc] initWithCredential:nil secretStore:[[OASMemorySecretStore alloc] init]];
  NSWindow *window;

  XCTAssertNotNil([editor view]);
  XCTAssertNotNil([editor outlineView]);
  XCTAssertEqual([[editor outlineView] menu], [editor elementMenu]);
  XCTAssertEqual([[[editor elementMenu] itemWithTitle:@"Add"] submenu], [editor addMenu]);
  XCTAssertEqual([[editor addMenu] delegate], (id)editor);
  XCTAssertEqual([[[editor elementMenu] itemWithTitle:@"Remove"] target], (id)editor);
  window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 640, 420) styleMask:NSWindowStyleMaskTitled
                                         backing:NSBackingStoreBuffered defer:YES];
  [[window contentView] addSubview:[editor view]];
  XCTAssertEqual([[editor view] nextResponder], (NSResponder *)editor, @"the tab's controller is in the chain");
  XCTAssertEqualObjects([editor inspectorViewControllers], @[ inspector ]);

  XCTAssertNotNil([inspector view]);
  XCTAssertNotNil([inspector titleLabel]);
  XCTAssertEqual([[inspector fieldsTable] dataSource], (id)inspector);
  XCTAssertEqual([[inspector fieldsTable] numberOfColumns], 2, @"the template columns taken out");

  XCTAssertNotNil([navigator view]);
  XCTAssertEqual([[navigator outlineView] menu], [navigator itemMenu]);
  XCTAssertNotNil([[navigator addMenu] itemWithTitle:@"Add Service…"]);
  XCTAssertEqual([[[navigator itemMenu] itemWithTitle:@"New Request"] target], (id)navigator);

  XCTAssertNotNil([bottom view]);
  XCTAssertNotNil([bottom paneSwitch]);
  XCTAssertNotNil([bottom bodyView]);
  XCTAssertEqual([[bottom logTable] dataSource], (id)bottom);
  XCTAssertNotNil([bottom exchangeView]);

  XCTAssertNotNil([builder view]);
  XCTAssertNotNil([builder servicePopup]);
  XCTAssertNotNil([builder operationPopup]);
  XCTAssertEqual([[builder parametersTable] dataSource], (id)builder);
  XCTAssertNotNil([builder mediaTypePopup]);
  XCTAssertEqual([[builder bodyView] delegate], (id)builder);
  XCTAssertTrue(sel_isEqual([[builder executeButton] action], @selector(execute:)));

  XCTAssertNotNil([serviceSheet sheet]);
  XCTAssertNotNil([serviceSheet nameField]);
  XCTAssertNotNil([serviceSheet descriptionField]);
  XCTAssertNotNil([serviceSheet credentialsTable]);
  XCTAssertNotNil([credentialSheet sheet]);
  XCTAssertNotNil([credentialSheet typePopup]);
  XCTAssertEqual([[credentialSheet settingsTable] numberOfColumns], 2, @"the secret column taken out");
}

#pragma mark Services and credentials

- (void)testServicesAreKeptWhereTheySay
{
  UDProject *project;
  NSData *data;
  NSDictionary *settings;
  OASUServices *again;

  [self petstore];
  XCTAssertEqualObjects([[[NSUserDefaults standardUserDefaults] arrayForKey:@"OASUServices"] valueForKey:@"name"], @[ @"Petstore" ]);
  again = [[OASUServices alloc] initWithWorkbench:(id<UDWorkbench>)_workbench];
  XCTAssertEqualObjects([[[again serviceNamed:@"Petstore"] baseURL] absoluteString], @"https://pets.example.com/v1");

  project = [[UDProject alloc] initWithFolderURL:[NSURL fileURLWithPath:_folder isDirectory:YES]];
  [_workbench setProject:project];
  again = [[OASUServices alloc] initWithWorkbench:(id<UDWorkbench>)_workbench];
  [again addService:[OASUService serviceNamed:@"Shared" description:@"petstore.yaml" baseURL:nil inProject:YES]];
  data = [NSData dataWithContentsOfURL:[project settingsURL]];
  settings = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL] : nil;
  XCTAssertEqualObjects([[settings objectForKey:@"openapiServices"] valueForKey:@"name"], @[ @"Shared" ]);
  XCTAssertEqualObjects([[[again descriptionURLOfService:[again serviceNamed:@"Shared"]] URLByResolvingSymlinksInPath] path],
                        [[_description URLByResolvingSymlinksInPath] path]);
  XCTAssertEqual([again serviceOfDescriptionURL:_description], [again serviceNamed:@"Shared"]);
}

- (void)testTheCredentialSheetKeepsSecretsInItsStore
{
  OASMemorySecretStore *store = [[OASMemorySecretStore alloc] init];
  OASUCredentialSheet *sheet = [[OASUCredentialSheet alloc] initWithCredential:nil secretStore:store];
  NSUInteger basic = [[OASCredential credentialClasses] indexOfObject:[OASBasicCredential class]];
  OASCredential *credential;

  XCTAssertNil([sheet typedCredential], @"no name");
  XCTAssertTrue([[[sheet problemLabel] stringValue] length] > 0);
  [[sheet nameField] setStringValue:@"Pets login"];
  [[sheet typePopup] selectItemAtIndex:(NSInteger)basic];
  [sheet typeChosen:nil];
  XCTAssertEqual([[sheet settingsTable] numberOfRows], 2);
  [sheet setValue:@"aladdin" forRow:@"user"];
  [sheet setValue:@"open sesame" forRow:@"password"];
  credential = [sheet typedCredential];
  XCTAssertTrue([credential isKindOfClass:[OASBasicCredential class]]);
  XCTAssertEqualObjects([credential settingNamed:@"user"], @"aladdin");
  XCTAssertEqualObjects([credential secretNamed:@"password"], @"open sesame");
  XCTAssertFalse([[[credential propertyList] description] containsString:@"sesame"]);

  sheet = [[OASUCredentialSheet alloc] initWithCredential:credential secretStore:store];
  XCTAssertEqualObjects([[sheet nameField] stringValue], @"Pets login");
  XCTAssertEqualObjects([[sheet typedCredential] identifier], [credential identifier], @"edited, the same credential");
}

- (void)testTheServiceSheetSaysWhatIsMissing
{
  OASUServiceSheet *sheet = [[OASUServiceSheet alloc] initWithService:nil services:_services];
  OASUService *service;

  XCTAssertNil([sheet typedService]);
  [[sheet nameField] setStringValue:@"Petstore"];
  XCTAssertNil([sheet typedService], @"no description");
  [[sheet descriptionField] setStringValue:[_description path]];
  [sheet readSchemes];
  XCTAssertEqualObjects([sheet schemeNames], (@[ @"apiKey", @"oauth" ]));
  [[sheet baseURLField] setStringValue:@"not a URL"];
  XCTAssertNil([sheet typedService]);
  [[sheet baseURLField] setStringValue:@""];
  [sheet setCredentialName:@"Pets key" forScheme:@"apiKey"];
  service = [sheet typedService];
  XCTAssertEqualObjects([service name], @"Petstore");
  XCTAssertNil([service baseURL], @"the description's first server");
  XCTAssertEqualObjects([service credentialNames], @{ @"apiKey" : @"Pets key" });
}

#pragma mark The description

- (void)testTheDocumentIsItsModel
{
  NSError *error = nil;
  NSString *read = [NSString stringWithContentsOfURL:_description encoding:NSUTF8StringEncoding error:NULL];
  OASUDocument *model = [[OASUDocument alloc] initWithURL:_description fileSystemProvider:nil error:&error];
  OASEditor *editor = [model editor];
  NSString *changed;

  XCTAssertTrue([OASUDocument isDescription:[read dataUsingEncoding:NSUTF8StringEncoding]]);
  XCTAssertEqual([OASUDocument openDocumentAtURL:_description], model);
  XCTAssertFalse([model isEdited]);
  [[model undoManager] beginUndoGrouping];
  [editor change:@"Change summary" block:^{
    [[[model document] operationWithId:@"listPets"] setValue:@"Every pet" forField:@"summary"];
  }];
  [[model undoManager] endUndoGrouping];
  XCTAssertTrue([model isEdited]);
  changed = [model textOfDocument];
  XCTAssertTrue([changed containsString:@"summary: Every pet"]);
  [[model undoManager] undo];
  XCTAssertEqualObjects([model textOfDocument], read);

  XCTAssertTrue([model applyText:changed error:&error], @"%@", error);
  XCTAssertNotEqual([model editor], editor, @"the text's own model");
  XCTAssertEqualObjects([[[model document] operationWithId:@"listPets"] summary], @"Every pet");
  XCTAssertTrue([model saveCustomDocument:&error], @"%@", error);
  XCTAssertEqualObjects([NSString stringWithContentsOfURL:_description encoding:NSUTF8StringEncoding error:NULL], changed);
  XCTAssertFalse([model applyText:@"openapi: [" error:&error]);
}

- (void)testTheEditorOutlinesAddsRenamesAndRemoves
{
  UDCodeDocument *document = [self openDescription];
  OASUDocument *model = (OASUDocument *)[document customDocument];
  OASUEditorViewController *editor = [[OASUEditorViewController alloc] initWithDocument:document services:_services];
  OASSchema *pet = [[model document] schemaNamed:@"Pet"];
  NSMenuItem *add;
  OASObject *added;

  NSUndoManager *undo = [model undoManager];

  [undo setGroupsByEvent:NO];
  (void)[editor view];
  [editor selectObject:pet];
  XCTAssertEqual([editor selectedObject], pet);
  XCTAssertEqual([[editor inspector] object], pet);
  XCTAssertTrue([[editor elementMenu] numberOfItems] > 0);
  [editor menuNeedsUpdate:[editor addMenu]];
  add = (NSMenuItem *)[[editor addMenu] itemWithTitle:@"properties"];
  XCTAssertNotNil(add);
  [undo beginUndoGrouping];
  [editor addElement:add];
  [undo endUndoGrouping];
  added = [editor selectedObject];
  XCTAssertEqualObjects([added keyInOwner], @"new");
  XCTAssertEqual([[pet properties] objectForKey:@"new"], added);
  [undo beginUndoGrouping];
  [editor outlineView:[editor outlineView] setObjectValue:@"nickname" forTableColumn:[[[editor outlineView] tableColumns] firstObject]
               byItem:added];
  [undo endUndoGrouping];
  XCTAssertEqual([[pet properties] objectForKey:@"nickname"], added);
  [editor selectObject:added];
  XCTAssertTrue([editor validateMenuItem:(NSMenuItem *)[[editor elementMenu] itemWithTitle:@"Remove"]]);
  [undo beginUndoGrouping];
  [editor removeElement:nil];
  [undo endUndoGrouping];
  XCTAssertNil([[pet properties] objectForKey:@"nickname"]);
  XCTAssertEqual([editor selectedObject], pet, @"its owner chosen");
  [undo undo];
  XCTAssertNotNil([[pet properties] objectForKey:@"nickname"], @"the removal undone");
  [undo undo];
  XCTAssertNotNil([[pet properties] objectForKey:@"new"], @"the renaming undone");

  [editor findIssues];
  XCTAssertNotNil([document diagnosticStore]);
}

- (void)testTheInspectorEditsAField
{
  UDCodeDocument *document = [self openDescription];
  OASUDocument *model = (OASUDocument *)[document customDocument];
  OASUInspectorViewController *inspector = [[OASUInspectorViewController alloc] init];
  OASOperation *operation = [[model document] operationWithId:@"listPets"];
  OASParameter *limit = [[operation parameters] firstObject];

  [inspector setEditor:[model editor]];
  [inspector setObject:operation];
  (void)[inspector view];
  XCTAssertTrue([[[inspector fields] valueForKey:@"key"] containsObject:@"summary"]);
  XCTAssertFalse([[[inspector fields] valueForKey:@"key"] containsObject:@"responses"], @"objects are the outline's");
  XCTAssertTrue([inspector setText:@"All the pets" ofField:[OASOperation fieldNamed:@"summary"]]);
  XCTAssertEqualObjects([operation summary], @"All the pets");
  [inspector setObject:limit];
  XCTAssertEqualObjects([inspector textOfField:[OASParameter fieldNamed:@"required"]], @"0");
  XCTAssertTrue([inspector setText:@"true" ofField:[OASParameter fieldNamed:@"required"]]);
  XCTAssertEqualObjects([limit required], @YES);
  XCTAssertFalse([inspector setText:@"maybe" ofField:[OASParameter fieldNamed:@"required"]]);
  XCTAssertTrue([inspector setText:@"{\"a\": [1, true]}" ofField:[OASParameter fieldNamed:@"example"]]);
  XCTAssertEqualObjects([inspector textOfField:[OASParameter fieldNamed:@"example"]], @"{\"a\":[1,true]}");
  [[model undoManager] undo];
  XCTAssertNil([limit example]);
}

#pragma mark Requests

- (void)testARequestIsSentAndAnswered
{
  OASFakeTransport *transport = [[OASFakeTransport alloc] initWithAnswer:^OASFakeAnswer *(NSURLRequest *request, NSUInteger index) {
    return [OASFakeAnswer status:200 JSON:@[ @{ @"id" : @1, @"name" : @"Rex" } ]];
  }];
  OASUService *service = [self petstore];
  OASDocument *description = [_services descriptionOfService:service error:NULL];
  OASURequestFile *file = [OASURequestFile fileForOperation:[description operationWithId:@"listPets"] service:[service name]];
  OASUBottomViewController *bottom = [[OASUBottomViewController alloc] initWithServices:_services];
  OASUExtension *extension = [[OASUExtension alloc] init];
  NSError *error = nil;
  OASUAnswer *answer;

  [_services setTransport:transport];
  [_services setExtension:extension];
  [_services setBottomPane:bottom];
  (void)[bottom view];
  [file setValues:@{ @"limit" : @"5" }];
  XCTAssertEqualObjects([[[_services URLRequestOfFile:file error:&error] URL] absoluteString], @"https://pets.example.com/v1/pets?limit=5");
  XCTAssertTrue([_services sendRequestFile:file title:@"listPets" error:&error], @"%@", error);
  XCTAssertTrue([self waitFor:^BOOL { return [self->_answers count] > 0; }]);
  answer = [_answers firstObject];
  XCTAssertEqual([answer status], 200);
  XCTAssertTrue([[answer text] containsString:@"Rex"]);
  XCTAssertEqual([bottom answer], answer);
  XCTAssertTrue([[[bottom statusLabel] stringValue] hasPrefix:@"200 "], @"%@", [[bottom statusLabel] stringValue]);
  XCTAssertTrue([[[bottom bodyView] string] containsString:@"Rex"]);
  XCTAssertEqualObjects([_workbench shownInBottomArea], @[ bottom ]);
  XCTAssertTrue([self waitFor:^BOOL { return [[self->_services exchanges] count] > 0; }]);
  XCTAssertTrue([[[[_services exchanges] firstObject] transcript] hasPrefix:@"GET /v1/pets?limit=5 HTTP/1.1"]);
  [bottom showPane:OASUBottomWireLog];
  XCTAssertEqual([[bottom logTable] numberOfRows], 1);

  file = [OASURequestFile fileForOperation:[description operationWithId:@"showPetById"] service:[service name]];
  [file setValues:@{}];
  XCTAssertFalse([_services sendRequestFile:file title:@"showPetById" error:&error]);
  XCTAssertTrue([[error localizedDescription] containsString:@"petId"], @"%@", error);
}

- (void)testTheBuilderIsItsDocumentsText
{
  OASUService *service = [self petstore];
  OASDocument *description = [_services descriptionOfService:service error:NULL];
  OASURequestFile *file = [OASURequestFile fileForOperation:[description operationWithId:@"createPet"] service:[service name]];
  UDCodeDocument *document = [[UDCodeDocument alloc] initWithText:[file text] fileURL:nil languageMode:nil];
  OASUBuilderViewController *builder = [[OASUBuilderViewController alloc] initWithServices:_services document:document];
  NSString *text;

  (void)[builder view];
  XCTAssertEqualObjects([[builder servicePopup] titleOfSelectedItem], @"Petstore");
  XCTAssertTrue([[[builder operationPopup] titleOfSelectedItem] hasPrefix:@"POST /pets"]);
  XCTAssertEqualObjects([[builder mediaTypePopup] titleOfSelectedItem], @"application/json");
  XCTAssertTrue([[[builder bodyView] string] containsString:@"\"name\""], @"a sample body: %@", [[builder bodyView] string]);
  XCTAssertTrue([[[builder requestLabel] stringValue] hasPrefix:@"POST https://pets.example.com/v1/pets"]
                  || [[[builder requestLabel] stringValue] containsString:@"apiKey"], @"%@", [[builder requestLabel] stringValue]);

  [[builder operationPopup] selectItemWithTitle:@"GET /pets \u2014 listPets"];
  [builder operationChosen:nil];
  XCTAssertEqual([[builder parametersTable] numberOfRows], 1);
  [builder tableView:[builder parametersTable] setObjectValue:@"7"
      forTableColumn:[[builder parametersTable] tableColumnWithIdentifier:@"value"] row:0];
  [builder write];
  text = [[document textModel] getValue];
  XCTAssertTrue([text containsString:@"\"operation\" : \"listPets\""] || [text containsString:@"\"operation\": \"listPets\""], @"%@", text);
  XCTAssertTrue([text containsString:@"\"limit\""], @"%@", text);
  XCTAssertEqualObjects([[builder requestLabel] stringValue], @"GET https://pets.example.com/v1/pets?limit=7");
  XCTAssertTrue([[builder curl] containsString:@"pets?limit=7"]);

  [[document textModel] applyEdits:@[ [[UDTextModelEdit alloc] initWithRange:[[document textModel] validateRange:(UDRange){ 1, 1, NSIntegerMax, NSIntegerMax }]
                                                                         text:[[file text] stringByReplacingOccurrencesOfString:@"createPet" withString:@"showPetById"]] ]];
  XCTAssertTrue([[[builder operationPopup] titleOfSelectedItem] hasPrefix:@"GET /pets/{petId}"], @"the text read back");
}

- (void)testTheNavigatorListsOperationsAndStartsRequests
{
  OASUNavigatorViewController *navigator;
  OASUService *service = [self petstore];
  NSOutlineView *outline;
  NSInteger row;
  id operation = nil;

  navigator = [[OASUNavigatorViewController alloc] initWithServices:_services];
  (void)[navigator view];
  outline = [navigator outlineView];
  [outline expandItem:service];
  for (row = 0; row < [outline numberOfRows]; row++)
    {
      id item = [outline itemAtRow:row];

      if ([item isKindOfClass:[OASOperation class]] && [[item operationId] isEqualToString:@"listPets"])
        operation = item;
      else if (![item isKindOfClass:[OASOperation class]] && ![item isKindOfClass:[NSString class]] && ![item isKindOfClass:[OASUService class]])
        [outline expandItem:item];
    }
  if (operation == nil)
    for (row = 0; row < [outline numberOfRows]; row++)
      if ([[outline itemAtRow:row] isKindOfClass:[OASOperation class]] && [[[outline itemAtRow:row] operationId] isEqualToString:@"listPets"])
        operation = [outline itemAtRow:row];
  XCTAssertNotNil(operation);
  [navigator selectItem:operation];
  XCTAssertEqual([navigator serviceOfItem:[navigator selectedItem]], service);
  [navigator newRequest:nil];
  XCTAssertEqual([[_workbench opened] count], 1u);
  XCTAssertTrue([[[[[_workbench opened] firstObject] textModel] getValue] containsString:@"listPets"]);
  [navigator openDescription:nil];
  XCTAssertEqualObjects([[[[_workbench shownURLs] firstObject] URLByResolvingSymlinksInPath] path], [[_description URLByResolvingSymlinksInPath] path]);
}

@end
