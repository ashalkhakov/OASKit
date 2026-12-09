#import "OASTestSupport.h"

@interface OASReadingTests : XCTestCase
@end

@implementation OASReadingTests

- (void)testYAMLIntoObjects
{
  OASDocument *document = OASFixtureDocument(self, @"petstore.yaml");
  OASOperation *list = [document operationWithId:@"listPets"];
  OASParameter *limit = [[list parameters] firstObject];

  XCTAssertEqual([[document readingProblems] count], 0u, @"%@", [document readingProblems]);
  XCTAssertEqual([document format], OASFormatYAML);
  XCTAssertEqualObjects([document openapi], @"3.1.0");
  XCTAssertFalse([document isVersion30]);
  XCTAssertEqualObjects([[document info] title], @"Pet Store");
  XCTAssertEqualObjects([[document info] version], @"1.0.0");
  XCTAssertEqualObjects([[document info] descriptionText], @"Pets, and the people\nwho keep them.\n");
  XCTAssertEqualObjects([[[document info] license] identifier], @"MIT");
  XCTAssertEqual([[document servers] count], 2u);
  XCTAssertEqualObjects([[document paths] keys], (@[ @"/pets", @"/pets/{petId}" ]));

  XCTAssertEqualObjects([list method], @"get");
  XCTAssertEqualObjects([list path], @"/pets");
  XCTAssertEqualObjects([list tags], @[ @"pets" ]);
  XCTAssertEqualObjects([limit name], @"limit");
  XCTAssertEqualObjects([limit location], @"query");
  XCTAssertEqualObjects([limit required], @NO);
  XCTAssertEqualObjects([[limit schema] maximum], @100);
  XCTAssertEqualObjects([[list responses] keys], (@[ @"200", @"default" ]));
  XCTAssertEqualObjects([[[list responses] objectForKey:@"default"] ref], @"#/components/responses/Error");
  XCTAssertEqualObjects([[[[[list responses] objectForKey:@"200"] headers] objectForKey:@"x-next"] descriptionText], @"The next page");

  XCTAssertEqualObjects([[document operations] valueForKey:@"operationId"], (@[ @"listPets", @"createPet", @"showPetById" ]));
  XCTAssertEqualObjects([[document schemaNamed:@"Pet"] requiredProperties], (@[ @"id", @"name" ]));
  XCTAssertEqualObjects([[[document schemaNamed:@"Pet"] properties] keys], (@[ @"id", @"name", @"tag" ]));
  XCTAssertEqualObjects([[[[document schemaNamed:@"Pet"] properties] objectForKey:@"tag"] type], (@[ @"string", @"null" ]));
  XCTAssertEqualObjects([[[[document schemaNamed:@"NewPet"] allOf] lastObject] additionalProperties].booleanSchema, @NO);
  XCTAssertEqualObjects([[[[[document components] securitySchemes] objectForKey:@"oauth"] flows] clientCredentials].tokenUrl,
                        @"https://pets.example.com/token");
}

- (void)testJSONIntoObjects
{
  OASDocument *document = OASFixtureDocument(self, @"petstore.json");
  OASOperation *show = [document operationWithId:@"showPetById"];

  XCTAssertEqual([[document readingProblems] count], 0u, @"%@", [document readingProblems]);
  XCTAssertEqual([document format], OASFormatJSON);
  XCTAssertTrue([document isVersion30]);
  XCTAssertEqualObjects([[[show responses] objectForKey:@"200"] descriptionText], @"The pet é\U0001F436");
  XCTAssertEqualObjects([[[[document schemaNamed:@"Pet"] properties] objectForKey:@"name"] allowsNull], @NO);
}

- (void)testDataChoosesTheFormat
{
  NSData *json = [OASFixtureText(self, @"petstore.json") dataUsingEncoding:NSUTF8StringEncoding];
  NSData *yaml = [OASFixtureText(self, @"petstore.yaml") dataUsingEncoding:NSUTF8StringEncoding];

  XCTAssertEqual([[OASDocument documentWithData:json error:NULL] format], OASFormatJSON);
  XCTAssertEqual([[OASDocument documentWithData:yaml error:NULL] format], OASFormatYAML);
}

- (void)testReferences
{
  OASDocument *document = OASFixtureDocument(self, @"petstore.yaml");
  OASSchema *pet = [document schemaNamed:@"Pet"];
  OASSchema *items = [[document schemaNamed:@"Pets"] items];
  OASResponse *error = [[[document operationWithId:@"listPets"] responses] objectForKey:@"default"];

  XCTAssertEqual([document objectForReference:@"#/components/schemas/Pet"], pet);
  XCTAssertEqual([document resolve:items], pet);
  XCTAssertEqualObjects([[document resolve:error] descriptionText], @"Something went wrong");
  XCTAssertEqual([document objectForReference:@"#/paths/~1pets~1{petId}/get"], [document operationWithId:@"showPetById"]);
  XCTAssertEqual([document objectForReference:@"#/paths/~1pets/get/parameters/0"],
                 [[[document operationWithId:@"listPets"] parameters] firstObject]);
  XCTAssertNil([document objectForReference:@"#/components/schemas/Nothing"]);
  XCTAssertNil([document objectForReference:@"other.yaml#/components/schemas/Pet"]);
  XCTAssertEqual([[document objectsReferringTo:@"#/components/schemas/Pet"] count], 3u);
}

- (void)testPointers
{
  OASDocument *document = OASFixtureDocument(self, @"petstore.yaml");

  XCTAssertEqualObjects([[document operationWithId:@"showPetById"] pointer], @"#/paths/~1pets~1{petId}/get");
  XCTAssertEqualObjects([[document schemaNamed:@"Pet"] pointer], @"#/components/schemas/Pet");
  XCTAssertEqualObjects([[[document servers] lastObject] pointer], @"#/servers/1");
}

- (void)testWhereObjectsWereRead
{
  OASDocument *document = OASFixtureDocument(self, @"petstore.yaml");
  OASOperation *show = [document operationWithId:@"showPetById"];

  XCTAssertEqual([show line], 70u);
  XCTAssertEqual([show column], 7u);
  XCTAssertEqual([[document schemaNamed:@"Pet"] line], 83u);
}

- (void)testAliasesRead
{
  OASDocument *document = OASFixtureDocument(self, @"anchors.yaml");
  OASOperation *b = [[document pathItemForPath:@"/b"] getOperation];

  XCTAssertEqual([[document readingProblems] count], 0u, @"%@", [document readingProblems]);
  XCTAssertEqualObjects([[[b responses] objectForKey:@"200"] descriptionText], @"OK \U0001F436 fine");
  XCTAssertEqualObjects([[document info] version], @"2");
}

- (void)testSyntaxErrorsSayWhere
{
  NSError *error = nil;

  XCTAssertNil([OASDocument documentWithText:@"openapi: 3.1.0\ninfo:\n  title: [unclosed\n" format:OASFormatYAML error:&error]);
  XCTAssertTrue([[error localizedDescription] hasPrefix:@"4:1: error:"], @"%@", [error localizedDescription]);
  XCTAssertNil([OASDocument documentWithText:@"{\n  \"openapi\": \"3.1.0\",\n  \"info\": }" format:OASFormatJSON error:&error]);
  XCTAssertTrue([[error localizedDescription] hasPrefix:@"3:11: error:"], @"%@", [error localizedDescription]);
  XCTAssertNil([OASDocument documentWithText:@"{\"a\": 1, \"a\": 2}" format:OASFormatJSON error:&error]);
  XCTAssertNil([OASDocument documentWithText:@"" format:OASFormatYAML error:&error]);
  XCTAssertNil([OASDocument documentWithText:@"a: 1\n---\nb: 2\n" format:OASFormatYAML error:&error]);
}

- (void)testFieldsOfTheWrongTypeAreProblemsAndKept
{
  NSString *text = @"openapi: 3.1.0\ninfo:\n  title: [not, a, string]\n  version: '1'\npaths: {}\n";
  OASDocument *document = [OASDocument documentWithText:text format:OASFormatYAML error:NULL];
  OASProblem *problem = [[document readingProblems] firstObject];

  XCTAssertEqual([[document readingProblems] count], 1u);
  XCTAssertEqual([problem line], 3u);
  XCTAssertEqual([problem column], 10u);
  XCTAssertNil([[document info] title]);
  [[document info] setValue:@"2" forField:@"version"];
  XCTAssertEqualObjects([document text], @"openapi: 3.1.0\ninfo:\n  title: [not, a, string]\n  version: '2'\npaths: {}\n");
}

@end
