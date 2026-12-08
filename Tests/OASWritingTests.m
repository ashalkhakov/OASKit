#import "OASTestSupport.h"

@interface OASWritingTests : XCTestCase
@end

@implementation OASWritingTests

- (void)testNothingChangedIsTheTextRead
{
  for (NSString *name in @[ @"petstore.yaml", @"petstore.json", @"anchors.yaml" ])
    XCTAssertEqualObjects([OASFixtureDocument(self, name) text], OASFixtureText(self, name), @"%@", name);
}

- (void)testAValueChangedIsItsLineOnly
{
  NSString *read = OASFixtureText(self, @"petstore.yaml");
  OASDocument *document = OASFixtureDocument(self, @"petstore.yaml");
  OASOperation *show = [document operationWithId:@"showPetById"];

  [show setValue:@"Show one pet" forField:@"summary"];
  XCTAssertEqualObjects(OASChangedLines(read, [document text]), @[ @"      summary: Show one pet  # by its id" ]);
  OASAssertRereads(document);

  [[document info] setValue:@"2.0" forField:@"version"];
  XCTAssertEqualObjects(OASChangedLines(read, [document text]),
                        (@[ @"  version: \"2.0\"   # read as a string", @"      summary: Show one pet  # by its id" ]));
}

- (void)testAJSONValueChangedIsItsLineOnly
{
  NSString *read = OASFixtureText(self, @"petstore.json");
  OASDocument *document = OASFixtureDocument(self, @"petstore.json");

  [[document operationWithId:@"listPets"] setValue:@"All the pets" forField:@"summary"];
  XCTAssertEqualObjects(OASChangedLines(read, [document text]), @[ @"        \"summary\": \"All the pets\"," ]);
  [[[[document schemaNamed:@"Pet"] properties] objectForKey:@"id"] setValue:@"int32" forField:@"format"];
  XCTAssertEqualObjects(OASChangedLines(read, [document text]),
                        (@[ @"        \"summary\": \"All the pets\",", @"          \"id\": { \"type\": \"integer\", \"format\": \"int32\" }," ]));
  OASAssertRereads(document);
}

- (void)testAFieldSetGoesWhereTheSpecificationPutsIt
{
  OASDocument *document = OASFixtureDocument(self, @"petstore.yaml");
  OASOperation *show = [document operationWithId:@"showPetById"];
  NSString *text;

  [show setValue:@"Finds a pet by its id.\nOr says it is not there." forField:@"descriptionText"];
  [show setValue:@YES forField:@"deprecated"];
  text = [document text];
  XCTAssertTrue([text rangeOfString:@"      summary: Show a pet  # by its id\n"
                                     "      description: |-\n"
                                     "        Finds a pet by its id.\n"
                                     "        Or says it is not there.\n"
                                     "      operationId: showPetById\n"].location != NSNotFound, @"%@", text);
  XCTAssertTrue([text rangeOfString:@"                $ref: '#/components/schemas/Pet'\n"
                                     "      deprecated: true\n"
                                     "    x-internal: true\n"].location != NSNotFound, @"%@", text);
  OASAssertRereads(document);
}

- (void)testCommentsStayWhereNothingChanged
{
  OASDocument *document = OASFixtureDocument(self, @"petstore.yaml");
  OASPathItem *orders = [document addPath:@"/orders"];
  OASOperation *get = [OASOperation newInDocument:document];
  OASResponse *ok = [OASResponse newInDocument:document];
  NSString *text;

  [ok setValue:@"The orders" forField:@"descriptionText"];
  [get setValue:@"listOrders" forField:@"operationId"];
  [get setValue:[OASMap mapWithObjects:@[ ok ] forKeys:@[ @"200" ]] forField:@"responses"];
  [orders setOperation:get forMethod:@"get"];
  text = [document text];
  for (NSString *comment in @[ @"# The pet store", @"  # Pets\n", @"  # One pet\n", @"# read as a string", @"# by its id" ])
    XCTAssertTrue([text rangeOfString:comment].location != NSNotFound, @"%@ lost:\n%@", comment, text);
  XCTAssertTrue([text rangeOfString:@"    x-internal: true\n"
                                     "  /orders:\n"
                                     "    get:\n"
                                     "      operationId: listOrders\n"
                                     "      responses:\n"
                                     "        \"200\":\n"
                                     "          description: The orders\n"
                                     "components:\n"].location != NSNotFound, @"%@", text);
  OASAssertRereads(document);
}

- (void)testRemovingAPathTakesItsLines
{
  NSString *read = OASFixtureText(self, @"petstore.yaml");
  OASDocument *document = OASFixtureDocument(self, @"petstore.yaml");
  NSString *text;
  NSRange from = [read rangeOfString:@"  # One pet\n"], to = [read rangeOfString:@"components:\n"];

  [document removePath:@"/pets/{petId}"];
  text = [document text];
  XCTAssertEqualObjects(text, [read stringByReplacingCharactersInRange:NSMakeRange(from.location, to.location - from.location)
                                                            withString:@""]);
  OASAssertRereads(document);
}

- (void)testRenamingASchemaRenamesItsReferences
{
  OASDocument *document = OASFixtureDocument(self, @"petstore.yaml");
  NSString *text;

  XCTAssertTrue([document renameComponent:@"Pet" kind:@"schemas" to:@"Animal"]);
  XCTAssertFalse([document renameComponent:@"Pets" kind:@"schemas" to:@"NewPet"]);
  text = [document text];
  XCTAssertEqual([[text componentsSeparatedByString:@"'#/components/schemas/Animal'"] count] - 1, 3u, @"%@", text);
  XCTAssertTrue([text rangeOfString:@"  schemas:\n    Animal:\n      type: object\n      required: [id, name]\n"].location != NSNotFound, @"%@", text);
  XCTAssertEqual([document resolve:[[document schemaNamed:@"Pets"] items]], [document schemaNamed:@"Animal"]);
  OASAssertRereads(document);
}

- (void)testFlowCollectionsStayFlow
{
  OASDocument *document = OASFixtureDocument(self, @"petstore.yaml");
  OASSchema *pet = [document schemaNamed:@"Pet"];

  [pet setValue:@[ @"id", @"name", @"tag" ] forField:@"requiredProperties"];
  XCTAssertTrue([[document text] rangeOfString:@"      required: [id, name, tag]\n"].location != NSNotFound, @"%@", [document text]);
  OASAssertRereads(document);
}

- (void)testValuesThatNeedQuotes
{
  OASDocument *document = [OASDocument documentWithTitle:@"Quotes" version:@"1.0" format:OASFormatYAML];
  OASExample *example = (OASExample *)[document addComponent:@"tricky" kind:@"examples"];
  OASMap *value = [OASMap mapWithObjects:@[ @"yes: no", @"#hash", @"true", @"", @" padded", @[], [NSNull null], @YES, @3, @"été" ]
                                 forKeys:@[ @"a", @"b", @"c", @"d", @"e", @"f", @"g", @"h", @"i", @"j" ]];

  [example setValue:value forField:@"value"];
  XCTAssertEqualObjects([document text],
                        @"openapi: 3.1.0\n"
                         "info:\n"
                         "  title: Quotes\n"
                         "  version: \"1.0\"\n"
                         "paths: {}\n"
                         "components:\n"
                         "  examples:\n"
                         "    tricky:\n"
                         "      value:\n"
                         "        a: \"yes: no\"\n"
                         "        b: \"#hash\"\n"
                         "        c: \"true\"\n"
                         "        d: \"\"\n"
                         "        e: \" padded\"\n"
                         "        f: []\n"
                         "        g: null\n"
                         "        h: true\n"
                         "        i: 3\n"
                         "        j: été\n");
  OASAssertRereads(document);
  XCTAssertEqualObjects([(OASExample *)[document objectForReference:@"#/components/examples/tricky"] value], value);
}

- (void)testANewJSONDocument
{
  OASDocument *document = [OASDocument documentWithTitle:@"New" version:@"1" format:OASFormatJSON];
  OASPathItem *item = [document addPath:@"/things"];
  OASOperation *get = [OASOperation newInDocument:document];

  [get setValue:@"listThings" forField:@"operationId"];
  [get setValue:@[ @"a", @"b" ] forField:@"tags"];
  [item setOperation:get forMethod:@"get"];
  XCTAssertEqualObjects([document text],
                        @"{\n"
                         "  \"openapi\": \"3.1.0\",\n"
                         "  \"info\": {\n"
                         "    \"title\": \"New\",\n"
                         "    \"version\": \"1\"\n"
                         "  },\n"
                         "  \"paths\": {\n"
                         "    \"/things\": {\n"
                         "      \"get\": {\n"
                         "        \"tags\": [\n"
                         "          \"a\",\n"
                         "          \"b\"\n"
                         "        ],\n"
                         "        \"operationId\": \"listThings\"\n"
                         "      }\n"
                         "    }\n"
                         "  }\n"
                         "}\n");
  OASAssertRereads(document);
}

- (void)testAnAliasChangedBecomesItsOwn
{
  NSString *read = OASFixtureText(self, @"anchors.yaml");
  OASDocument *document = OASFixtureDocument(self, @"anchors.yaml");
  OASResponse *ok = [[[[document pathItemForPath:@"/b"] getOperation] responses] objectForKey:@"200"];
  NSString *text;

  [ok setValue:@"Fine" forField:@"descriptionText"];
  text = [document text];
  XCTAssertTrue([text hasPrefix:[read substringToIndex:[read rangeOfString:@"  /b:"].location]], @"%@", text);
  XCTAssertTrue([text rangeOfString:@"      responses:\n        '200':\n          description: Fine\nx-notes: >\n"].location != NSNotFound, @"%@", text);
  OASAssertRereads(document);
}

- (void)testTextAfterCharactersOutsideTheBasicPlane
{
  NSString *read = OASFixtureText(self, @"anchors.yaml");
  OASDocument *document = OASFixtureDocument(self, @"anchors.yaml");

  [[document info] setValue:@"3" forField:@"version"];
  XCTAssertEqualObjects([document text], [read stringByReplacingOccurrencesOfString:@"version: '2'" withString:@"version: '3'"]);
}

- (void)testBooleanSchemas
{
  OASDocument *document = OASFixtureDocument(self, @"petstore.yaml");
  OASSchema *closed = [[[document schemaNamed:@"NewPet"] allOf] lastObject];

  [[closed additionalProperties] setBooleanSchema:@YES];
  XCTAssertTrue([[document text] rangeOfString:@"          additionalProperties: true\n"].location != NSNotFound, @"%@", [document text]);
  OASAssertRereads(document);
}

@end
