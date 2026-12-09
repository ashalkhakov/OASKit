#import <XCTest/XCTest.h>
#import <OASRuntime/OASRuntime.h>
#import "OASFakeService.h"

@interface OASParameterStyleTests : XCTestCase
@end

@implementation OASParameterStyleTests

static NSArray *Colors(void)
{
  return @[ @"blue", @"black", @"brown" ];
}

static NSDictionary *ColorObject(void)
{
  return @{ @"R" : @100, @"G" : @200, @"B" : @150 };
}

- (void)testPathStyles
{
  XCTAssertEqualObjects(OASPathParameterText(@"color", @"blue", OASParameterStyleSimple, NO), @"blue");
  XCTAssertEqualObjects(OASPathParameterText(@"color", Colors(), OASParameterStyleSimple, NO), @"blue,black,brown");
  XCTAssertEqualObjects(OASPathParameterText(@"color", ColorObject(), OASParameterStyleSimple, NO), @"B,150,G,200,R,100");
  XCTAssertEqualObjects(OASPathParameterText(@"color", ColorObject(), OASParameterStyleSimple, YES), @"B=150,G=200,R=100");
  XCTAssertEqualObjects(OASPathParameterText(@"color", @"blue", OASParameterStyleLabel, NO), @".blue");
  XCTAssertEqualObjects(OASPathParameterText(@"color", Colors(), OASParameterStyleLabel, NO), @".blue,black,brown");
  XCTAssertEqualObjects(OASPathParameterText(@"color", Colors(), OASParameterStyleLabel, YES), @".blue.black.brown");
  XCTAssertEqualObjects(OASPathParameterText(@"color", ColorObject(), OASParameterStyleLabel, YES), @".B=150.G=200.R=100");
  XCTAssertEqualObjects(OASPathParameterText(@"color", @"", OASParameterStyleMatrix, NO), @";color");
  XCTAssertEqualObjects(OASPathParameterText(@"color", @"blue", OASParameterStyleMatrix, NO), @";color=blue");
  XCTAssertEqualObjects(OASPathParameterText(@"color", Colors(), OASParameterStyleMatrix, NO), @";color=blue,black,brown");
  XCTAssertEqualObjects(OASPathParameterText(@"color", Colors(), OASParameterStyleMatrix, YES),
                        @";color=blue;color=black;color=brown");
  XCTAssertEqualObjects(OASPathParameterText(@"color", ColorObject(), OASParameterStyleMatrix, NO), @";color=B,150,G,200,R,100");
  XCTAssertEqualObjects(OASPathParameterText(@"color", ColorObject(), OASParameterStyleMatrix, YES), @";B=150;G=200;R=100");
  XCTAssertEqualObjects(OASPathParameterText(@"id", @"a b/c", OASParameterStyleSimple, NO), @"a%20b%2Fc");
  XCTAssertEqualObjects(OASPathParameterText(@"flag", @YES, OASParameterStyleSimple, NO), @"true");
}

- (void)testQueryStyles
{
  XCTAssertEqualObjects(OASQueryParameterPairs(@"color", @"blue", OASParameterStyleForm, YES, NO), @[ @"color=blue" ]);
  XCTAssertEqualObjects(OASQueryParameterPairs(@"color", Colors(), OASParameterStyleForm, NO, NO), @[ @"color=blue,black,brown" ]);
  XCTAssertEqualObjects(OASQueryParameterPairs(@"color", Colors(), OASParameterStyleDefault, YES, NO),
                        (@[ @"color=blue", @"color=black", @"color=brown" ]));
  XCTAssertEqualObjects(OASQueryParameterPairs(@"color", ColorObject(), OASParameterStyleForm, YES, NO), (@[ @"B=150", @"G=200", @"R=100" ]));
  XCTAssertEqualObjects(OASQueryParameterPairs(@"color", ColorObject(), OASParameterStyleForm, NO, NO), @[ @"color=B,150,G,200,R,100" ]);
  XCTAssertEqualObjects(OASQueryParameterPairs(@"color", Colors(), OASParameterStyleSpaceDelimited, NO, NO),
                        @[ @"color=blue%20black%20brown" ]);
  XCTAssertEqualObjects(OASQueryParameterPairs(@"color", Colors(), OASParameterStylePipeDelimited, NO, NO),
                        @[ @"color=blue%7Cblack%7Cbrown" ]);
  XCTAssertEqualObjects(OASQueryParameterPairs(@"color", ColorObject(), OASParameterStyleDeepObject, YES, NO),
                        (@[ @"color%5BB%5D=150", @"color%5BG%5D=200", @"color%5BR%5D=100" ]));
  XCTAssertEqualObjects(OASQueryParameterPairs(@"q", @"a b/c", OASParameterStyleForm, YES, YES), @[ @"q=a%20b/c" ]);
  XCTAssertNil(OASQueryParameterPairs(@"color", @"blue", OASParameterStyleDeepObject, YES, NO));
  XCTAssertNil(OASQueryParameterPairs(@"color", @[ @[ @"nested" ] ], OASParameterStyleForm, YES, NO));
}

- (void)testHeadersAndCookies
{
  XCTAssertEqualObjects(OASHeaderParameterText(Colors(), NO), @"blue,black,brown");
  XCTAssertEqualObjects(OASHeaderParameterText(ColorObject(), YES), @"B=150,G=200,R=100");
  XCTAssertEqualObjects(OASHeaderParameterText(@"a b", NO), @"a b");
  XCTAssertEqualObjects(OASCookieParameterPairs(@"color", Colors(), NO), @[ @"color=blue,black,brown" ]);
}

- (void)testStyleNamesAndPlaces
{
  OASParameterStyle style;
  OASParameterLocation location;

  XCTAssertTrue(OASParameterStyleNamed(@"deepObject", &style));
  XCTAssertEqual(style, OASParameterStyleDeepObject);
  XCTAssertFalse(OASParameterStyleNamed(@"deep", &style));
  XCTAssertTrue(OASParameterLocationNamed(@"cookie", &location));
  XCTAssertEqual(location, OASParameterInCookie);
  XCTAssertFalse(OASParameterStyleFits(OASParameterStyleMatrix, OASParameterInQuery));
  XCTAssertTrue(OASParameterStyleFits(OASParameterStyleLabel, OASParameterInPath));
}

@end

@interface OASRequestTests : XCTestCase
@end

@implementation OASRequestTests

- (void)testURL
{
  OASRequest *request = [OASRequest requestWithMethod:@"get" path:@"/pets/{petId}/photos"];
  NSError *error = nil;

  XCTAssertEqualObjects([request missingPathParameters], @[ @"petId" ]);
  XCTAssertTrue([request setValue:@"a b" forPathParameter:@"petId" style:OASParameterStyleDefault explode:NO error:&error]);
  XCTAssertTrue([request addValue:@10 forQueryParameter:@"limit" style:OASParameterStyleDefault explode:YES allowReserved:NO error:&error]);
  XCTAssertEqualObjects([[request URLWithBaseURL:[NSURL URLWithString:@"https://pets.example.com/v1/"]] absoluteString],
                        @"https://pets.example.com/v1/pets/a%20b/photos?limit=10");
  XCTAssertEqualObjects([[request URLWithBaseURL:[NSURL URLWithString:@"https://pets.example.com/api?key=1"]] absoluteString],
                        @"https://pets.example.com/api/pets/a%20b/photos?key=1&limit=10");
  XCTAssertEqualObjects([request method], @"GET");
}

- (void)testHeadersCookiesAndCurl
{
  OASRequest *request = [OASRequest requestWithMethod:@"POST" path:@"/pets"];
  NSMutableURLRequest *URLRequest;
  NSError *error = nil;

  XCTAssertTrue([request setValue:@"7" forHeader:@"X-Trace" explode:NO error:&error]);
  XCTAssertTrue([request addValue:@"dark" forCookie:@"theme" explode:YES error:&error]);
  XCTAssertTrue([request addValue:@"en" forCookie:@"lang" explode:YES error:&error]);
  XCTAssertTrue([request setJSONBody:@{ @"name" : @"Rex" } error:&error]);
  URLRequest = [request URLRequestWithBaseURL:[NSURL URLWithString:@"https://pets.example.com"]];
  XCTAssertEqualObjects([URLRequest valueForHTTPHeaderField:@"x-trace"], @"7");
  XCTAssertEqualObjects([URLRequest valueForHTTPHeaderField:@"Cookie"], @"theme=dark; lang=en");
  XCTAssertEqualObjects([URLRequest valueForHTTPHeaderField:@"Content-Type"], @"application/json");
  XCTAssertEqualObjects([URLRequest oas_curlCommand],
                        @"curl -X POST 'https://pets.example.com/pets' -H 'Content-Type: application/json' "
                        @"-H 'Cookie: theme=dark; lang=en' -H 'X-Trace: 7' --data-binary '{\"name\":\"Rex\"}'");
}

- (void)testBodies
{
  OASRequest *request = [OASRequest requestWithMethod:@"POST" path:@"/form"];
  NSString *text;
  NSError *error = nil;

  [request setFormBody:@{ @"name" : @"Rex the dog", @"tags" : @[ @"a", @"b" ] }];
  XCTAssertEqualObjects([[NSString alloc] initWithData:[request body] encoding:NSUTF8StringEncoding],
                        @"name=Rex%20the%20dog&tags=a&tags=b");
  XCTAssertEqualObjects([request contentType], @"application/x-www-form-urlencoded");
  [request setMultipartBody:@[ [OASBodyPart partNamed:@"name" text:@"Rex"],
                               [OASBodyPart partNamed:@"photo" data:[NSData dataWithBytes:"\x89PNG" length:4]
                                             fileName:@"rex.png" contentType:@"image/png"] ]];
  text = [[NSString alloc] initWithData:[request body] encoding:NSISOLatin1StringEncoding];
  XCTAssertTrue([[request contentType] hasPrefix:@"multipart/form-data; boundary="]);
  XCTAssertTrue([text rangeOfString:@"Content-Disposition: form-data; name=\"name\"\r\n\r\nRex\r\n"].location != NSNotFound, @"%@", text);
  XCTAssertTrue([text rangeOfString:@"name=\"photo\"; filename=\"rex.png\"\r\nContent-Type: image/png\r\n"].location != NSNotFound);
  XCTAssertTrue([request setJSONBody:@"just text" error:&error]);
  XCTAssertEqualObjects([[NSString alloc] initWithData:[request body] encoding:NSUTF8StringEncoding], @"\"just text\"");
}

- (void)testStatusError
{
  OASHTTPResponse *response = [[OASHTTPResponse alloc] init];
  NSError *error;

  [response setStatus:404];
  [response setHeaders:@{ @"content-type" : @"application/problem+json; charset=utf-8" }];
  [response setData:[@"{\"title\":\"Not Found\",\"detail\":\"No pet 7\"}" dataUsingEncoding:NSUTF8StringEncoding]];
  error = [response statusError];
  XCTAssertEqualObjects([error localizedDescription], @"Not Found: No pet 7 (404)");
  XCTAssertEqualObjects([[[error userInfo] objectForKey:OASProblemKey] objectForKey:@"detail"], @"No pet 7");
  XCTAssertEqualObjects([response contentType], @"application/problem+json");
  [response setStatus:204];
  XCTAssertNil([response statusError]);
}

@end

@interface OASCredentialTests : XCTestCase
@end

@implementation OASCredentialTests

static NSString *KeyText(id test, NSString *name)
{
  NSString *path = [[NSBundle bundleForClass:[test class]] pathForResource:name ofType:@"pem" inDirectory:@"Fixtures/keys"];

  return [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:NULL];
}

- (void)testBasicAndAPIKey
{
  OASBasicCredential *basic = [[OASBasicCredential alloc] initWithName:@"basic"];
  OASAPIKeyCredential *key = [[OASAPIKeyCredential alloc] initWithName:@"key"];
  NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:@"https://h/x?a=1"]];
  NSError *error = nil;

  [basic setSetting:@"Aladdin" named:@"user"];
  [basic setSecret:@"open sesame" named:@"password"];
  XCTAssertTrue([basic authorizeRequest:request scheme:[OASAuthScheme HTTPWithScheme:@"Basic" bearerFormat:nil]
                                 scopes:@[] transport:OASDefaultTransport() error:&error]);
  XCTAssertEqualObjects([request valueForHTTPHeaderField:@"Authorization"], @"Basic QWxhZGRpbjpvcGVuIHNlc2FtZQ==");
  [key setSecret:@"k 1" named:@"key"];
  XCTAssertTrue([key authorizeRequest:request scheme:[OASAuthScheme APIKeyNamed:@"api_key" in:OASParameterInQuery]
                               scopes:@[] transport:OASDefaultTransport() error:&error]);
  XCTAssertEqualObjects([[request URL] absoluteString], @"https://h/x?a=1&api_key=k%201");
  XCTAssertTrue([key authorizeRequest:request scheme:[OASAuthScheme APIKeyNamed:@"session" in:OASParameterInCookie]
                               scopes:@[] transport:OASDefaultTransport() error:&error]);
  XCTAssertEqualObjects([request valueForHTTPHeaderField:@"Cookie"], @"session=k 1");
  XCTAssertFalse([key canServeScheme:[OASAuthScheme mutualTLS]]);
}

- (void)testPropertyListKeepsNoSecrets
{
  OASBearerCredential *bearer = [[OASBearerCredential alloc] initWithName:@"Pets"];
  OASCredential *again;

  [bearer setSecret:@"s3cret" named:@"token"];
  XCTAssertFalse([[[bearer propertyList] description] containsString:@"s3cret"]);
  again = [OASCredential credentialWithPropertyList:[bearer propertyList]];
  XCTAssertEqualObjects([again class], [OASBearerCredential class]);
  XCTAssertEqualObjects([again identifier], [bearer identifier]);
  XCTAssertNil([again secretNamed:@"token"]);
  [again setSecretStore:[bearer secretStore]];
  XCTAssertEqualObjects([again secretNamed:@"token"], @"s3cret");
  [bearer forgetSecrets];
  XCTAssertNil([again secretNamed:@"token"]);
  XCTAssertEqual([[OASCredential credentialClasses] count], 11u);
}

- (void)testFieldsSayWhatIsMissing
{
  OASAPIKeyCredential *key = [[OASAPIKeyCredential alloc] initWithName:@"Pets"];
  OASJWTCredential *jwt = [[OASJWTCredential alloc] initWithName:@"Signed"];
  OASCredentialField *secret = [OASAPIKeyCredential fieldNamed:@"key"];
  OASCredentialField *lifetime = [OASJWTCredential fieldNamed:@"lifetime"];

  for (Class type in [OASCredential credentialClasses])
    XCTAssertTrue([[type fields] count] > 0, @"%@", type);
  XCTAssertEqualObjects([[OASAPIKeyCredential fields] valueForKey:@"name"], (@[ @"key", @"name", @"in" ]));
  XCTAssertTrue([secret isSecret] && [secret isRequired]);
  XCTAssertNotNil([key problemOfField:secret]);
  XCTAssertFalse([key isComplete]);
  [key setValue:@"special-key" ofField:secret];
  XCTAssertNil([key problemOfField:secret]);
  XCTAssertTrue([key isComplete]);
  XCTAssertEqualObjects([key secretNamed:@"key"], @"special-key");
  XCTAssertNil([[key settings] objectForKey:@"key"]);
  [key setValue:@"nowhere" ofField:[OASAPIKeyCredential fieldNamed:@"in"]];
  XCTAssertNotNil([key problemOfField:[OASAPIKeyCredential fieldNamed:@"in"]]);

  XCTAssertNotNil([jwt problemOfField:[OASJWTCredential fieldNamed:@"secret"]], @"HS256 by default");
  [jwt setValue:@"RS256" ofField:[OASJWTCredential fieldNamed:@"algorithm"]];
  XCTAssertNil([jwt problemOfField:[OASJWTCredential fieldNamed:@"secret"]]);
  XCTAssertNotNil([jwt problemOfField:[OASJWTCredential fieldNamed:@"privateKey"]]);
  [jwt setValue:[@"-----BEGIN PRIVATE KEY-----" dataUsingEncoding:NSUTF8StringEncoding] ofField:[OASJWTCredential fieldNamed:@"privateKey"]];
  XCTAssertEqualObjects([jwt secretNamed:@"privateKey"], @"-----BEGIN PRIVATE KEY-----", @"a PEM file kept as text");
  [jwt setValue:@"5 minutes" ofField:lifetime];
  XCTAssertNotNil([jwt problemOfField:lifetime]);
  [jwt setValue:@" 600 " ofField:lifetime];
  XCTAssertEqualObjects([jwt settingNamed:@"lifetime"], @"600");
  XCTAssertNil([jwt problemOfField:lifetime]);
  [jwt setValue:@"[1]" ofField:[OASJWTCredential fieldNamed:@"claims"]];
  XCTAssertNotNil([jwt problemOfField:[OASJWTCredential fieldNamed:@"claims"]]);
}

- (void)testAFileAndHeadersAreKeptSecret
{
  OASClientCertificateCredential *certificate = [[OASClientCertificateCredential alloc] initWithName:@"Mutual"];
  OASHeaderCredential *headers = [[OASHeaderCredential alloc] initWithName:@"Gateway"];
  OASCredentialField *file = [OASClientCertificateCredential fieldNamed:@"pkcs12"];
  OASCredentialField *pairs = [OASHeaderCredential fieldNamed:@"headers"];
  NSData *bytes = [NSData dataWithBytes:"\x30\x82\x00\xff" length:4];

  [certificate setValue:bytes ofField:file];
  XCTAssertEqualObjects([certificate secretNamed:@"pkcs12"], [bytes base64EncodedStringWithOptions:0]);
  XCTAssertEqualObjects([certificate valueOfField:file], bytes);

  [headers setValue:@[ @[ @"X-Tenant", @"acme" ], @[ @"X-Token", @"t0k" ] ] ofField:pairs];
  XCTAssertEqualObjects([headers settingNamed:@"headers"], @"X-Tenant\nX-Token");
  XCTAssertEqualObjects([headers secretNamed:@"X-Token"], @"t0k");
  XCTAssertFalse([[[headers propertyList] description] containsString:@"t0k"]);
  [headers setValue:@[ @[ @"X-Tenant", @"acme" ] ] ofField:pairs];
  XCTAssertNil([headers secretNamed:@"X-Token"], @"a header taken out takes its value");
  XCTAssertEqualObjects([headers valueOfField:pairs], (@[ @[ @"X-Tenant", @"acme" ] ]));
  [headers setValue:@[ @[ @"Bad Name", @"x" ] ] ofField:pairs];
  XCTAssertNotNil([headers problemOfField:pairs]);
}

- (void)testADraftKeepsNothingUntilMoved
{
  OASMemorySecretStore *store = [[OASMemorySecretStore alloc] init];
  OASBasicCredential *basic = [[OASBasicCredential alloc] initWithName:@"Login"];
  OASCredential *draft;

  [basic setSecretStore:store];
  [basic setSetting:@"aladdin" named:@"user"];
  [basic setSecret:@"open sesame" named:@"password"];
  draft = [basic draft];
  XCTAssertEqualObjects([draft identifier], [basic identifier]);
  XCTAssertEqualObjects([draft secretNamed:@"password"], @"open sesame");
  [draft setValue:nil ofField:[OASBasicCredential fieldNamed:@"password"]];
  XCTAssertEqualObjects([basic secretNamed:@"password"], @"open sesame", @"the store untouched");
  [draft moveSecretsToStore:store];
  XCTAssertNil([basic secretNamed:@"password"], @"kept as the draft has it");
  XCTAssertEqual([draft secretStore], store);
}

/* RFC 7616, 3.9.1. */
- (void)testDigest
{
  OASDigestCredential *digest = [[OASDigestCredential alloc] initWithName:@"digest"];
  NSURLRequest *request = [NSURLRequest requestWithURL:[NSURL URLWithString:@"http://www.example.org/dir/index.html"]];
  NSString *challenge = @"Digest realm=\"http-auth@example.org\", qop=\"auth, auth-int\", algorithm=%@, "
                        @"nonce=\"7ypf/xlj9XXwfDPEoM4URrv/xwf94BcCAzFZH4GiTo0v\", "
                        @"opaque=\"FQhe/qaU925kfnzjCev0ciny7QMkPqMAFRtzCUYo5tdS\"";
  NSString *cnonce = @"f2/wE4q74E6zIJEtWaHKaf5wv/H5QzzpXusqGemxURZJ";
  NSString *answer;

  [digest setSetting:@"Mufasa" named:@"user"];
  [digest setSecret:@"Circle of Life" named:@"password"];
  answer = [digest authorizationForRequest:request challenge:[NSString stringWithFormat:challenge, @"MD5"] cnonce:cnonce count:1];
  XCTAssertTrue([answer containsString:@"response=\"8ca523f5e9506fed4657c9700eebdbec\""], @"%@", answer);
  XCTAssertTrue([answer containsString:@"uri=\"/dir/index.html\""]);
  XCTAssertTrue([answer containsString:@"nc=00000001"]);
  XCTAssertTrue([answer containsString:@"opaque=\"FQhe/qaU925kfnzjCev0ciny7QMkPqMAFRtzCUYo5tdS\""]);
  answer = [digest authorizationForRequest:request challenge:[NSString stringWithFormat:challenge, @"SHA-256"] cnonce:cnonce count:1];
  XCTAssertTrue([answer containsString:@"response=\"753927fa0e85d155564e2e272a28d1802ca10daf4496794697cf8db5856cb6c1\""], @"%@", answer);
}

- (void)testDigestAnswersTheChallenge
{
  OASDigestCredential *digest = [[OASDigestCredential alloc] initWithName:@"digest"];
  OASService *service = [[OASService alloc] initWithBaseURL:[NSURL URLWithString:@"http://www.example.org"]];
  OASFakeTransport *transport = [[OASFakeTransport alloc] initWithAnswer:^OASFakeAnswer *(NSURLRequest *request, NSUInteger index) {
    if ([request valueForHTTPHeaderField:@"Authorization"] == nil)
      return [OASFakeAnswer status:401 headers:@{ @"WWW-Authenticate" : @"Digest realm=\"r\", qop=\"auth\", nonce=\"n\"" } body:nil];
    return [OASFakeAnswer status:200 JSON:@{}];
  }];
  OASClient *client;
  NSError *error = nil;

  [digest setSetting:@"u" named:@"user"];
  [digest setSecret:@"p" named:@"password"];
  [service setTransport:transport];
  [service setCredential:digest];
  client = [[OASClient alloc] initWithService:service];
  XCTAssertEqual([[client send:[OASRequest requestWithMethod:@"GET" path:@"/dir"] error:&error] status], 200, @"%@", error);
  XCTAssertEqual([[transport requests] count], 2u);
  XCTAssertTrue([[[transport requests][1] valueForHTTPHeaderField:@"Authorization"] hasPrefix:@"Digest username=\"u\""]);
}

/* The known example of signing an OAuth 1.0a request. */
- (void)testOAuth1
{
  OASOAuth1Credential *oauth = [[OASOAuth1Credential alloc] initWithName:@"oauth1"];
  NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:
                                                        [NSURL URLWithString:@"https://api.twitter.com/1.1/statuses/update.json?include_entities=true"]];
  NSError *error = nil;
  NSString *header;

  [request setHTTPMethod:@"POST"];
  [request setValue:@"application/x-www-form-urlencoded" forHTTPHeaderField:@"Content-Type"];
  [request setHTTPBody:[@"status=Hello%20Ladies%20%2b%20Gentlemen%2c%20a%20signed%20OAuth%20request%21" dataUsingEncoding:NSUTF8StringEncoding]];
  [oauth setSetting:@"xvz1evFS4wEEPTGEFPHBog" named:@"consumerKey"];
  [oauth setSecret:@"kAcSOqF21Fu85e7zjz7ZN2U4ZRhfV3WpwPAoE3Z7kBw" named:@"consumerSecret"];
  [oauth setSecret:@"370773112-GmHxMAgYyLbNEtIKZeRNFsMKPR9EyMZeS9weJAEb" named:@"token"];
  [oauth setSecret:@"LswwdoUaIvS8ltyTt5jkRh4J50vUPVVHtR2YPi5kE" named:@"tokenSecret"];
  XCTAssertTrue([oauth signRequest:request timestamp:@"1318622958" nonce:@"kYjzVBB8Y0ZFabxSWbWovY3uYSQ2pTgmZeNu2VS4cg" error:&error]);
  header = [request valueForHTTPHeaderField:@"Authorization"];
  XCTAssertTrue([header containsString:@"oauth_signature=\"hCtSmYh%2BiHYCEqBWrE7C7hYmtUk%3D\""], @"%@", header);
  XCTAssertTrue([header hasPrefix:@"OAuth oauth_consumer_key=\"xvz1evFS4wEEPTGEFPHBog\""]);
}

/* AWS's Signature Version 4 test suite: get-vanilla. */
- (void)testAWSSignatureV4
{
  OASAWSCredential *aws = [[OASAWSCredential alloc] initWithName:@"aws"];
  NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:@"https://example.amazonaws.com/"]];
  NSError *error = nil;

  [aws setSetting:@"AKIDEXAMPLE" named:@"accessKeyId"];
  [aws setSetting:@"us-east-1" named:@"region"];
  [aws setSetting:@"service" named:@"service"];
  [aws setSecret:@"wJalrXUtnFEMI/K7MDENG+bPxRfiCYEXAMPLEKEY" named:@"secretAccessKey"];
  XCTAssertTrue([aws signRequest:request at:[NSDate dateWithTimeIntervalSince1970:1440938160] error:&error], @"%@", error);
  XCTAssertEqualObjects([request valueForHTTPHeaderField:@"X-Amz-Date"], @"20150830T123600Z");
  XCTAssertEqualObjects([request valueForHTTPHeaderField:@"Authorization"],
                        @"AWS4-HMAC-SHA256 Credential=AKIDEXAMPLE/20150830/us-east-1/service/aws4_request, "
                        @"SignedHeaders=host;x-amz-date, Signature=5fa00fa31553b73ebf1942676e86291e8372ff2a2260956d9b8aae1d763fbf31");
}

- (OASJWTCredential *)JWTWithAlgorithm:(NSString *)algorithm
{
  OASJWTCredential *jwt = [[OASJWTCredential alloc] initWithName:@"jwt"];

  [jwt setSetting:algorithm named:@"algorithm"];
  [jwt setSetting:@"oaskit" named:@"issuer"];
  [jwt setSetting:@"tester" named:@"subject"];
  [jwt setSetting:@"api" named:@"audience"];
  return jwt;
}

- (void)testJWT
{
  NSDate *date = [NSDate dateWithTimeIntervalSince1970:1700000000];
  OASJWTCredential *jwt = [self JWTWithAlgorithm:@"HS256"];
  NSString *claims = @"eyJhdWQiOiJhcGkiLCJleHAiOjE3MDAwMDAzMDAsImlhdCI6MTcwMDAwMDAwMCwiaXNzIjoib2Fza2l0Iiwic3ViIjoidGVzdGVyIn0";
  NSString *rs256 = @"pXyOjZHuLjYZZYmcs5BdNjS5Ffot3YN_Y7vrwLoFAYVE3LajeTg6BJ5TwbdVJV9Fr3QAVMedvN_MdzqA4un-oxpuihGQ-yVH2dBd_kCYKMXqXXjFh845uDg75rPSTsHjKjG_l9Zi5pLuRw0POLx5_dKKfkwYI6clEsAQoo13tsHSLwIcVBwQuA0AkEFsgSZYx8S2R6easQEVd1TXxVAZxSm6ohGLXQ-QNQ-d5AZsk-TYyEX4h_DIJD9n0lan7DEMFDZNDvHs4YlvIN48Aez5uVvAbuLoBKg6PXrNhZPtRGfTJzeD0rROrvdJFz01u_keMx4QXY_v1kKz-C3jLa7AvQ";
  NSError *error = nil;

  [jwt setSecret:@"secret-key" named:@"secret"];
  XCTAssertEqualObjects([jwt tokenAt:date error:&error],
                        ([NSString stringWithFormat:@"eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.%@.PtVSM7IAiwbWe32Gs0TgzojDE2Y7W1l7WVxRuVWvOt4", claims]));
  for (NSString *key in @[ @"rsa-pkcs8", @"rsa-pkcs1" ])
    {
      jwt = [self JWTWithAlgorithm:@"RS256"];
      [jwt setSecret:KeyText(self, key) named:@"privateKey"];
      XCTAssertEqualObjects([jwt tokenAt:date error:&error],
                            ([NSString stringWithFormat:@"eyJhbGciOiJSUzI1NiIsInR5cCI6IkpXVCJ9.%@.%@", claims, rs256]), @"%@ %@", key, error);
    }
  for (NSString *key in @[ @"ec-sec1", @"ec-pkcs8" ])
    {
      NSString *token;
      NSString *signature;

      jwt = [self JWTWithAlgorithm:@"ES256"];
      [jwt setSecret:KeyText(self, key) named:@"privateKey"];
      token = [jwt tokenAt:date error:&error];
      XCTAssertNotNil(token, @"%@ %@", key, error);
      signature = [[token componentsSeparatedByString:@"."] lastObject];
      XCTAssertEqual([signature length], 86u, @"%@", key);
    }
  jwt = [self JWTWithAlgorithm:@"ES256"];
  [jwt setSecret:KeyText(self, @"rsa-pkcs8") named:@"privateKey"];
  XCTAssertNil([jwt tokenAt:date error:&error]);
  XCTAssertTrue([[error localizedDescription] containsString:@"not an EC key"], @"%@", error);
}

@end

@interface OASSignInRecorder : NSObject <OASSignInDelegate>
@property (nonatomic, copy) NSURL *page;
@property (nonatomic, copy) NSString *code;
@property (nonatomic, copy) void (^opened)(NSURL *page);
@end

@implementation OASSignInRecorder

- (void)credential:(OASCredential *)credential openSignInPage:(NSURL *)page
{
  [self setPage:page];
  if (_opened != nil)
    _opened(page);
}

- (void)credential:(OASCredential *)credential showCode:(NSString *)code page:(NSURL *)page completePage:(NSURL *)completePage
{
  [self setCode:code];
  [self setPage:page];
}

@end

@interface OASClientTests : XCTestCase <OASClientObserver>
@end

@implementation OASClientTests
{
  NSString *_transcript;
}

static NSDictionary *QueryOf(NSURL *URL)
{
  NSMutableDictionary *fields = [NSMutableDictionary dictionary];

  for (NSArray *pair in OASFormPairs([URL query]))
    [fields setObject:pair[1] forKey:pair[0]];
  return fields;
}

static OASAuthScheme *OAuthScheme(NSString *flowName)
{
  OASAuthFlow *flow = [OASAuthFlow flowWithAuthorizationURL:[NSURL URLWithString:@"https://auth.example/authorize"]
                                                   tokenURL:[NSURL URLWithString:@"https://auth.example/token"]
                                                 refreshURL:nil scopes:@{ @"pets:read" : @"Read pets" }];

  return [OASAuthScheme OAuth2WithFlows:@{ flowName : flow }];
}

- (void)testChoosesARequirementItCanMeet
{
  OASService *service = [[OASService alloc] initWithBaseURL:[NSURL URLWithString:@"https://pets.example.com"]];
  OASAPIKeyCredential *key = [[OASAPIKeyCredential alloc] initWithName:@"key"];
  OASRequest *request = [OASRequest requestWithMethod:@"GET" path:@"/pets"];
  OASClient *client = [[OASClient alloc] initWithService:service];
  NSMutableURLRequest *URLRequest;
  NSError *error = nil;

  [service setSchemes:@{ @"oauth" : OAuthScheme(OASFlowClientCredentials),
                         @"apiKey" : [OASAuthScheme APIKeyNamed:@"X-API-Key" in:OASParameterInHeader] }];
  [request setSecurity:@[ @{ @"oauth" : @[] }, @{ @"apiKey" : @[] } ]];
  XCTAssertNil([client URLRequestFor:request identity:NULL error:&error]);
  XCTAssertEqual([error code], OASRuntimeErrorNoCredential);
  XCTAssertTrue([[error localizedDescription] containsString:@"oauth or apiKey"], @"%@", error);
  [key setSecret:@"k" named:@"key"];
  [service setCredential:key forScheme:@"apiKey"];
  URLRequest = [client URLRequestFor:request identity:NULL error:&error];
  XCTAssertEqualObjects([URLRequest valueForHTTPHeaderField:@"X-API-Key"], @"k");
  [request setSecurity:@[ @{} ]];
  XCTAssertNotNil([client URLRequestFor:request identity:NULL error:&error]);
}

- (void)testRetriesAfterRetryAfter
{
  OASService *service = [[OASService alloc] initWithBaseURL:[NSURL URLWithString:@"https://pets.example.com"]];
  OASFakeTransport *transport = [[OASFakeTransport alloc] initWithAnswer:^OASFakeAnswer *(NSURLRequest *request, NSUInteger index) {
    return index == 0 ? [OASFakeAnswer status:503 headers:@{ @"Retry-After" : @"0" } body:nil] : [OASFakeAnswer status:200 JSON:@[ @1 ]];
  }];
  OASClient *client;
  OASHTTPResponse *response;
  NSError *error = nil;

  [service setTransport:transport];
  client = [[OASClient alloc] initWithService:service];
  response = [client send:[OASRequest requestWithMethod:@"GET" path:@"/pets"] error:&error];
  XCTAssertEqual([response status], 200);
  XCTAssertEqualObjects([response JSONWithError:NULL], @[ @1 ]);
  XCTAssertEqual([[transport requests] count], 2u);
}

- (void)client:(OASClient *)client didFinishExchange:(OASExchange *)exchange
{
  _transcript = [exchange transcript];
}

- (void)testTheTranscriptHidesCredentials
{
  OASService *service = [[OASService alloc] initWithBaseURL:[NSURL URLWithString:@"https://pets.example.com"]];
  OASFakeTransport *transport = [[OASFakeTransport alloc] initWithAnswer:^OASFakeAnswer *(NSURLRequest *request, NSUInteger index) {
    return [OASFakeAnswer status:200 headers:@{ @"Content-Type" : @"text/plain", @"Set-Cookie" : @"s=1" }
                                 body:[@"fine" dataUsingEncoding:NSUTF8StringEncoding]];
  }];
  OASAPIKeyCredential *key = [[OASAPIKeyCredential alloc] initWithName:@"key"];
  OASRequest *request = [OASRequest requestWithMethod:@"GET" path:@"/pets"];
  OASClient *client;
  NSError *error = nil;

  [service setTransport:transport];
  [service setSchemes:@{ @"apiKey" : [OASAuthScheme APIKeyNamed:@"api_key" in:OASParameterInQuery] }];
  [key setSecret:@"sesame" named:@"key"];
  [service setCredential:key forScheme:@"apiKey"];
  [request addQueryName:@"limit" value:@"3"];
  [request setSecurity:@[ @{ @"apiKey" : @[] } ]];
  client = [[OASClient alloc] initWithService:service];
  [client setObserver:self];
  XCTAssertNotNil([client send:request error:&error], @"%@", error);
  XCTAssertTrue([_transcript hasPrefix:@"GET /pets?limit=3&api_key=\u2022\u2022\u2022 HTTP/1.1\nHost: pets.example.com\n"], @"%@", _transcript);
  XCTAssertFalse([_transcript containsString:@"sesame"]);
  XCTAssertTrue([_transcript containsString:@"\nHTTP/1.1 200 "], @"%@", _transcript);
  XCTAssertTrue([_transcript hasSuffix:@"\nfine\n"], @"%@", _transcript);
}

- (void)testClientCredentialsFetchedAndRenewedWhenRefused
{
  OASService *service = [[OASService alloc] initWithBaseURL:[NSURL URLWithString:@"https://pets.example.com"]];
  OASOAuth2Credential *oauth = [[OASOAuth2Credential alloc] initWithName:@"oauth"];
  __block NSUInteger tokens = 0;
  OASFakeTransport *transport = [[OASFakeTransport alloc] initWithAnswer:^OASFakeAnswer *(NSURLRequest *request, NSUInteger index) {
    if ([[[request URL] path] isEqualToString:@"/token"])
      {
        tokens++;
        return [OASFakeAnswer status:200 JSON:@{ @"access_token" : [NSString stringWithFormat:@"t%lu", (unsigned long)tokens],
                                                 @"token_type" : @"Bearer", @"expires_in" : @3600 }];
      }
    return [[request valueForHTTPHeaderField:@"Authorization"] isEqualToString:@"Bearer t1"]
      ? [OASFakeAnswer status:401 JSON:nil] : [OASFakeAnswer status:200 JSON:@{}];
  }];
  OASClient *client;
  OASRequest *request = [OASRequest requestWithMethod:@"GET" path:@"/pets"];
  NSArray *sent;
  NSError *error = nil;

  [oauth setSetting:@"app" named:@"clientId"];
  [oauth setSecret:@"s3" named:@"clientSecret"];
  [service setTransport:transport];
  [service setSchemes:@{ @"oauth" : OAuthScheme(OASFlowClientCredentials) }];
  [service setCredential:oauth forScheme:@"oauth"];
  [request setSecurity:@[ @{ @"oauth" : @[ @"pets:read" ] } ]];
  client = [[OASClient alloc] initWithService:service];
  XCTAssertEqual([[client send:request error:&error] status], 200, @"%@", error);
  sent = [transport requests];
  XCTAssertEqual([sent count], 4u);
  XCTAssertEqualObjects([sent[0] valueForHTTPHeaderField:@"Authorization"], @"Basic YXBwOnMz");
  XCTAssertEqualObjects(OASFakeFormFields(sent[0]), (@{ @"grant_type" : @"client_credentials", @"scope" : @"pets:read" }));
  XCTAssertEqualObjects([sent[1] valueForHTTPHeaderField:@"Authorization"], @"Bearer t1");
  XCTAssertEqualObjects([sent[3] valueForHTTPHeaderField:@"Authorization"], @"Bearer t2");
}

- (void)testRefreshesAnExpiredToken
{
  OASOAuth2Credential *oauth = [[OASOAuth2Credential alloc] initWithName:@"oauth"];
  OASFakeTransport *transport = [[OASFakeTransport alloc] initWithAnswer:^OASFakeAnswer *(NSURLRequest *request, NSUInteger index) {
    return [OASFakeAnswer status:200 JSON:@{ @"access_token" : @"fresh", @"expires_in" : @60 }];
  }];
  NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:@"https://pets.example.com/pets"]];
  NSError *error = nil;

  [oauth setSetting:@"app" named:@"clientId"];
  [oauth setSecret:@"old" named:@"accessToken"];
  [oauth setSecret:@"1" named:@"expires"];
  [oauth setSecret:@"r1" named:@"refreshToken"];
  XCTAssertFalse([oauth needsSignIn]);
  XCTAssertTrue([oauth authorizeRequest:request scheme:OAuthScheme(OASFlowAuthorizationCode) scopes:@[]
                              transport:transport error:&error], @"%@", error);
  XCTAssertEqualObjects([request valueForHTTPHeaderField:@"Authorization"], @"Bearer fresh");
  XCTAssertEqualObjects(OASFakeFormFields([transport requests][0]),
                        (@{ @"grant_type" : @"refresh_token", @"refresh_token" : @"r1", @"client_id" : @"app" }));
  XCTAssertEqualObjects([oauth secretNamed:@"refreshToken"], @"r1");
}

- (void)testAuthorizationCodeWithPKCE
{
  OASOAuth2Credential *oauth = [[OASOAuth2Credential alloc] initWithName:@"oauth"];
  OASSignInRecorder *recorder = [[OASSignInRecorder alloc] init];
  dispatch_semaphore_t finished = dispatch_semaphore_create(0);
  __block NSError *outcome = nil;
  __block NSString *served = nil;
  OASFakeTransport *transport = [[OASFakeTransport alloc] initWithAnswer:^OASFakeAnswer *(NSURLRequest *request, NSUInteger index) {
    return [OASFakeAnswer status:200 JSON:@{ @"access_token" : @"signed-in", @"refresh_token" : @"r", @"expires_in" : @300 }];
  }];
  NSDictionary *authorize, *token;

  [oauth setSetting:@"app" named:@"clientId"];
  [recorder setOpened:^(NSURL *page) {
    NSDictionary *query = QueryOf(page);
    NSString *callback = [NSString stringWithFormat:@"%@?code=c1&state=%@", [query objectForKey:@"redirect_uri"],
                                   OASPercentEncode([query objectForKey:@"state"], NO)];

    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
      OASExchange *exchange = OASSendAndWait(OASDefaultTransport(), [NSURLRequest requestWithURL:[NSURL URLWithString:callback]], nil);

      served = [[NSString alloc] initWithData:[exchange data] ?: [NSData data] encoding:NSUTF8StringEncoding];
    });
  }];
  XCTAssertTrue([oauth needsSignIn]);
  [oauth signInForScheme:OAuthScheme(OASFlowAuthorizationCode) scopes:@[ @"pets:read" ] transport:transport delegate:recorder
                    done:^(NSError *error) {
                      outcome = error;
                      dispatch_semaphore_signal(finished);
                    }];
  XCTAssertEqual(dispatch_semaphore_wait(finished, dispatch_time(DISPATCH_TIME_NOW, 20 * NSEC_PER_SEC)), 0);
  XCTAssertNil(outcome);
  authorize = QueryOf([recorder page]);
  XCTAssertEqualObjects([[recorder page] host], @"auth.example");
  XCTAssertEqualObjects([authorize objectForKey:@"response_type"], @"code");
  XCTAssertEqualObjects([authorize objectForKey:@"code_challenge_method"], @"S256");
  XCTAssertEqual([[authorize objectForKey:@"code_challenge"] length], 43u);
  XCTAssertTrue([[authorize objectForKey:@"redirect_uri"] hasPrefix:@"http://127.0.0.1:"]);
  token = OASFakeFormFields([transport requests][0]);
  XCTAssertEqualObjects([token objectForKey:@"grant_type"], @"authorization_code");
  XCTAssertEqualObjects([token objectForKey:@"code"], @"c1");
  XCTAssertEqualObjects([token objectForKey:@"redirect_uri"], [authorize objectForKey:@"redirect_uri"]);
  XCTAssertEqual([[token objectForKey:@"code_verifier"] length], 43u);
  XCTAssertEqualObjects([oauth secretNamed:@"accessToken"], @"signed-in");
  XCTAssertFalse([oauth needsSignIn]);
}

- (void)testDeviceFlow
{
  OASOAuth2Credential *oauth = [[OASOAuth2Credential alloc] initWithName:@"oauth"];
  OASSignInRecorder *recorder = [[OASSignInRecorder alloc] init];
  dispatch_semaphore_t finished = dispatch_semaphore_create(0);
  __block NSError *outcome = nil;
  OASFakeTransport *transport = [[OASFakeTransport alloc] initWithAnswer:^OASFakeAnswer *(NSURLRequest *request, NSUInteger index) {
    if ([[[request URL] path] isEqualToString:@"/device"])
      return [OASFakeAnswer status:200 JSON:@{ @"device_code" : @"d", @"user_code" : @"ABCD-EFGH",
                                               @"verification_uri" : @"https://auth.example/activate",
                                               @"interval" : @0.01, @"expires_in" : @60 }];
    if (index == 1)
      return [OASFakeAnswer status:400 JSON:@{ @"error" : @"authorization_pending" }];
    return [OASFakeAnswer status:200 JSON:@{ @"access_token" : @"device-token" }];
  }];
  OASAuthFlow *flow = [OASAuthFlow flowWithAuthorizationURL:[NSURL URLWithString:@"https://auth.example/device"]
                                                   tokenURL:[NSURL URLWithString:@"https://auth.example/token"]
                                                 refreshURL:nil scopes:@{}];

  [oauth setSetting:@"app" named:@"clientId"];
  [oauth signInForScheme:[OASAuthScheme OAuth2WithFlows:@{ OASFlowDeviceAuthorization : flow }] scopes:@[] transport:transport
                delegate:recorder done:^(NSError *error) {
                  outcome = error;
                  dispatch_semaphore_signal(finished);
                }];
  XCTAssertEqual(dispatch_semaphore_wait(finished, dispatch_time(DISPATCH_TIME_NOW, 20 * NSEC_PER_SEC)), 0);
  XCTAssertNil(outcome);
  XCTAssertEqualObjects([recorder code], @"ABCD-EFGH");
  XCTAssertEqual([[transport requests] count], 3u);
  XCTAssertEqualObjects([OASFakeFormFields([transport requests][2]) objectForKey:@"grant_type"],
                        @"urn:ietf:params:oauth:grant-type:device_code");
  XCTAssertEqualObjects([oauth secretNamed:@"accessToken"], @"device-token");
}

- (void)testOpenIDConnectDiscovers
{
  OASOpenIDCredential *oidc = [[OASOpenIDCredential alloc] initWithName:@"oidc"];
  OASFakeTransport *transport = [[OASFakeTransport alloc] initWithAnswer:^OASFakeAnswer *(NSURLRequest *request, NSUInteger index) {
    if ([[[request URL] path] hasSuffix:@"openid-configuration"])
      return [OASFakeAnswer status:200 JSON:@{ @"authorization_endpoint" : @"https://id.example/auth",
                                               @"token_endpoint" : @"https://id.example/token" }];
    return [OASFakeAnswer status:200 JSON:@{ @"access_token" : @"a",
                                             @"id_token" : @"eyJhbGciOiJub25lIn0.eyJzdWIiOiI0MiIsImVtYWlsIjoiYUBiLmMifQ." }];
  }];
  NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:@"https://pets.example.com/pets"]];
  NSError *error = nil;

  [oidc setSetting:@"app" named:@"clientId"];
  [oidc setSetting:@"r" named:@"user"];
  [oidc setSetting:OASFlowPassword named:@"flow"];
  XCTAssertTrue([oidc authorizeRequest:request scheme:[OASAuthScheme openIDConnectWithURL:[NSURL URLWithString:@"https://id.example/.well-known/openid-configuration"]]
                                scopes:@[ @"profile" ] transport:transport error:&error], @"%@", error);
  XCTAssertEqualObjects([[[transport requests][1] URL] absoluteString], @"https://id.example/token");
  XCTAssertEqualObjects([OASFakeFormFields([transport requests][1]) objectForKey:@"scope"], @"openid profile");
  XCTAssertEqualObjects([[oidc claims] objectForKey:@"email"], @"a@b.c");
}

@end
