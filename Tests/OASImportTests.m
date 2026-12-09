#import "OASTestSupport.h"

@interface OASImportTests : XCTestCase
@end

static NSData *OASImportFixture(id test, NSString *name)
{
  return [OASFixtureText(test, [@"import" stringByAppendingPathComponent:name]) dataUsingEncoding:NSUTF8StringEncoding];
}

static NSArray<NSString *> *OASErrorsIn(OASDocument *document)
{
  NSMutableArray *errors = [NSMutableArray array];

  for (OASProblem *problem in [OASValidator problemsInDocument:document])
    if ([problem severity] == OASProblemError)
      [errors addObject:[problem message]];
  return errors;
}

static OASNamedRequest *OASRequestAt(OASImport *import, NSString *path)
{
  for (OASNamedRequest *request in [import requests])
    if ([[request path] isEqualToString:path])
      return request;
  return nil;
}

static id OASJSONOf(NSData *data)
{
  return [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];
}

@implementation OASImportTests

- (OASImport *)postmanImport
{
  NSError *error = nil;
  OASCollection *collection = [OASCollection collectionWithPostmanData:OASImportFixture(self, @"petstore.postman_collection.json") error:&error];
  NSArray *environment = [OASCollection variablesInPostmanEnvironment:OASImportFixture(self, @"petstore.postman_environment.json") error:&error];
  OASImport *import;

  XCTAssertNotNil(collection, @"%@", error);
  XCTAssertNotNil(environment, @"%@", error);
  [collection addVariables:environment];
  import = [collection importAsService:@"Petstore" format:OASFormatYAML error:&error];
  XCTAssertNotNil(import, @"%@", error);
  return import;
}

- (void)testFormats
{
  XCTAssertEqual([OASCollection formatOfData:OASImportFixture(self, @"petstore.postman_collection.json")], OASCollectionFormatPostman);
  XCTAssertEqual([OASCollection formatOfData:OASImportFixture(self, @"petstore.postman_environment.json")], OASCollectionFormatPostmanEnvironment);
  XCTAssertEqual([OASCollection formatOfData:OASImportFixture(self, @"users.insomnia.json")], OASCollectionFormatInsomnia);
  XCTAssertEqual([OASCollection formatOfData:OASImportFixture(self, @"recording.har")], OASCollectionFormatHAR);
  XCTAssertEqual([OASCollection formatOfData:[@"  curl https://x.example.com" dataUsingEncoding:NSUTF8StringEncoding]], OASCollectionFormatCurl);
  XCTAssertEqual([OASCollection formatOfData:[@"{\"a\": 1}" dataUsingEncoding:NSUTF8StringEncoding]], OASCollectionFormatUnknown);
  XCTAssertEqualObjects([OASCollection choiceLabelOfData:OASImportFixture(self, @"recording.har")], @"Host");
  XCTAssertEqualObjects([OASCollection choicesInData:OASImportFixture(self, @"recording.har")], @[ @"api.example.com" ]);
  XCTAssertEqualObjects([OASCollection choicesInData:OASImportFixture(self, @"users.insomnia.json")], (@[ @"Prod", @"Dev" ]));
  XCTAssertNil([OASCollection choiceLabelOfData:OASImportFixture(self, @"petstore.postman_collection.json")]);
}

- (void)testPostmanCollectionRead
{
  NSError *error = nil;
  OASCollection *collection = [OASCollection collectionWithPostmanData:OASImportFixture(self, @"petstore.postman_collection.json") error:&error];
  OASCapturedRequest *find = [[collection requests] firstObject], *get = [[collection requests] objectAtIndex:1];
  OASCapturedRequest *login = [[collection requests] objectAtIndex:4];

  XCTAssertEqualObjects([collection name], @"Swagger Petstore");
  XCTAssertEqual([[collection requests] count], 6u);
  XCTAssertEqualObjects([collection folderDescriptions], @{ @"Pets" : @"Everything about your pets" });
  XCTAssertEqualObjects([find folders], @[ @"Pets" ]);
  XCTAssertEqualObjects([find url], @"{{baseUrl}}/pet/findByStatus");
  XCTAssertEqualObjects([find query], (@[ @[ @"status", @"available" ] ]));
  XCTAssertEqualObjects([get pathVariables], @{ @"petId" : @"1" });
  XCTAssertEqualObjects([get descriptionText], @"One pet, by its id.");
  XCTAssertEqualObjects([[collection auth] type], @"apikey");
  XCTAssertEqualObjects([[[collection requests] objectAtIndex:3] auth].type, @"noauth");
  XCTAssertEqualObjects([login formFields], (@[ @[ @"username", @"user1" ], @[ @"password", @"{{password}}" ] ]));
  XCTAssertEqualObjects([login mediaType], @"application/x-www-form-urlencoded");
}

- (void)testPostmanImport
{
  OASImport *import = [self postmanImport];
  OASDocument *document = [import document];
  OASOperation *find = [document operationWithId:@"findPetsByStatus"];
  OASOperation *get = [document operationWithId:@"getPet"];
  OASCredential *apiKey = [[import credentials] objectForKey:@"api_key"];
  OASNamedRequest *getFile = OASRequestAt(import, @"Pets/Get pet.oasreq");
  OASNamedRequest *login = OASRequestAt(import, @"Store/Log in.oasreq");
  OASNamedRequest *orders = OASRequestAt(import, @"Store/Tenant's orders.oasreq");
  NSString *text = [document text];

  XCTAssertEqualObjects(OASErrorsIn(document), @[], @"%@", text);
  OASAssertRereads(document);
  XCTAssertEqualObjects([[import baseURL] absoluteString], @"http://localhost:8080/api/v3");
  XCTAssertEqual([[import requests] count], 6u);
  XCTAssertNotNil(find, @"%@", text);
  XCTAssertEqualObjects([find valueForField:@"tags"], @[ @"Pets" ]);
  XCTAssertTrue([text containsString:@"/pet/{petId}:"], @"%@", text);
  XCTAssertTrue([text containsString:@"/store/order/{orderId}:"], @"%@", text);
  XCTAssertTrue([text containsString:@"description: Everything about your pets"], @"%@", text);
  XCTAssertTrue([text containsString:@"weight:"], @"%@", text);
  XCTAssertTrue([text containsString:@"\"404\":"], @"%@", text);
  XCTAssertNotNil(get, @"%@", text);
  XCTAssertEqualObjects([[document security] valueForKey:@"keys"], @[ @[ @"api_key" ] ], @"%@", text);
  XCTAssertNil([get security]);
  XCTAssertEqualObjects([[document operationWithId:@"inventory"] security], @[]);
  XCTAssertNotNil([document operationWithId:@"tenantsOrders"], @"%@", text);
  XCTAssertEqualObjects([[getFile file] values], @{ @"petId" : @"1" });
  XCTAssertEqualObjects([[getFile file] operationId], @"getPet");
  XCTAssertEqualObjects([[getFile file] serviceName], @"Petstore");
  XCTAssertEqualObjects(OASJSONOf([[[login file] bodyText] dataUsingEncoding:NSUTF8StringEncoding]),
                        (@{ @"username" : @"user1", @"password" : @"pw" }));
  XCTAssertEqualObjects([[orders file] values][@"X-Tenant"], @"acme");
  XCTAssertNil([[orders file] values][@"X-Secret"]);
  XCTAssertFalse([text containsString:@"special-key"]);
  XCTAssertFalse([text containsString:@"t0k"]);
  XCTAssertTrue([apiKey isKindOfClass:[OASAPIKeyCredential class]], @"%@", [import credentials]);
  XCTAssertEqualObjects([apiKey secretNamed:@"key"], @"special-key");
  XCTAssertEqual([[import credentials] count], 2u, @"%@", [import credentials]);
  XCTAssertNotNil([[orders file] requestIn:document error:NULL]);
}

- (void)testMissingVariableIsAnError
{
  NSError *error = nil;
  OASCollection *collection = [OASCollection collectionWithPostmanData:OASImportFixture(self, @"petstore.postman_collection.json") error:&error];

  XCTAssertNil([collection importAsService:@"Petstore" format:OASFormatYAML error:&error]);
  XCTAssertTrue([[error localizedDescription] containsString:@"host"], @"%@", error);
}

- (void)testInsomniaImport
{
  NSError *error = nil;
  OASCollection *collection = [OASCollection collectionWithData:OASImportFixture(self, @"users.insomnia.json") choice:@"Dev" error:&error];
  OASImport *import = [collection importAsService:@"Users" format:OASFormatYAML error:&error];
  NSString *text = [[import document] text];
  OASCredential *bearer;

  XCTAssertNotNil(collection, @"%@", error);
  XCTAssertNotNil(import, @"%@", error);
  XCTAssertEqualObjects(OASErrorsIn([import document]), @[], @"%@", text);
  XCTAssertEqualObjects([collection name], @"Users API");
  XCTAssertEqualObjects([[import baseURL] absoluteString], @"http://localhost:3000/v2");
  XCTAssertTrue([text containsString:@"/users/{userId}:"], @"%@", text);
  XCTAssertTrue([text containsString:@"admin:"], @"%@", text);
  XCTAssertEqualObjects([[OASRequestAt(import, @"Users/Get user.oasreq") file] values], (@{ @"userId" : @"7", @"fields" : @"name,email" }));
  bearer = [[[import credentials] allValues] firstObject];
  XCTAssertEqual([[import credentials] count], 1u);
  XCTAssertEqualObjects([bearer secretNamed:@"token"], @"dev-token");
}

- (void)testHARImport
{
  NSError *error = nil;
  OASCollection *collection = [OASCollection collectionWithData:OASImportFixture(self, @"recording.har") choice:nil error:&error];
  OASImport *import = [collection importAsService:@"Shop" format:OASFormatYAML error:&error];
  NSString *text = [[import document] text];
  OASCapturedRequest *first = [[collection requests] firstObject];

  XCTAssertNotNil(import, @"%@", error);
  XCTAssertEqual([[collection requests] count], 3u);
  XCTAssertEqualObjects([first headers], (@[ @[ @"cookie", @"sid=xyz; theme=dark" ], @[ @"x-client", @"web" ] ]));
  XCTAssertEqualObjects(OASErrorsIn([import document]), @[], @"%@", text);
  XCTAssertEqualObjects([[import baseURL] absoluteString], @"https://api.example.com");
  XCTAssertTrue([text containsString:@"/pets/{petId}:"], @"%@", text);
  XCTAssertTrue([text containsString:@"age:"], @"%@", text);
  XCTAssertTrue([text containsString:@"\"201\":"], @"%@", text);
  XCTAssertFalse([text containsString:@"app.js"], @"%@", text);
  XCTAssertFalse([text containsString:@"xyz"], @"%@", text);
  XCTAssertEqualObjects([[import requests] valueForKey:@"path"], (@[ @"GET  pets {petId}.oasreq", @"POST  pets.oasreq" ]));
  XCTAssertNotNil([[import document] operationWithId:@"getPetsPetId"], @"%@", text);
  XCTAssertTrue([text containsString:@"name: theme\n          in: cookie"], @"%@", text);
  XCTAssertEqualObjects([[[[import credentials] allValues] firstObject] secretNamed:@"key"], @"xyz");
}

- (void)testCurlImport
{
  NSError *error = nil;
  OASCollection *collection = [OASCollection collectionWithCurlCommand:
      @"curl -X POST 'https://api.example.com/v1/orders?dry=1' \\\n  -H 'Authorization: Bearer abc' \\\n"
      @"  -H \"Content-Type: application/json\" --data-raw '{\"item\": \"tea\", \"count\": 2}' --compressed -s"
                                                                  error:&error];
  OASCapturedRequest *request = [[collection requests] firstObject];
  OASImport *import = [collection importAsService:@"Orders" format:OASFormatYAML error:&error];
  NSString *text = [[import document] text];

  XCTAssertNotNil(collection, @"%@", error);
  XCTAssertEqualObjects([request method], @"POST");
  XCTAssertEqualObjects([request url], @"https://api.example.com/v1/orders");
  XCTAssertEqualObjects([request query], (@[ @[ @"dry", @"1" ] ]));
  XCTAssertEqualObjects([request body], @"{\"item\": \"tea\", \"count\": 2}");
  XCTAssertNotNil(import, @"%@", error);
  XCTAssertEqualObjects(OASErrorsIn([import document]), @[], @"%@", text);
  XCTAssertTrue([text containsString:@"scheme: bearer"], @"%@", text);
  XCTAssertFalse([text containsString:@"abc"], @"%@", text);
  XCTAssertEqualObjects([[[[import credentials] allValues] firstObject] secretNamed:@"token"], @"abc");

  collection = [OASCollection collectionWithCurlCommand:@"curl -u ada:secret https://api.example.com/me" error:&error];
  XCTAssertEqualObjects([[[collection requests] firstObject] method], @"GET");
  XCTAssertEqualObjects([[[[collection requests] firstObject] auth] type], @"basic");
  XCTAssertNil([OASCollection collectionWithCurlCommand:@"curl --frobnicate https://x.example.com" error:&error]);
  XCTAssertTrue([[error localizedDescription] containsString:@"--frobnicate"], @"%@", error);
  XCTAssertNil([OASCollection collectionWithCurlCommand:@"curl -d @body.json https://x.example.com" error:&error]);
  XCTAssertTrue([[error localizedDescription] containsString:@"body.json"], @"%@", error);
}

- (void)testCurlIntoADescription
{
  NSError *error = nil;
  OASDocument *document = OASFixtureDocument(self, @"petstore.yaml");
  OASCollection *collection = [OASCollection collectionWithCurlCommand:@"curl https://pets.example.com/v1/pets/42 -H 'X-API-Key: k1'" error:&error];
  OASImport *import = [collection importIntoDocument:document baseURL:[NSURL URLWithString:@"https://pets.example.com/v1"] service:@"Petstore" error:&error];
  OASNamedRequest *request = [[import requests] firstObject];

  XCTAssertNotNil(import, @"%@", error);
  XCTAssertEqual([import document], document);
  XCTAssertEqual([[import requests] count], 1u);
  XCTAssertEqualObjects([[request file] operationId], @"showPetById");
  XCTAssertEqualObjects([[request file] values], @{ @"petId" : @"42" });
  XCTAssertEqualObjects([[[import credentials] objectForKey:@"apiKey"] secretNamed:@"key"], @"k1", @"%@", [import credentials]);
  XCTAssertEqual([[document operations] count], 3u);
}

- (void)testPostmanExport
{
  OASImport *import = [self postmanImport];
  NSData *data = [[import document] postmanCollectionNamed:@"Petstore" baseURL:[import baseURL] requests:[import requests]];
  NSDictionary *collection = OASJSONOf(data);
  NSError *error = nil;
  OASCollection *reread = [OASCollection collectionWithPostmanData:data error:&error];
  NSString *text = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
  NSArray *names = [[collection objectForKey:@"item"] valueForKey:@"name"];

  XCTAssertNotNil(collection, @"%@", text);
  XCTAssertEqualObjects([collection valueForKeyPath:@"info.schema"], @"https://schema.getpostman.com/json/collection/v2.1.0/collection.json");
  XCTAssertEqualObjects(names, (@[ @"Pets", @"Store" ]), @"%@", text);
  XCTAssertFalse([text containsString:@"special-key"]);
  XCTAssertFalse([text containsString:@"t0k"]);
  XCTAssertTrue([text containsString:@"http://localhost:8080/api/v3"], @"%@", text);
  XCTAssertTrue([text containsString:@"/pet/:petId"], @"%@", text);
  XCTAssertNotNil(reread, @"%@", error);
  XCTAssertEqual([[reread requests] count], 6u);
  XCTAssertEqualObjects([[[reread requests] objectAtIndex:1] pathVariables], @{ @"petId" : @"1" }, @"%@", text);
  XCTAssertEqualObjects([[[reread requests] objectAtIndex:4] formFields], (@[ @[ @"username", @"user1" ], @[ @"password", @"pw" ] ]), @"%@", text);
}

- (void)testPostmanExportOfADescription
{
  OASDocument *document = OASFixtureDocument(self, @"petstore.yaml");
  NSData *data = [document postmanCollectionNamed:@"Petstore" baseURL:nil requests:@[]];
  NSString *text = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
  NSError *error = nil;
  OASCollection *reread = [OASCollection collectionWithPostmanData:data error:&error];

  XCTAssertNotNil(reread, @"%@", error);
  XCTAssertEqual([[reread requests] count], 3u, @"%@", text);
  XCTAssertTrue([text containsString:@"https://pets.example.com/v1"], @"%@", text);
  XCTAssertTrue([text containsString:@"X-API-Key"], @"%@", text);
}

@end
