#import "OASTestSupport.h"

@interface OASValidatorTests : XCTestCase
@end

@implementation OASValidatorTests

- (NSArray *)messagesOf:(NSString *)text
{
  OASDocument *document = [OASDocument documentWithText:text format:OASFormatYAML error:NULL];

  return [[OASValidator problemsInDocument:document] valueForKey:@"description"];
}

- (void)testTheFixturesAreRight
{
  for (NSString *name in @[ @"petstore.yaml", @"petstore.json", @"anchors.yaml" ])
    XCTAssertEqualObjects([OASValidator problemsInDocument:OASFixtureDocument(self, name)], @[], @"%@", name);
}

- (void)testWhatTheSpecificationRequires
{
  XCTAssertEqualObjects([self messagesOf:@"info:\n  title: T\n"],
                        (@[ @"1:1: error: the description needs 'openapi', the version of the specification it follows",
                            @"2:3: error: info needs a version" ]));
  XCTAssertEqualObjects([self messagesOf:@"openapi: 3.0.3\ninfo: {title: T, version: '1'}\n"],
                        @[ @"1:1: error: an OpenAPI 3.0 description needs 'paths'" ]);
  XCTAssertEqualObjects([self messagesOf:@"openapi: 2.0\ninfo: {title: T, version: '1'}\n"],
                        @[ @"1:1: error: openapi is 2.0: only 3.0.x and 3.1.x are read" ]);
}

- (void)testOperations
{
  NSString *text = @"openapi: 3.1.0\n"
                    "info: {title: T, version: '1'}\n"
                    "paths:\n"
                    "  /a/{id}:\n"
                    "    get:\n"
                    "      operationId: one\n"
                    "      responses:\n"
                    "        '200': {description: OK}\n"
                    "        '299x': {description: No}\n"
                    "    put:\n"
                    "      operationId: one\n"
                    "      parameters:\n"
                    "        - {name: id, in: path, schema: {type: string}}\n"
                    "        - {name: q, in: body, schema: {type: string}}\n"
                    "      security:\n"
                    "        - nobody: []\n";

  XCTAssertEqualObjects([self messagesOf:text],
                        (@[ @"6:7: error: GET /a/{id} does not declare the path parameter id",
                            @"6:7: error: 299x is not a status code, a range (4XX) or default",
                            @"11:7: error: the operation id one is used already",
                            @"11:7: error: the security requirement names nobody, which is not a security scheme",
                            @"13:11: error: the path parameter id should be required: true",
                            @"14:11: error: the parameter q is in 'body': it should be query, header, path or cookie" ]));
}

- (void)testReferences
{
  NSString *text = @"openapi: 3.1.0\n"
                    "info: {title: T, version: '1'}\n"
                    "components:\n"
                    "  schemas:\n"
                    "    A: {$ref: '#/components/schemas/B'}\n"
                    "    B: {$ref: '#/components/schemas/A'}\n"
                    "    C: {$ref: '#/components/schemas/Nothing'}\n"
                    "    D: {$ref: 'other.yaml#/components/schemas/D'}\n";

  XCTAssertEqualObjects([self messagesOf:text],
                        (@[ @"5:8: error: #/components/schemas/B is a reference to itself",
                            @"6:8: error: #/components/schemas/A is a reference to itself",
                            @"7:8: error: #/components/schemas/Nothing names nothing in the description",
                            @"8:8: warning: other.yaml#/components/schemas/D is in another document, which is not read" ]));
}

- (void)testSecuritySchemes
{
  NSString *text = @"openapi: 3.1.0\n"
                    "info: {title: T, version: '1'}\n"
                    "components:\n"
                    "  securitySchemes:\n"
                    "    key: {type: apiKey, name: k}\n"
                    "    basic: {type: http}\n"
                    "    odd: {type: magic}\n";

  XCTAssertEqualObjects([self messagesOf:text],
                        (@[ @"5:10: error: an apiKey security scheme needs a name and 'in'",
                            @"6:12: error: an http security scheme needs a scheme (basic, bearer, ...)",
                            @"7:10: error: magic is not a type of security scheme" ]));
}

@end
