#import "OASTestSupport.h"

@interface OASCallingTests : XCTestCase
@end

@implementation OASCallingTests

- (void)testPathParametersFromThePathItem
{
  OASDocument *document = OASFixtureDocument(self, @"petstore.yaml");
  OASOperation *show = [document operationWithId:@"showPetById"];
  NSURL *server = [[[show effectiveServers] firstObject] URLWithVariables:nil];
  OASRequest *request;
  NSError *error = nil;

  XCTAssertEqualObjects([[show effectiveParameters] valueForKey:@"name"], @[ @"petId" ]);
  XCTAssertEqualObjects([show missingValuesIn:@{} body:nil], @[ @"petId" ]);
  XCTAssertNil([show requestWithValues:@{} body:nil mediaType:nil error:&error]);
  XCTAssertTrue([[error localizedDescription] containsString:@"petId"], @"%@", error);
  request = [show requestWithValues:@{ @"petId" : @"7" } body:nil mediaType:nil error:&error];
  XCTAssertEqualObjects([[request URLWithBaseURL:server] absoluteString], @"https://pets.example.com/v1/pets/7");
  XCTAssertEqualObjects([request operationId], @"showPetById");
}

- (void)testQueryAndBody
{
  OASDocument *document = OASFixtureDocument(self, @"petstore.yaml");
  OASRequest *request;
  NSError *error = nil;

  request = [[document operationWithId:@"listPets"] requestWithValues:@{ @"limit" : @10 } body:nil mediaType:nil error:&error];
  XCTAssertEqualObjects([request queryPairs], @[ @"limit=10" ]);
  XCTAssertNil([[document operationWithId:@"createPet"] requestWithValues:@{} body:nil mediaType:nil error:&error]);
  XCTAssertTrue([[error localizedDescription] containsString:@"body"], @"%@", error);
  request = [[document operationWithId:@"createPet"] requestWithValues:@{} body:@{ @"name" : @"Rex" } mediaType:nil error:&error];
  XCTAssertEqualObjects([request method], @"POST");
  XCTAssertEqualObjects([request contentType], @"application/json");
  XCTAssertEqualObjects([[NSString alloc] initWithData:[request body] encoding:NSUTF8StringEncoding], @"{\"name\":\"Rex\"}");
  XCTAssertEqualObjects([request security], @[ @{ @"apiKey" : @[] } ]);
}

- (void)testSecuritySchemes
{
  OASDocument *document = OASFixtureDocument(self, @"petstore.yaml");
  NSDictionary *schemes = [document authSchemes];
  OASAuthScheme *apiKey = [schemes objectForKey:@"apiKey"];
  OASAuthScheme *oauth = [schemes objectForKey:@"oauth"];

  XCTAssertEqual([apiKey type], OASAuthSchemeAPIKey);
  XCTAssertEqualObjects([apiKey name], @"X-API-Key");
  XCTAssertEqual([apiKey location], OASParameterInHeader);
  XCTAssertEqual([oauth type], OASAuthSchemeOAuth2);
  XCTAssertEqualObjects([[[[oauth flows] objectForKey:OASFlowClientCredentials] tokenURL] absoluteString], @"https://pets.example.com/token");
  XCTAssertEqualObjects([[[oauth flows] objectForKey:OASFlowClientCredentials] scopes], @{ @"pets:read" : @"Read pets" });
}

- (void)testServerVariables
{
  OASDocument *document = [OASDocument documentWithText:@"openapi: 3.1.0\ninfo: {title: t, version: '1'}\n"
                                                        @"servers:\n  - url: https://{region}.example.com/{base}\n"
                                                        @"    variables:\n      region: {default: eu}\n      base: {default: v1}\n"
                                                        @"paths: {}\n"
                                                 format:OASFormatYAML error:NULL];
  OASServer *server = [[document servers] firstObject];

  XCTAssertEqualObjects([[server URLWithVariables:nil] absoluteString], @"https://eu.example.com/v1");
  XCTAssertEqualObjects([[server URLWithVariables:@{ @"region" : @"us" }] absoluteString], @"https://us.example.com/v1");
}

@end
