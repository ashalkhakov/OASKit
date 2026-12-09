#import "OASTestSupport.h"
#import "OASFakeService.h"
#import "Store.h"

@interface OASGeneratorTests : XCTestCase
@end

/* The target of a generated client's target-action call. */
@interface OASTreeReceiver : NSObject
@property (nonatomic, strong) XCTestExpectation *done;
@property (nonatomic, strong) STTree *tree;
@property (nonatomic, strong) NSError *error;
@property (nonatomic) BOOL onMainThread;
@end

@implementation OASTreeReceiver
- (void)treeDidLoad:(STTree *)tree error:(NSError *)error
{
  _tree = tree;
  _error = error;
  _onMainThread = [NSThread isMainThread];
  [_done fulfill];
}
@end

static OASDocument *Described(NSString *text)
{
  NSError *error = nil;
  OASDocument *document = [OASDocument documentWithText:text format:OASFormatYAML error:&error];

  NSCAssert(document != nil, @"%@", error);
  return document;
}

static NSString *Paths(NSString *paths, NSString *components)
{
  return [NSString stringWithFormat:@"openapi: 3.1.0\ninfo: {title: T, version: '1'}\npaths:\n%@components:\n  schemas:\n%@", paths,
                   components ?: @"    None: {type: string}\n"];
}

static NSString *Messages(OASGenerator *generator)
{
  return [[[generator problems] valueForKey:@"message"] componentsJoinedByString:@"\n"];
}

/* A store client whose transport answers from the block. */
static STStoreClient *Store(OASFakeTransport *transport)
{
  OASService *service = [STStoreClient serviceWithBaseURL:[NSURL URLWithString:@"https://store.example.com/v2"]];
  OASAPIKeyCredential *key = [[OASAPIKeyCredential alloc] initWithName:@"key"];
  OASBearerCredential *bearer = [[OASBearerCredential alloc] initWithName:@"bearer"];

  [key setSecret:@"k" named:@"key"];
  [bearer setSecret:@"t" named:@"token"];
  [service setCredential:key forScheme:@"apiKey"];
  [service setCredential:bearer forScheme:@"bearer"];
  [service setTransport:transport];
  return [[STStoreClient alloc] initWithService:service];
}

static NSDictionary *PetJSON(void)
{
  return @{ @"id" : @7, @"name" : @"Rex", @"tag" : [NSNull null], @"born" : @"2020-02-29T12:30:15.250+02:00",
            @"photo" : @"AQID", @"tags" : @[ @"good", @"old" ], @"attributes" : @{ @"colour" : @"brown" },
            @"owner" : @{ @"name" : @"Ann", @"since" : @"2021-01-01T00:00:00Z" }, @"status" : @"sold",
            @"description" : @"A dog" };
}

@implementation OASGeneratorTests

- (void)testTypeNames
{
  XCTAssertEqualObjects([OASGenerator typeNameOf:@"pet-store"], @"PetStore");
  XCTAssertEqualObjects([OASGenerator typeNameOf:@"order_item v2"], @"OrderItemV2");
  XCTAssertEqualObjects([OASGenerator typeNameOf:@"2fa"], @"N2fa");
  XCTAssertEqualObjects([[OASGenerator alloc] initWithDocument:Described(Paths(@"  {}\n", nil)) name:@"pet-store" prefix:@"PS"].clientClassName,
                        @"PSPetStoreClient");
}

- (void)testModelReadsJSON
{
  NSError *error = nil;
  STPet *pet = [STPet fromJSON:PetJSON() error:&error];

  XCTAssertNotNil(pet, @"%@", error);
  XCTAssertEqualObjects([pet identifier], @7);
  XCTAssertEqualObjects([pet name], @"Rex");
  XCTAssertNil([pet tag]);
  XCTAssertEqualWithAccuracy([[pet born] timeIntervalSince1970], 1582972215.25, 0.001);
  XCTAssertEqualObjects([pet photo], ([NSData dataWithBytes:"\1\2\3" length:3]));
  XCTAssertEqualObjects([pet tags], (@[ @"good", @"old" ]));
  XCTAssertEqualObjects([pet attributes], (@{ @"colour" : @"brown" }));
  XCTAssertEqualObjects([[pet owner] name], @"Ann");
  XCTAssertEqualWithAccuracy([[[pet owner] since] timeIntervalSince1970], 1609459200, 0.001);
  XCTAssertEqualObjects([pet descriptionText], @"A dog");
}

- (void)testModelWritesJSON
{
  STPet *pet = [STPet fromJSON:PetJSON() error:NULL];
  NSDictionary *json = [pet JSONObject];

  XCTAssertEqualObjects([json objectForKey:@"born"], @"2020-02-29T10:30:15.250Z");
  XCTAssertEqualObjects([json objectForKey:@"photo"], @"AQID");
  XCTAssertEqualObjects([json objectForKey:@"owner"], (@{ @"name" : @"Ann", @"since" : @"2021-01-01T00:00:00.000Z" }));
  XCTAssertNil([json objectForKey:@"tag"]);
  XCTAssertEqualObjects([STPet fromJSON:json error:NULL], pet);
  XCTAssertTrue([NSJSONSerialization isValidJSONObject:json]);
}

- (void)testModelSaysWhatIsWrong
{
  NSError *error = nil;
  NSMutableDictionary *json = [PetJSON() mutableCopy];

  [json removeObjectForKey:@"name"];
  XCTAssertNil([STPet fromJSON:json error:&error]);
  XCTAssertEqualObjects([error localizedDescription], @"STPet.name is missing");

  json = [PetJSON() mutableCopy];
  [json setObject:@[ @"good", @3 ] forKey:@"tags"];
  XCTAssertNil([STPet fromJSON:json error:&error]);
  XCTAssertTrue([[error localizedDescription] hasPrefix:@"STPet.tags[1] should be a string, not "], @"%@", error);
}

- (void)testModelCopies
{
  STPet *pet = [[STPet alloc] init];
  STPet *copy;

  [pet setName:@"Unnamed yet"];
  copy = [pet copy];
  XCTAssertEqualObjects([copy name], @"Unnamed yet");
  XCTAssertNil([copy identifier]);
}

- (void)testSubclassAndRecursion
{
  NSMutableDictionary *json = [PetJSON() mutableCopy];
  STCat *cat;
  STTree *tree;
  NSError *error = nil;

  [json setObject:@YES forKey:@"indoor"];
  [json setObject:@9 forKey:@"lives"];
  cat = [STCat fromJSON:json error:&error];
  XCTAssertTrue([cat isKindOfClass:[STCat class]], @"%@", error);
  XCTAssertEqualObjects([cat name], @"Rex");
  XCTAssertEqualObjects([cat indoor], @YES);
  XCTAssertEqualObjects([[cat JSONObject] objectForKey:@"lives"], @9);
  XCTAssertEqualObjects([[cat copy] lives], @9);

  tree = [STTree fromJSON:@{ @"name" : @"root", @"motto" : @"grow",
                             @"children" : @[ @{ @"name" : @"leaf", @"children" : @[] } ] } error:&error];
  XCTAssertNotNil(tree, @"%@", error);
  XCTAssertEqualObjects([[tree children][0] name], @"leaf");
  XCTAssertEqualObjects([tree additionalProperties], (@{ @"motto" : @"grow" }));
  XCTAssertEqualObjects([[tree JSONObject] objectForKey:@"motto"], @"grow");
}

- (void)testServersAndSchemes
{
  NSDictionary<NSString *, OASAuthScheme *> *schemes = [STStoreClient authSchemes];
  OASAuthScheme *key = schemes[@"apiKey"], *bearer = schemes[@"bearer"], *oauth = schemes[@"oauth"];

  XCTAssertEqualObjects([STStoreClient serverURLs], (@[ [NSURL URLWithString:@"https://eu.store.example.com/v2"] ]));
  XCTAssertEqual([key type], OASAuthSchemeAPIKey);
  XCTAssertEqualObjects([key name], @"X-API-Key");
  XCTAssertEqualObjects([bearer scheme], @"bearer");
  XCTAssertEqualObjects([[[oauth flows][OASFlowClientCredentials] tokenURL] absoluteString], @"https://store.example.com/token");
  XCTAssertEqualObjects([[[STStoreClient alloc] initWithBaseURL:nil].service baseURL], [STStoreClient serverURLs][0]);
}

- (void)testListSendsParametersAndReadsModels
{
  OASFakeTransport *transport = [[OASFakeTransport alloc] initWithAnswer:^OASFakeAnswer *(NSURLRequest *request, NSUInteger index) {
    return [OASFakeAnswer status:200 JSON:@[ PetJSON() ]];
  }];
  STListPetsFilter *filter = [[STListPetsFilter alloc] init];
  NSError *error = nil;
  NSArray *pets;
  NSURLRequest *sent;

  [filter setStatus:@"sold"];
  pets = [Store(transport) listPetsWithLimit:@10 tags:@[ @"a", @"b" ] xRequestId:@"r1" session:@"s1" filter:filter error:&error];
  XCTAssertEqual([pets count], 1u, @"%@", error);
  XCTAssertEqualObjects([pets[0] name], @"Rex");
  sent = [transport requests][0];
  XCTAssertEqualObjects([[sent URL] absoluteString],
                        @"https://store.example.com/v2/pets?limit=10&tags=a&tags=b&filter=%7B%22status%22%3A%22sold%22%7D");
  XCTAssertEqualObjects([sent valueForHTTPHeaderField:@"X-Request-Id"], @"r1");
  XCTAssertEqualObjects([sent valueForHTTPHeaderField:@"Cookie"], @"session=s1");
  XCTAssertEqualObjects([sent valueForHTTPHeaderField:@"X-API-Key"], @"k");
}

- (void)testCreateSendsJSONAndReadsTheAnswer
{
  OASFakeTransport *transport = [[OASFakeTransport alloc] initWithAnswer:^OASFakeAnswer *(NSURLRequest *request, NSUInteger index) {
    return [OASFakeAnswer status:201 JSON:[NSJSONSerialization JSONObjectWithData:[request HTTPBody] options:0 error:NULL]];
  }];
  STPet *pet = [[STPet alloc] init];
  STPet *made;
  NSError *error = nil;

  [pet setIdentifier:@1];
  [pet setName:@"Tom"];
  [pet setBorn:[NSDate dateWithTimeIntervalSince1970:0]];
  made = [Store(transport) createPetWithBody:pet error:&error];
  XCTAssertEqualObjects(made, pet, @"%@", error);
  XCTAssertEqualObjects([[transport requests][0] HTTPMethod], @"POST");
  XCTAssertEqualObjects([[transport requests][0] valueForHTTPHeaderField:@"Content-Type"], @"application/json");
  XCTAssertEqualObjects([[NSJSONSerialization JSONObjectWithData:[[transport requests][0] HTTPBody] options:0 error:NULL] objectForKey:@"born"],
                        @"1970-01-01T00:00:00.000Z");
}

- (void)testSecurityPerOperation
{
  OASFakeTransport *transport = [[OASFakeTransport alloc] initWithAnswer:^OASFakeAnswer *(NSURLRequest *request, NSUInteger index) {
    return index == 0 ? [OASFakeAnswer status:200 JSON:PetJSON()] : [OASFakeAnswer status:204 JSON:nil];
  }];
  STStoreClient *store = Store(transport);
  OASHTTPResponse *gone;
  NSError *error = nil;

  XCTAssertTrue([[store getPetWithPetId:@7 error:&error] isKindOfClass:[STCat class]], @"%@", error);
  XCTAssertEqualObjects([[[transport requests][0] URL] path], @"/v2/pets/7");
  XCTAssertEqualObjects([[transport requests][0] valueForHTTPHeaderField:@"Authorization"], @"Bearer t");
  XCTAssertNil([[transport requests][0] valueForHTTPHeaderField:@"X-API-Key"]);

  gone = [store deletePetWithPetId:@7 error:&error];
  XCTAssertEqual([gone status], 204, @"%@", error);
  XCTAssertNil([[transport requests][1] valueForHTTPHeaderField:@"X-API-Key"]);
  XCTAssertNil([[transport requests][1] valueForHTTPHeaderField:@"Authorization"]);
}

- (void)testFormMultipartAndBinary
{
  OASFakeTransport *transport = [[OASFakeTransport alloc] initWithAnswer:^OASFakeAnswer *(NSURLRequest *request, NSUInteger index) {
    return [OASFakeAnswer status:200 headers:@{ @"Content-Type" : index == 0 ? @"text/plain" : @"image/png" }
                            body:[index == 0 ? @"Hello" : @"PNG" dataUsingEncoding:NSUTF8StringEncoding]];
  }];
  STStoreClient *store = Store(transport);
  STLogInBody *login = [[STLogInBody alloc] init];
  STUploadPhotoBody *upload = [[STUploadPhotoBody alloc] init];
  NSString *multipart;
  NSError *error = nil;

  [login setUser:@"ann"];
  [login setPassword:@"p w"];
  XCTAssertEqualObjects([store logInWithBody:login error:&error], [@"Hello" dataUsingEncoding:NSUTF8StringEncoding], @"%@", error);
  XCTAssertEqualObjects(OASFakeFormFields([transport requests][0]), (@{ @"user" : @"ann", @"password" : @"p w" }));

  [upload setFile:[@"bytes" dataUsingEncoding:NSUTF8StringEncoding]];
  [upload setNote:@"front"];
  XCTAssertEqualObjects([store uploadPhotoWithPetId:@7 body:upload error:&error], [@"PNG" dataUsingEncoding:NSUTF8StringEncoding], @"%@", error);
  XCTAssertTrue([[[transport requests][1] valueForHTTPHeaderField:@"Content-Type"] hasPrefix:@"multipart/form-data; boundary="]);
  multipart = [[NSString alloc] initWithData:[[transport requests][1] HTTPBody] encoding:NSUTF8StringEncoding];
  XCTAssertTrue([multipart rangeOfString:@"name=\"note\"\r\n\r\nfront\r\n"].location != NSNotFound, @"%@", multipart);
  XCTAssertTrue([multipart rangeOfString:@"bytes"].location != NSNotFound, @"%@", multipart);
}

- (void)testMapsAndErrors
{
  OASFakeTransport *transport = [[OASFakeTransport alloc] initWithAnswer:^OASFakeAnswer *(NSURLRequest *request, NSUInteger index) {
    return index == 0 ? [OASFakeAnswer status:200 JSON:@{ @"sold" : @3, @"available" : @4 }]
                      : index == 1 ? [OASFakeAnswer status:200 JSON:@{ @"sold" : @"many" }]
                                   : [OASFakeAnswer status:404 JSON:@{ @"title" : @"No inventory" }];
  }];
  STStoreClient *store = Store(transport);
  NSError *error = nil;

  XCTAssertEqualObjects([store getInventoryWithError:&error], (@{ @"sold" : @3, @"available" : @4 }), @"%@", error);
  XCTAssertNil([store getInventoryWithError:&error]);
  XCTAssertTrue([[error localizedDescription] hasPrefix:@"the response.sold should be a number, not "], @"%@", error);
  XCTAssertNil([store getInventoryWithError:&error]);
  XCTAssertEqualObjects([error domain], OASRuntimeErrorDomain);
  XCTAssertEqual([error code], OASRuntimeErrorStatus);
}

- (void)testCompletion
{
  OASFakeTransport *transport = [[OASFakeTransport alloc] initWithAnswer:^OASFakeAnswer *(NSURLRequest *request, NSUInteger index) {
    return [OASFakeAnswer status:200 JSON:@{ @"name" : @"root" }];
  }];
  XCTestExpectation *done = [self expectationWithDescription:@"done"];
  __block STTree *tree = nil;

  [Store(transport) getTreeWithCompletion:^(STTree *result, OASHTTPResponse *response, NSError *error) {
    tree = result;
    [done fulfill];
  }];
  [self waitForExpectationsWithTimeout:10 handler:nil];
  XCTAssertEqualObjects([tree name], @"root");
}

- (void)testTargetAction
{
  OASFakeTransport *transport = [[OASFakeTransport alloc] initWithAnswer:^OASFakeAnswer *(NSURLRequest *request, NSUInteger index) {
    return index == 0 ? [OASFakeAnswer status:200 JSON:@{ @"name" : @"root" }] : [OASFakeAnswer status:404 JSON:@{ @"title" : @"No tree" }];
  }];
  STStoreClient *store = Store(transport);
  OASTreeReceiver *receiver = [[OASTreeReceiver alloc] init];

  [receiver setDone:[self expectationWithDescription:@"the tree"]];
  [store getTreeWithTarget:receiver action:@selector(treeDidLoad:error:)];
  [self waitForExpectationsWithTimeout:10 handler:nil];
  XCTAssertEqualObjects([[receiver tree] name], @"root");
  XCTAssertNil([receiver error]);
  XCTAssertTrue([receiver onMainThread]);

  [receiver setDone:[self expectationWithDescription:@"no tree"]];
  [store getTreeWithTarget:receiver action:@selector(treeDidLoad:error:)];
  [self waitForExpectationsWithTimeout:10 handler:nil];
  XCTAssertNil([receiver tree]);
  XCTAssertEqual([[receiver error] code], OASRuntimeErrorStatus);
  XCTAssertTrue([receiver onMainThread]);
}

- (void)testWhatCannotBeGeneratedIsAProblem
{
  OASGenerator *generator;

  generator = [[OASGenerator alloc] initWithDocument:Described(Paths(
    @"  /a:\n    post:\n      operationId: send\n      requestBody:\n        content:\n          multipart/form-data:\n"
    @"            schema: {type: object, properties: {f: {type: string}}}\n            encoding:\n              f: {contentType: text/csv}\n"
    @"      responses: {'200': {description: ok}}\n", nil)) name:@"T" prefix:@""];
  XCTAssertFalse([generator generate]);
  XCTAssertNil([generator header]);
  XCTAssertTrue([Messages(generator) rangeOfString:@"per-part encoding"].location != NSNotFound, @"%@", Messages(generator));

  generator = [[OASGenerator alloc] initWithDocument:Described(Paths(
    @"  /a:\n    get:\n      responses:\n        '200':\n          description: ok\n          content:\n"
    @"            application/json: {schema: {$ref: 'other.yaml#/Pet'}}\n", nil)) name:@"T" prefix:@""];
  XCTAssertFalse([generator generate]);
  XCTAssertTrue([Messages(generator) rangeOfString:@"in another file"].location != NSNotFound, @"%@", Messages(generator));

  generator = [[OASGenerator alloc] initWithDocument:Described(Paths(
    @"  /a:\n    get:\n      operationId: same\n      responses: {'204': {description: ok}}\n"
    @"  /b:\n    get:\n      operationId: Same\n      responses: {'204': {description: ok}}\n", nil)) name:@"T" prefix:@""];
  XCTAssertFalse([generator generate]);
  XCTAssertTrue([Messages(generator) rangeOfString:@"makes no method name of its own"].location != NSNotFound, @"%@", Messages(generator));

  generator = [[OASGenerator alloc] initWithDocument:Described(Paths(@"  {}\n",
    @"    A: {allOf: [{$ref: '#/components/schemas/B'}, {properties: {a: {type: string}}}]}\n"
    @"    B: {allOf: [{$ref: '#/components/schemas/A'}, {properties: {b: {type: string}}}]}\n")) name:@"T" prefix:@""];
  XCTAssertFalse([generator generate]);
  XCTAssertTrue([Messages(generator) rangeOfString:@"in a circle"].location != NSNotFound, @"%@", Messages(generator));

  generator = [[OASGenerator alloc] initWithDocument:Described(Paths(@"  {}\n", @"    L: {$ref: '#/components/schemas/L'}\n")) name:@"T" prefix:@""];
  XCTAssertFalse([generator generate]);
  XCTAssertTrue([Messages(generator) rangeOfString:@"refers to itself"].location != NSNotFound, @"%@", Messages(generator));
}

- (void)testProblemsSayWhere
{
  OASGenerator *generator = [[OASGenerator alloc] initWithDocument:Described(Paths(
    @"  /a:\n    get:\n      parameters:\n        - {name: q, in: query, content: {text/csv: {schema: {type: string}}}}\n"
    @"      responses: {'204': {description: ok}}\n", nil)) name:@"T" prefix:@""];

  XCTAssertFalse([generator generate]);
  XCTAssertEqual([[generator problems] count], 1u);
  XCTAssertEqual([[generator problems][0] line], 7u, @"%@", [generator problems]);
}

@end
