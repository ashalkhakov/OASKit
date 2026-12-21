#import <XCTest/XCTest.h>
#import <objc/runtime.h>
#import <UDCodeKit/UDCodeKit.h>
#import <UDPieceTable/UDTextModel.h>
#import "OASFakeService.h"
#import "OASUServices.h"
#import "OASUDocument.h"
#import <OASKit/OASRequestFile.h>
#import "OASUExtension.h"
#import "OASUEditorViewController.h"
#import "OASUInspectorViewController.h"
#import "OASUNavigatorViewController.h"
#import "OASUBuilderViewController.h"
#import "OASUBottomViewController.h"
#import "OASUServiceSheet.h"
#import "OASUCredentialSheet.h"
#import "OASUCredentialFieldRow.h"
#import "OASUImportSheet.h"
#import "OASUNewRequestSheet.h"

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

- (UDCodeDocument *)selectedDocument
{
  return nil;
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
  OASUImportSheet *importSheet = [[OASUImportSheet alloc] initWithServices:_services];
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

  XCTAssertNotNil([importSheet sheet]);
  XCTAssertEqual([[importSheet tabView] numberOfTabViewItems], 2);
  XCTAssertEqual([[importSheet tabView] delegate], (id)importSheet);
  XCTAssertEqual([[importSheet fileField] delegate], (id)importSheet);
  XCTAssertNotNil([importSheet environmentField]);
  XCTAssertNotNil([importSheet choicePopup]);
  XCTAssertNotNil([importSheet summaryLabel]);
  XCTAssertEqual([[importSheet curlTextView] delegate], (id)importSheet);
  XCTAssertNotNil([importSheet targetPopup]);
  XCTAssertNotNil([importSheet nameField]);
  XCTAssertNotNil([importSheet folderField]);
  XCTAssertNotNil([importSheet projectCheckbox]);
  XCTAssertNotNil([importSheet problemLabel]);
  XCTAssertEqual([[[navigator addMenu] itemWithTitle:@"Import Requests…"] target], (id)navigator);
  XCTAssertTrue(sel_isEqual([[[navigator itemMenu] itemWithTitle:@"Export to Postman…"] action], @selector(exportToPostman:)));
  XCTAssertNotNil([serviceSheet sheet]);
  XCTAssertNotNil([serviceSheet nameField]);
  XCTAssertNotNil([serviceSheet descriptionField]);
  XCTAssertNotNil([serviceSheet credentialsTable]);
  XCTAssertNotNil([credentialSheet sheet]);
  XCTAssertNotNil([credentialSheet typePopup]);
  XCTAssertNotNil([credentialSheet form]);
  XCTAssertEqual([[credentialSheet nameField] delegate], (id)credentialSheet);
  for (Class type in [OASCredential credentialClasses])
    {
      [[credentialSheet typePopup] selectItemWithTitle:[type displayName]];
      [credentialSheet typeChosen:nil];
      XCTAssertEqual([[credentialSheet rows] count], [[type fields] count], @"a row for each field of %@", type);
      for (OASUCredentialFieldRow *row in [credentialSheet rows])
        {
          XCTAssertEqual([[row view] superview], [credentialSheet form]);
          XCTAssertTrue([[[row label] stringValue] hasSuffix:[[[row field] label] stringByAppendingString:@":"]]);
          XCTAssertEqualObjects([[row label] toolTip], [[row field] hint]);
          XCTAssertNotNil([row problemLabel]);
          XCTAssertTrue([row control] != nil || [row textView] != nil || [row headersTable] != nil || [row fileStatus] != nil,
                        @"%@ has its control", [[row field] name]);
        }
    }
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
  OASUCredentialFieldRow *key, *place;
  OASCredential *credential;

  XCTAssertEqual([sheet credentialClass], [OASAPIKeyCredential class]);
  key = [sheet rowForField:@"key"];
  place = [sheet rowForField:@"in"];
  XCTAssertTrue([[key control] isKindOfClass:[NSSecureTextField class]], @"a secret typed hidden");
  XCTAssertTrue([[place control] isKindOfClass:[NSPopUpButton class]]);
  XCTAssertEqualObjects([(NSPopUpButton *)[place control] itemTitles], (@[ @"Header", @"Query parameter", @"Cookie" ]));
  XCTAssertTrue([[[key label] stringValue] hasPrefix:@"✱"], @"needed");
  XCTAssertFalse([[[place label] stringValue] hasPrefix:@"✱"]);
  XCTAssertEqualObjects([[(NSTextField *)[key control] cell] placeholderString], [[key field] hint]);
  XCTAssertTrue([[key problemLabel] isHidden], @"no problems before adding is tried");

  XCTAssertNil([sheet typedCredential]);
  XCTAssertTrue([[[sheet nameProblem] stringValue] length] > 0);
  XCTAssertFalse([[key problemLabel] isHidden], @"the key is needed");
  XCTAssertTrue([[place problemLabel] isHidden]);
  [[sheet nameField] setStringValue:@"Petstore key"];
  [[key control] setStringValue:@"special-key"];
  [key controlChanged:nil];
  XCTAssertTrue([[key problemLabel] isHidden], @"fixed as it is typed");
  credential = [sheet typedCredential];
  XCTAssertTrue([credential isKindOfClass:[OASAPIKeyCredential class]]);
  XCTAssertEqualObjects([credential name], @"Petstore key");
  XCTAssertEqualObjects([credential secretNamed:@"key"], @"special-key");
  XCTAssertEqualObjects([[store secretsForAccount:[credential identifier]] objectForKey:@"key"], @"special-key");
  XCTAssertFalse([[[credential propertyList] description] containsString:@"special-key"]);

  sheet = [[OASUCredentialSheet alloc] initWithCredential:credential secretStore:store];
  XCTAssertEqualObjects([[sheet nameField] stringValue], @"Petstore key");
  XCTAssertEqualObjects([[[sheet rowForField:@"key"] control] stringValue], @"special-key");
  [[sheet typePopup] selectItemWithTitle:[OASBearerCredential displayName]];
  [sheet typeChosen:nil];
  XCTAssertNil([sheet typedCredential], @"a bearer token is needed");
  XCTAssertEqualObjects([[store secretsForAccount:[credential identifier]] objectForKey:@"key"], @"special-key",
                        @"the store untouched until saved");
  [[[sheet rowForField:@"token"] control] setStringValue:@"t0k"];
  [[sheet rowForField:@"token"] controlChanged:nil];
  credential = [sheet typedCredential];
  XCTAssertTrue([credential isKindOfClass:[OASBearerCredential class]]);
  XCTAssertEqualObjects([store secretsForAccount:[credential identifier]], @{ @"token" : @"t0k" }, @"the key's secret gone with its type");
}

- (void)testTheCredentialFormHasAControlForEachKind
{
  OASUCredentialSheet *sheet = [[OASUCredentialSheet alloc] initWithCredential:nil secretStore:[[OASMemorySecretStore alloc] init]];
  OASUCredentialFieldRow *lifetime, *claims, *file, *headers;

  [[sheet nameField] setStringValue:@"Signed"];
  [[sheet typePopup] selectItemWithTitle:[OASJWTCredential displayName]];
  [sheet typeChosen:nil];
  lifetime = [sheet rowForField:@"lifetime"];
  claims = [sheet rowForField:@"claims"];
  file = [sheet rowForField:@"privateKey"];
  XCTAssertEqualObjects([[[lifetime view] viewWithTag:4] stringValue], @"seconds");
  XCTAssertNotNil([claims textView]);
  XCTAssertEqualObjects([[file fileStatus] stringValue], @"None chosen");
  [(NSPopUpButton *)[[sheet rowForField:@"algorithm"] control] selectItemWithTitle:@"RS256"];
  [[sheet rowForField:@"algorithm"] controlChanged:nil];
  [[lifetime control] setStringValue:@"soon"];
  [lifetime controlChanged:nil];
  XCTAssertNil([sheet typedCredential]);
  XCTAssertFalse([[lifetime problemLabel] isHidden]);
  XCTAssertFalse([[file problemLabel] isHidden], @"RS256 signs with a private key");
  XCTAssertTrue([[[sheet rowForField:@"secret"] problemLabel] isHidden]);
  XCTAssertEqual([lifetime height], NSHeight([[lifetime view] frame]), @"laid out with its problem");
  XCTAssertLessThan(NSMaxY([[lifetime view] frame]), NSMinY([[claims view] frame]) + 1, @"rows from the top down, not overlapping");
  [[lifetime control] setStringValue:@"600"];
  [lifetime controlChanged:nil];
  [file setFileContents:[@"-----BEGIN PRIVATE KEY-----" dataUsingEncoding:NSUTF8StringEncoding]];
  XCTAssertEqualObjects([[file fileStatus] stringValue], @"Chosen (27 bytes)");
  [[claims textView] setString:@"{\"scope\": \"read\"}"];
  [claims textDidChange:[NSNotification notificationWithName:NSTextDidChangeNotification object:[claims textView]]];
  XCTAssertEqualObjects([[sheet typedCredential] settingNamed:@"claims"], @"{\"scope\": \"read\"}");

  sheet = [[OASUCredentialSheet alloc] initWithCredential:nil secretStore:[[OASMemorySecretStore alloc] init]];
  [[sheet nameField] setStringValue:@"Gateway"];
  [[sheet typePopup] selectItemWithTitle:[OASHeaderCredential displayName]];
  [sheet typeChosen:nil];
  headers = [sheet rowForField:@"headers"];
  [headers addHeader:nil];
  XCTAssertEqual([[headers headersTable] numberOfRows], 1);
  [headers tableView:[headers headersTable] setObjectValue:@"X-Tenant" forTableColumn:[[headers headersTable] tableColumnWithIdentifier:@"name"] row:0];
  [headers tableView:[headers headersTable] setObjectValue:@"acme" forTableColumn:[[headers headersTable] tableColumnWithIdentifier:@"value"] row:0];
  XCTAssertEqualObjects([[sheet typedCredential] secretNamed:@"X-Tenant"], @"acme");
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

#pragma mark Importing and exporting

static NSString *const OASUTestCollection =
  @"{\"info\": {\"name\": \"Shop\", \"schema\": \"https://schema.getpostman.com/json/collection/v2.1.0/collection.json\"},"
  @" \"auth\": {\"type\": \"bearer\", \"bearer\": [{\"key\": \"token\", \"value\": \"{{token}}\"}]},"
  @" \"variable\": [{\"key\": \"base\", \"value\": \"https://shop.example.com/api\"}, {\"key\": \"token\", \"value\": \"s3cret\", \"type\": \"secret\"}],"
  @" \"item\": [{\"name\": \"Orders\", \"item\": [{\"name\": \"Get order\", \"request\": {\"method\": \"GET\","
  @" \"url\": {\"raw\": \"{{base}}/orders/:id\", \"variable\": [{\"key\": \"id\", \"value\": \"3\"}]}}}]}]}";

- (OASUService *)importIntoProject:(OASUImportSheet *)sheet import:(OASImport **)import
{
  __block OASUService *done = nil;
  __block OASImport *imported = nil;

  [sheet beginSheetForWindow:nil done:^(OASUService *service, OASImport *what) {
    done = service;
    imported = what;
  }];
  [sheet import:nil];
  if (import != NULL)
    *import = imported;
  return done;
}

- (void)testAnImportIsAServiceWithItsFilesAndCredentials
{
  NSString *shop = [_folder stringByAppendingPathComponent:@"Shop"];
  OASUImportSheet *sheet;
  OASUService *service;
  OASCredential *credential;
  OASMemorySecretStore *store = [[OASMemorySecretStore alloc] init];
  NSString *request;

  [_workbench setProject:[[UDProject alloc] initWithFolderURL:[NSURL fileURLWithPath:_folder isDirectory:YES]]];
  _services = [[OASUServices alloc] initWithWorkbench:(id<UDWorkbench>)_workbench];
  [_services setSecretStore:store];
  XCTAssertTrue([OASUTestCollection writeToFile:[_folder stringByAppendingPathComponent:@"shop.json"] atomically:YES
                                       encoding:NSUTF8StringEncoding error:NULL]);
  sheet = [[OASUImportSheet alloc] initWithServices:_services];
  XCTAssertNil([self importIntoProject:sheet import:NULL]);
  XCTAssertEqualObjects([[sheet problemLabel] stringValue], @"Choose the file to import.");
  [[sheet fileField] setStringValue:@"shop.json"];
  [sheet readFile];
  XCTAssertEqualObjects([[sheet nameField] stringValue], @"Shop");
  XCTAssertEqualObjects([[sheet folderField] stringValue], @"Shop");
  XCTAssertEqualObjects([[sheet summaryLabel] stringValue], @"Shop: 1 request.");
  XCTAssertTrue([[sheet choicePopup] isHidden]);
  service = [self importIntoProject:sheet import:NULL];
  XCTAssertNotNil(service, @"%@", [[sheet problemLabel] stringValue]);
  XCTAssertEqualObjects([service descriptionPath], @"Shop/Shop.yaml");
  XCTAssertTrue([service inProject]);
  XCTAssertEqual([_services serviceNamed:@"Shop"], service);
  XCTAssertTrue([[NSString stringWithContentsOfFile:[shop stringByAppendingPathComponent:@"Shop.yaml"] encoding:NSUTF8StringEncoding error:NULL]
                  containsString:@"/orders/{id}:"]);
  request = [NSString stringWithContentsOfFile:[shop stringByAppendingPathComponent:@"Orders/Get order.oasreq"] encoding:NSUTF8StringEncoding error:NULL];
  XCTAssertTrue([request containsString:@"\"getOrder\""], @"%@", request);
  credential = [_services credentialNamed:[[service credentialNames] objectForKey:@"bearerAuth"]];
  XCTAssertEqualObjects([credential name], @"Shop bearerAuth", @"%@", [service credentialNames]);
  XCTAssertEqualObjects([[store secretsForAccount:[credential identifier]] objectForKey:@"token"], @"s3cret");
  XCTAssertEqualObjects([[_services requestFilesOfService:service] valueForKey:@"path"], @[ @"Orders/Get order.oasreq" ]);

  sheet = [[OASUImportSheet alloc] initWithServices:_services];
  [[sheet fileField] setStringValue:@"shop.json"];
  [sheet readFile];
  XCTAssertNil([self importIntoProject:sheet import:NULL]);
  XCTAssertEqualObjects([[sheet problemLabel] stringValue], @"There is a service named Shop already.");
  [[sheet nameField] setStringValue:@"Shop 2"];
  XCTAssertNil([self importIntoProject:sheet import:NULL]);
  XCTAssertEqualObjects([[sheet problemLabel] stringValue], @"Shop/Orders/Get order.oasreq is there already: import into another folder.");
  XCTAssertNil([_services serviceNamed:@"Shop 2"]);
}

- (void)testWithNoProjectAnImportGoesBesideItsFile
{
  NSString *file = [_folder stringByAppendingPathComponent:@"shop.json"];
  NSString *shop = [_folder stringByAppendingPathComponent:@"Shop"];
  NSString *suggested;
  OASUImportSheet *sheet;
  OASUService *service;

  [_services setSecretStore:[[OASMemorySecretStore alloc] init]];
  XCTAssertEqualObjects([[_services URLOfPath:@"Shop"] path], [NSHomeDirectory() stringByAppendingPathComponent:@"Shop"]);
  suggested = [_services suggestedFolderNamed:@"Shop" besideURL:nil];
  XCTAssertTrue([suggested hasPrefix:@"~"], @"%@", suggested);
  XCTAssertEqualObjects([suggested stringByExpandingTildeInPath], [NSHomeDirectory() stringByAppendingPathComponent:@"Shop"]);
  XCTAssertTrue([OASUTestCollection writeToFile:file atomically:YES encoding:NSUTF8StringEncoding error:NULL]);
  sheet = [[OASUImportSheet alloc] initWithServices:_services];
  [[sheet fileField] setStringValue:file];
  [sheet readFile];
  XCTAssertEqualObjects([[[sheet folderField] stringValue] stringByExpandingTildeInPath], shop);
  XCTAssertFalse([[sheet projectCheckbox] isEnabled]);
  service = [self importIntoProject:sheet import:NULL];
  XCTAssertNotNil(service, @"%@", [[sheet problemLabel] stringValue]);
  XCTAssertEqualObjects([service descriptionPath], [shop stringByAppendingPathComponent:@"Shop.yaml"]);
  XCTAssertTrue([[NSFileManager defaultManager] fileExistsAtPath:[shop stringByAppendingPathComponent:@"Orders/Get order.oasreq"]]);
}

- (void)testACurlCommandIsAddedToAService
{
  OASUService *service = [self petstore];
  OASUImportSheet *sheet;
  OASImport *import = nil;
  OASMemorySecretStore *store = [[OASMemorySecretStore alloc] init];
  NSString *text;

  [_services setSecretStore:store];
  sheet = [[OASUImportSheet alloc] initWithServices:_services];
  [[sheet tabView] selectTabViewItemWithIdentifier:@"curl"];
  [[sheet curlTextView] setString:@"curl --frobnicate https://pets.example.com/v1/pets/42"];
  [[sheet targetPopup] selectItemWithTitle:@"Petstore"];
  [sheet targetChosen:nil];
  XCTAssertFalse([[sheet nameField] isEnabled]);
  XCTAssertNil([self importIntoProject:sheet import:&import]);
  XCTAssertTrue([[[sheet problemLabel] stringValue] containsString:@"--frobnicate"], @"%@", [[sheet problemLabel] stringValue]);
  [[sheet curlTextView] setString:@"curl 'https://pets.example.com/v1/pets/42/photos?size=2' -H 'X-API-Key: k1'"];
  XCTAssertEqual([self importIntoProject:sheet import:&import], service, @"%@", [[sheet problemLabel] stringValue]);
  text = [NSString stringWithContentsOfURL:_description encoding:NSUTF8StringEncoding error:NULL];
  XCTAssertTrue([text containsString:@"/pets/{petId}/photos:"], @"%@", text);
  XCTAssertFalse([text containsString:@"k1"]);
  XCTAssertEqualObjects([[[[import requests] firstObject] file] values], (@{ @"petId" : @"42", @"size" : @"2" }));
  XCTAssertEqualObjects([[store secretsForAccount:[[_services credentialNamed:[[service credentialNames] objectForKey:@"apiKey"]] identifier]]
                          objectForKey:@"key"], @"k1", @"%@", [service credentialNames]);
}

- (void)testAServiceIsExportedToPostman
{
  OASUService *service = [self petstore];
  OASRequestFile *file = [OASRequestFile fileForOperation:[[_services descriptionOfService:service error:NULL] operationWithId:@"showPetById"]
                                                  service:@"Petstore"];
  NSData *data;
  NSDictionary *collection;

  [file setValues:@{ @"petId" : @"9" }];
  XCTAssertTrue([[file text] writeToFile:[_folder stringByAppendingPathComponent:@"Show nine.oasreq"] atomically:YES encoding:NSUTF8StringEncoding error:NULL]);
  data = [_services postmanCollectionOfService:service error:NULL];
  collection = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL] : nil;
  XCTAssertEqualObjects([collection valueForKeyPath:@"info.name"], @"Petstore");
  XCTAssertTrue([[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] containsString:@"\"Show nine\""]);
  XCTAssertTrue([[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] containsString:@"https://pets.example.com/v1"]);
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
  OASRequestFile *file = [OASRequestFile fileForOperation:[description operationWithId:@"listPets"] service:[service name]];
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

  file = [OASRequestFile fileForOperation:[description operationWithId:@"showPetById"] service:[service name]];
  [file setValues:@{}];
  XCTAssertFalse([_services sendRequestFile:file title:@"showPetById" error:&error]);
  XCTAssertTrue([[error localizedDescription] containsString:@"petId"], @"%@", error);
}

- (void)testTheBuilderIsItsDocumentsText
{
  OASUService *service = [self petstore];
  OASDocument *description = [_services descriptionOfService:service error:NULL];
  OASRequestFile *file = [OASRequestFile fileForOperation:[description operationWithId:@"createPet"] service:[service name]];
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

#pragma mark File › New › File from Template…'s Request

/* Its command in the file/newFile menu (LanguageInfo.plist), registered as
 * the extension loads. */
- (void)testNewRequestIsInFileNewsMenu
{
  NSString *path = [[NSBundle bundleForClass:[OASUExtension class]] pathForResource:@"LanguageInfo" ofType:@"plist"];
  NSDictionary *contributes = [[NSDictionary dictionaryWithContentsOfFile:path] objectForKey:@"contributes"];
  UDCommandRegistry *commands = [[UDCommandRegistry alloc] init];
  NSArray<UDMenuEntry *> *entries;

  XCTAssertNotNil(contributes, @"%@", path);
  [commands addContributions:contributes source:@"API Workbench"];
  entries = [commands entriesOfMenu:UDMenuNewFile];
  XCTAssertEqualObjects([entries valueForKey:@"command"], @[ OASUNewRequestCommand ]);
  XCTAssertEqualObjects([entries valueForKey:@"title"], @[ @"Request…" ]);
  XCTAssertEqualObjects([entries valueForKey:@"group"], @[ @"OpenAPI" ]);
  [[[OASUExtension alloc] init] extensionDidLoad:[NSBundle bundleForClass:[OASUExtension class]]];
  XCTAssertTrue([[UDCommandRegistry sharedRegistry] hasCommand:OASUNewRequestCommand]);
}

/* Its options: the window's services, the chosen one's operations; Create
 * gives the service and operation chosen, and the request opens untitled,
 * to that operation. */
- (void)testNewRequestOptionsAreTheServicesOperations
{
  OASUService *petstore = [self petstore];
  OASDocument *description = [_services descriptionOfService:petstore error:NULL];
  OASUNewRequestSheet *sheet = [[OASUNewRequestSheet alloc] initWithServices:_services service:nil];
  __block OASUService *chosenService = nil;
  __block OASOperation *chosenOperation = nil;
  OASOperation *second;

  XCTAssertNotNil(sheet);
  XCTAssertEqualObjects([[sheet servicePopup] itemTitles], @[ @"Petstore" ]);
  XCTAssertEqual([sheet chosenService], petstore);
  XCTAssertEqual([[sheet operationPopup] numberOfItems], (NSInteger)[[description operations] count]);
  XCTAssertGreaterThan([[description operations] count], 1u);
  second = [[description operations] objectAtIndex:1];
  XCTAssertEqualObjects([[[sheet operationPopup] itemAtIndex:1] title], [second choiceTitle]);
  XCTAssertTrue([[sheet createButton] isEnabled]);
  XCTAssertEqualObjects([[sheet problemLabel] stringValue], @"");

  [[sheet operationPopup] selectItemAtIndex:1];
  [sheet operationChosen:nil];
  [sheet beginSheetForWindow:nil done:^(OASUService *service, OASOperation *operation) {
    chosenService = service;
    chosenOperation = operation;
  }];
  [sheet create:nil];
  XCTAssertEqual(chosenService, petstore);
  XCTAssertEqualObjects([chosenOperation pointer], [second pointer]);

  [_services openNewRequestForOperation:chosenOperation service:chosenService];
  XCTAssertEqual([[_workbench opened] count], 1u);
  XCTAssertEqualObjects([[[[_workbench opened] firstObject] textModel] getValue],
                        [[OASRequestFile fileForOperation:second service:@"Petstore"] text]);
}

/* A window without services: nothing to create, and why; Cancel gives
 * nothing. */
- (void)testNewRequestOptionsWithoutServicesAskForOne
{
  OASUNewRequestSheet *sheet = [[OASUNewRequestSheet alloc] initWithServices:_services service:nil];
  __block BOOL done = NO;
  __block OASOperation *chosenOperation = nil;

  XCTAssertNotNil(sheet);
  XCTAssertNil([sheet chosenService]);
  XCTAssertFalse([[sheet servicePopup] isEnabled]);
  XCTAssertFalse([[sheet createButton] isEnabled]);
  XCTAssertTrue([[[sheet problemLabel] stringValue] hasPrefix:@"This window has no services"]);
  [sheet beginSheetForWindow:nil done:^(OASUService *service, OASOperation *operation) {
    done = YES;
    chosenOperation = operation;
  }];
  [sheet cancel:nil];
  XCTAssertTrue(done);
  XCTAssertNil(chosenOperation);

  [self petstore];
  [sheet chooseService:[_services serviceNamed:@"Petstore"]];
  XCTAssertTrue([[sheet createButton] isEnabled]);
}

/* Previous ends the options and runs New File… again, Request selected,
 * for the window; without a Previous to run, it is hidden. */
- (void)testNewRequestOptionsGoBackToTheChooser
{
  OASUExtension *extension = [[OASUExtension alloc] init];
  OASUNewRequestSheet *sheet;
  __block id ranFor = nil;
  __block NSArray *ranWith = nil;
  NSDate *until = [NSDate dateWithTimeIntervalSinceNow:5];
  OASUNewRequestSheet *plain = [[OASUNewRequestSheet alloc] initWithServices:_services service:nil];

  [plain beginSheetForWindow:nil done:^(OASUService *service, OASOperation *operation) {}];
  XCTAssertTrue([[plain previousButton] isHidden]);
  [plain cancel:nil];

  [[UDCommandRegistry sharedRegistry] registerCommand:UDCommandShowNewFileEntries
                                              handler:^id(id<UDWorkbench> workbench, NSArray *arguments) {
    ranFor = workbench;
    ranWith = arguments;
    return nil;
  }];
  [extension extensionDidLoad:[NSBundle bundleForClass:[OASUExtension class]]];
  sheet = [extension newRequestInWorkbench:(id<UDWorkbench>)_workbench];
  XCTAssertNotNil(sheet);
  XCTAssertFalse([[sheet previousButton] isHidden]);
  XCTAssertEqualObjects([[sheet previousButton] title], @"Previous");
  [sheet goPrevious:nil];
  XCTAssertFalse([[sheet sheet] isVisible]);
  while (ranWith == nil && [until timeIntervalSinceNow] > 0)
    [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
  XCTAssertEqual(ranFor, _workbench);
  XCTAssertEqualObjects(ranWith, @[ OASUNewRequestCommand ]);
  XCTAssertEqual([[_workbench opened] count], 0u);
}

@end
