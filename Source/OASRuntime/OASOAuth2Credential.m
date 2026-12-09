#import "OASCredentialPrivate.h"

/* The flows in the order one is chosen when none is set. */
static NSArray *OASFlowOrder(void)
{
  return @[ OASFlowAuthorizationCode, OASFlowDeviceAuthorization, OASFlowClientCredentials, OASFlowPassword, OASFlowImplicit ];
}

static NSString *OASFormEncode(NSDictionary *fields)
{
  NSMutableArray *pairs = [NSMutableArray array];

  for (NSString *name in [[fields allKeys] sortedArrayUsingSelector:@selector(compare:)])
    [pairs addObject:[NSString stringWithFormat:@"%@=%@", OASPercentEncode(name, NO), OASPercentEncode([fields objectForKey:name], NO)]];
  return [pairs componentsJoinedByString:@"&"];
}

static NSDictionary *OASQueryFields(NSString *query)
{
  NSMutableDictionary *fields = [NSMutableDictionary dictionary];

  for (NSArray *pair in OASFormPairs(query))
    [fields setObject:pair[1] forKey:pair[0]];
  return fields;
}

static NSString *OASSignInPage(NSString *message)
{
  NSString *escaped = [[[message stringByReplacingOccurrencesOfString:@"&" withString:@"&amp;"]
                          stringByReplacingOccurrencesOfString:@"<" withString:@"&lt;"]
                         stringByReplacingOccurrencesOfString:@">" withString:@"&gt;"];

  return [NSString stringWithFormat:@"<!DOCTYPE html><html><head><meta charset=\"utf-8\"><title>Sign-in</title></head>"
                   @"<body style=\"font-family: sans-serif; margin: 3em\"><p>%@</p></body></html>", escaped];
}

/* The implicit flow's token is in the fragment, which the browser keeps:
 * the page sends it back as a query. */
static NSString *OASFragmentPage(void)
{
  return @"<!DOCTYPE html><html><head><meta charset=\"utf-8\"><title>Sign-in</title></head><body>"
         @"<script>location.replace('/fragment?' + location.hash.substring(1));</script></body></html>";
}

@interface OASOAuth2Credential ()
- (NSDictionary *)endpointsForScheme:(OASAuthScheme *)scheme transport:(id<OASTransport>)transport error:(NSError **)error;
- (NSString *)flowForScheme:(OASAuthScheme *)scheme;
- (NSArray *)requiredScopes;
@end

@implementation OASOAuth2Credential
{
  OASLoopbackListener *_listener;
  BOOL _cancelled;
  NSError *_deviceError;
}

+ (NSString *)type { return @"oauth2"; }
+ (NSString *)displayName { return @"OAuth 2"; }
+ (OASCredentialField *)flowField
{
  return OASChoiceField(@"flow", @"Flow", @"How a token is got: unless one is chosen, the first flow of the description's that this credential can use.",
                        @[ @"", OASFlowAuthorizationCode, OASFlowClientCredentials, OASFlowPassword, OASFlowDeviceAuthorization, OASFlowImplicit ],
                        @[ @"As the description says", @"Authorization code", @"Client credentials", @"Password", @"Device code", @"Implicit" ]);
}

+ (NSArray *)fields
{
  return @[ [self flowField],
            OASField(@"clientId", @"Client ID", OASCredentialFieldText, YES, @"The app's ID, as it is registered with the service."),
            OASField(@"clientSecret", @"Client secret", OASCredentialFieldSecret, NO, @"The app's secret, for an app that has one."),
            OASChoiceField(@"clientAuthentication", @"Secret sent", @"How the token endpoint is given the client secret.",
                           @[ @"basic", @"body" ], @[ @"In the Authorization header", @"In the request body" ]),
            OASField(@"scope", @"More scopes", OASCredentialFieldText, NO, @"Scopes asked for besides those an operation needs, separated by spaces."),
            OASField(@"authorizationURL", @"Authorization URL", OASCredentialFieldURL, NO, @"The sign-in page, when the description gives none or another."),
            OASField(@"tokenURL", @"Token URL", OASCredentialFieldURL, NO, @"Where tokens are got, when the description gives none or another."),
            OASField(@"deviceAuthorizationURL", @"Device URL", OASCredentialFieldURL, NO, @"Where the device flow begins, when the description gives none or another."),
            OASField(@"audience", @"Audience", OASCredentialFieldText, NO, @"The API the token is for, for a service that asks (Auth0)."),
            OASField(@"user", @"User", OASCredentialFieldText, NO, @"For the password flow: the user's name."),
            OASField(@"password", @"Password", OASCredentialFieldSecret, NO, @"For the password flow: the user's password.") ];
}

- (NSString *)problemOfField:(OASCredentialField *)field
{
  if ([[field name] isEqualToString:@"user"] && [[self settingNamed:@"flow"] isEqualToString:OASFlowPassword]
      && [self settingNamed:@"user"] == nil)
    return @"The password flow signs in as a user.";
  return [super problemOfField:field];
}

- (BOOL)canServeScheme:(OASAuthScheme *)scheme
{
  return scheme == nil || [scheme type] == OASAuthSchemeOAuth2;
}

- (NSArray *)requiredScopes
{
  return @[];
}

- (NSArray *)scopesFor:(NSArray *)required
{
  NSMutableArray *scopes = [NSMutableArray arrayWithArray:[self requiredScopes]];

  for (NSString *scope in [required arrayByAddingObjectsFromArray:
                                      [[self settingNamed:@"scope"] componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceCharacterSet]] ?: @[]])
    if ([scope length] > 0 && ![scopes containsObject:scope])
      [scopes addObject:scope];
  return scopes;
}

- (NSString *)flowForScheme:(OASAuthScheme *)scheme
{
  NSString *flow = [self settingNamed:@"flow"];

  if (flow != nil)
    return flow;
  for (NSString *each in OASFlowOrder())
    if ([[scheme flows] objectForKey:each] != nil)
      return each;
  return OASFlowAuthorizationCode;
}

/* authorization, token, device: the URLs the settings give, else the scheme's. */
- (NSDictionary *)endpointsForScheme:(OASAuthScheme *)scheme transport:(id<OASTransport>)transport error:(NSError **)error
{
  NSMutableDictionary *endpoints = [NSMutableDictionary dictionary];
  NSString *flowName = [self flowForScheme:scheme];
  OASAuthFlow *flow = [[scheme flows] objectForKey:flowName];
  NSString *authorization = [self settingNamed:@"authorizationURL"], *token = [self settingNamed:@"tokenURL"];
  NSString *device = [self settingNamed:@"deviceAuthorizationURL"];

  if (authorization != nil)
    [endpoints setObject:[NSURL URLWithString:authorization] forKey:@"authorization"];
  else if ([flow authorizationURL] != nil && ![flowName isEqualToString:OASFlowDeviceAuthorization])
    [endpoints setObject:[flow authorizationURL] forKey:@"authorization"];
  if (device != nil)
    [endpoints setObject:[NSURL URLWithString:device] forKey:@"device"];
  else if ([flow authorizationURL] != nil && [flowName isEqualToString:OASFlowDeviceAuthorization])
    [endpoints setObject:[flow authorizationURL] forKey:@"device"];
  if (token != nil)
    [endpoints setObject:[NSURL URLWithString:token] forKey:@"token"];
  else if ([flow tokenURL] != nil)
    [endpoints setObject:[flow tokenURL] forKey:@"token"];
  if ([flow refreshURL] != nil)
    [endpoints setObject:[flow refreshURL] forKey:@"refresh"];
  if ([endpoints objectForKey:@"token"] == nil && ![flowName isEqualToString:OASFlowImplicit])
    {
      if (error != NULL)
        *error = [self missing:@"token URL"];
      return nil;
    }
  return endpoints;
}

#pragma mark Tokens

- (BOOL)hasFreshToken
{
  NSString *token = [self secretNamed:@"accessToken"], *expires = [self secretNamed:@"expires"];

  return token != nil && (expires == nil || [expires doubleValue] > [[NSDate date] timeIntervalSince1970] + 30);
}

- (BOOL)needsSignIn
{
  NSString *flow = [self settingNamed:@"flow"] ?: OASFlowAuthorizationCode;

  if ([flow isEqualToString:OASFlowClientCredentials] || [flow isEqualToString:OASFlowPassword])
    return NO;
  return ![self hasFreshToken] && [self secretNamed:@"refreshToken"] == nil;
}

/* A token endpoint asked: the answer's fields, or nil and why. */
- (NSDictionary *)requestToken:(NSURL *)URL fields:(NSDictionary *)given transport:(id<OASTransport>)transport error:(NSError **)error
{
  NSMutableDictionary *fields = [given mutableCopy];
  NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:URL];
  NSString *clientId = [self settingNamed:@"clientId"], *secret = [self secretNamed:@"clientSecret"];
  OASExchange *exchange;
  id answer;

  if (clientId != nil && secret != nil && ![[self settingNamed:@"clientAuthentication"] isEqualToString:@"body"])
    {
      NSString *pair = [NSString stringWithFormat:@"%@:%@", OASPercentEncode(clientId, NO), OASPercentEncode(secret, NO)];

      [request setValue:[@"Basic " stringByAppendingString:[OASUTF8(pair) base64EncodedStringWithOptions:0]]
     forHTTPHeaderField:@"Authorization"];
    }
  else
    {
      if (clientId != nil)
        [fields setObject:clientId forKey:@"client_id"];
      if (secret != nil)
        [fields setObject:secret forKey:@"client_secret"];
    }
  [request setHTTPMethod:@"POST"];
  [request setValue:@"application/x-www-form-urlencoded" forHTTPHeaderField:@"Content-Type"];
  [request setValue:@"application/json" forHTTPHeaderField:@"Accept"];
  [request setHTTPBody:OASUTF8(OASFormEncode(fields))];
  exchange = OASSendAndWait(transport, request, nil);
  if ([exchange error] != nil)
    {
      if (error != NULL)
        *error = [exchange error];
      return nil;
    }
  answer = [NSJSONSerialization JSONObjectWithData:[exchange data] ?: [NSData data] options:0 error:NULL];
  if (![answer isKindOfClass:[NSDictionary class]])
    answer = OASQueryFields([[NSString alloc] initWithData:[exchange data] ?: [NSData data] encoding:NSUTF8StringEncoding]);
  if ([answer objectForKey:@"error"] != nil || [[exchange URLResponse] statusCode] >= 400)
    {
      if (error != NULL)
        {
          NSString *why = [answer objectForKey:@"error_description"] ?: [answer objectForKey:@"error"]
            ?: [NSString stringWithFormat:@"status %ld", (long)[[exchange URLResponse] statusCode]];
          NSError *made = OASRuntimeErrorMake(OASRuntimeErrorSignIn, @"%@: the token endpoint refused: %@", [self name], why);
          NSMutableDictionary *info = [[made userInfo] mutableCopy];

          if ([answer objectForKey:@"error"] != nil)
            [info setObject:[answer objectForKey:@"error"] forKey:@"OASOAuthError"];
          *error = [NSError errorWithDomain:[made domain] code:[made code] userInfo:info];
        }
      return nil;
    }
  return answer;
}

- (BOOL)keepTokens:(NSDictionary *)answer error:(NSError **)error
{
  NSString *token = [answer objectForKey:@"access_token"];
  id expiresIn = [answer objectForKey:@"expires_in"];
  NSMutableDictionary *kept = [NSMutableDictionary dictionary];

  if (![token isKindOfClass:[NSString class]] || [token length] == 0)
    {
      if (error != NULL)
        *error = OASRuntimeErrorMake(OASRuntimeErrorSignIn, @"%@: the answer had no access token", [self name]);
      return NO;
    }
  [kept setObject:token forKey:@"accessToken"];
  [kept setObject:([expiresIn respondsToSelector:@selector(doubleValue)] && [expiresIn doubleValue] > 0)
                    ? [NSString stringWithFormat:@"%.0f", [[NSDate date] timeIntervalSince1970] + [expiresIn doubleValue]]
                    : (id)[NSNull null]
           forKey:@"expires"];
  if ([[answer objectForKey:@"refresh_token"] isKindOfClass:[NSString class]])
    [kept setObject:[answer objectForKey:@"refresh_token"] forKey:@"refreshToken"];
  if ([[answer objectForKey:@"id_token"] isKindOfClass:[NSString class]])
    [kept setObject:[answer objectForKey:@"id_token"] forKey:@"idToken"];
  [self setSecrets:kept];
  return YES;
}

- (BOOL)refreshForScheme:(OASAuthScheme *)scheme transport:(id<OASTransport>)transport error:(NSError **)error
{
  NSString *refresh = [self secretNamed:@"refreshToken"];
  NSDictionary *endpoints = [self endpointsForScheme:scheme transport:transport error:error];
  NSDictionary *answer;
  NSError *why = nil;

  if (refresh == nil || endpoints == nil)
    return NO;
  answer = [self requestToken:[endpoints objectForKey:@"refresh"] ?: [endpoints objectForKey:@"token"]
                       fields:@{ @"grant_type" : @"refresh_token", @"refresh_token" : refresh }
                    transport:transport error:&why];
  if (answer == nil)
    {
      if ([[[why userInfo] objectForKey:@"OASOAuthError"] isEqual:@"invalid_grant"])
        [self setSecrets:@{ @"refreshToken" : [NSNull null], @"accessToken" : [NSNull null] }];
      if (error != NULL)
        *error = why;
      return NO;
    }
  return [self keepTokens:answer error:error];
}

/* A token without the user: client credentials, or a user and password. */
- (BOOL)fetchForScheme:(OASAuthScheme *)scheme scopes:(NSArray *)scopes transport:(id<OASTransport>)transport error:(NSError **)error
{
  NSString *flow = [self flowForScheme:scheme];
  NSDictionary *endpoints = [self endpointsForScheme:scheme transport:transport error:error];
  NSMutableDictionary *fields = [NSMutableDictionary dictionary];
  NSArray *all = [self scopesFor:scopes];
  NSDictionary *answer;

  if (endpoints == nil)
    return NO;
  if ([flow isEqualToString:OASFlowClientCredentials])
    [fields setObject:@"client_credentials" forKey:@"grant_type"];
  else if ([flow isEqualToString:OASFlowPassword])
    {
      if ([self settingNamed:@"user"] == nil)
        {
          if (error != NULL)
            *error = [self missing:@"user"];
          return NO;
        }
      [fields setObject:@"password" forKey:@"grant_type"];
      [fields setObject:[self settingNamed:@"user"] forKey:@"username"];
      [fields setObject:[self secretNamed:@"password"] ?: @"" forKey:@"password"];
    }
  else
    {
      if (error != NULL)
        *error = OASRuntimeErrorMake(OASRuntimeErrorSignIn, @"sign in to %@ first", [self name]);
      return NO;
    }
  if ([all count] > 0)
    [fields setObject:[all componentsJoinedByString:@" "] forKey:@"scope"];
  if ([self settingNamed:@"audience"] != nil)
    [fields setObject:[self settingNamed:@"audience"] forKey:@"audience"];
  answer = [self requestToken:[endpoints objectForKey:@"token"] fields:fields transport:transport error:error];
  return answer != nil && [self keepTokens:answer error:error];
}

- (BOOL)authorizeRequest:(NSMutableURLRequest *)request scheme:(OASAuthScheme *)scheme
                  scopes:(NSArray *)scopes transport:(id<OASTransport>)transport error:(NSError **)error
{
  @synchronized(self)
    {
      if (![self hasFreshToken])
        {
          NSError *why = nil;

          if (![self refreshForScheme:scheme transport:transport error:&why]
              && ![self fetchForScheme:scheme scopes:scopes transport:transport error:&why])
            {
              if (error != NULL)
                *error = why;
              return NO;
            }
        }
    }
  [request setValue:[@"Bearer " stringByAppendingString:[self secretNamed:@"accessToken"]] forHTTPHeaderField:@"Authorization"];
  return YES;
}

- (BOOL)shouldRetryRequest:(NSMutableURLRequest *)request afterResponse:(NSHTTPURLResponse *)response
                    scheme:(OASAuthScheme *)scheme scopes:(NSArray *)scopes transport:(id<OASTransport>)transport
{
  BOOL renewed;

  if ([response statusCode] != 401)
    return NO;
  @synchronized(self)
    {
      [self setSecrets:@{ @"accessToken" : [NSNull null] }];
      renewed = [self refreshForScheme:scheme transport:transport error:NULL]
        || [self fetchForScheme:scheme scopes:scopes transport:transport error:NULL];
    }
  if (renewed)
    [request setValue:[@"Bearer " stringByAppendingString:[self secretNamed:@"accessToken"]] forHTTPHeaderField:@"Authorization"];
  return renewed;
}

#pragma mark Signing in

- (void)forgetSecrets
{
  [self setSecrets:@{ @"accessToken" : [NSNull null], @"refreshToken" : [NSNull null], @"expires" : [NSNull null],
                      @"idToken" : [NSNull null] }];
}

- (void)cancelSignIn
{
  @synchronized(self)
    {
      _cancelled = YES;
      [_listener stop];
      _listener = nil;
    }
}

- (BOOL)isCancelled
{
  @synchronized(self)
    {
      return _cancelled;
    }
}

- (void)signInForScheme:(OASAuthScheme *)scheme scopes:(NSArray *)scopes transport:(id<OASTransport>)transport
               delegate:(id<OASSignInDelegate>)delegate done:(void (^)(NSError *))done
{
  @synchronized(self)
    {
      _cancelled = NO;
      [_listener stop];
      _listener = nil;
    }
  dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
    NSError *error = nil;
    NSString *flow = [self flowForScheme:scheme];
    NSDictionary *endpoints = [self endpointsForScheme:scheme transport:transport error:&error];

    if (endpoints == nil)
      done(error);
    else if ([flow isEqualToString:OASFlowAuthorizationCode] || [flow isEqualToString:OASFlowImplicit])
      [self browserSignIn:endpoints flow:flow scopes:scopes transport:transport delegate:delegate done:done];
    else if ([flow isEqualToString:OASFlowDeviceAuthorization])
      done([self deviceSignIn:endpoints scopes:scopes transport:transport delegate:delegate] ? nil : self->_deviceError);
    else
      done([self fetchForScheme:scheme scopes:scopes transport:transport error:&error] ? nil : error);
  });
}

- (void)browserSignIn:(NSDictionary *)endpoints flow:(NSString *)flow scopes:(NSArray *)scopes
            transport:(id<OASTransport>)transport delegate:(id<OASSignInDelegate>)delegate done:(void (^)(NSError *))done
{
  NSURL *authorization = [endpoints objectForKey:@"authorization"];
  NSString *state = OASRandomToken(16), *verifier = OASRandomToken(32);
  BOOL implicit = [flow isEqualToString:OASFlowImplicit];
  NSMutableDictionary *fields = [NSMutableDictionary dictionary];
  NSArray *all = [self scopesFor:scopes];
  __block NSString *redirect = nil;
  __block BOOL finished = NO;
  NSError *error = nil;
  OASLoopbackListener *listener;
  NSString *page;

  void (^finish)(NSError *) = ^(NSError *why) {
    @synchronized(self)
      {
        if (finished)
          return;
        finished = YES;
      }
    done(why);
  };

  if (authorization == nil || [self settingNamed:@"clientId"] == nil)
    {
      finish(authorization == nil ? [self missing:@"authorization URL"] : [self missing:@"client ID"]);
      return;
    }
  if (![delegate respondsToSelector:@selector(credential:openSignInPage:)])
    {
      finish(OASRuntimeErrorMake(OASRuntimeErrorSignIn, @"%@: nothing can open the sign-in page", [self name]));
      return;
    }
  listener = [[OASLoopbackListener alloc] initWithHandler:^NSString *(NSString *target, BOOL *last) {
    NSRange question = [target rangeOfString:@"?"];
    NSString *path = question.location == NSNotFound ? target : [target substringToIndex:question.location];
    NSDictionary *query = question.location == NSNotFound ? @{} : OASQueryFields([target substringFromIndex:NSMaxRange(question)]);
    NSError *why = nil;

    if (implicit && [path isEqualToString:@"/callback"])
      return OASFragmentPage();
    if (![path isEqualToString:@"/callback"] && ![path isEqualToString:@"/fragment"])
      return OASSignInPage(@"Not found.");
    *last = YES;
    if (![[query objectForKey:@"state"] isEqualToString:state])
      why = OASRuntimeErrorMake(OASRuntimeErrorSignIn, @"%@: the sign-in answered for another request", [self name]);
    else if ([query objectForKey:@"error"] != nil)
      why = OASRuntimeErrorMake(OASRuntimeErrorSignIn, @"%@: %@", [self name],
                                [query objectForKey:@"error_description"] ?: [query objectForKey:@"error"]);
    else if (implicit)
      [self keepTokens:query error:&why];
    else
      {
        NSDictionary *answer = [self requestToken:[endpoints objectForKey:@"token"]
                                           fields:@{ @"grant_type" : @"authorization_code",
                                                     @"code" : [query objectForKey:@"code"] ?: @"",
                                                     @"redirect_uri" : redirect,
                                                     @"code_verifier" : verifier }
                                        transport:transport error:&why];

        if (answer != nil)
          [self keepTokens:answer error:&why];
      }
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
      finish(why);
    });
    return OASSignInPage(why ? [why localizedDescription] : @"Signed in. You can close this page.");
  } error:&error];
  if (listener == nil)
    {
      finish(error);
      return;
    }
  @synchronized(self)
    {
      _listener = listener;
    }
  redirect = [NSString stringWithFormat:@"http://127.0.0.1:%u/callback", (unsigned)[listener port]];
  [fields setObject:implicit ? @"token" : @"code" forKey:@"response_type"];
  [fields setObject:[self settingNamed:@"clientId"] forKey:@"client_id"];
  [fields setObject:redirect forKey:@"redirect_uri"];
  [fields setObject:state forKey:@"state"];
  if ([all count] > 0)
    [fields setObject:[all componentsJoinedByString:@" "] forKey:@"scope"];
  if ([self settingNamed:@"audience"] != nil)
    [fields setObject:[self settingNamed:@"audience"] forKey:@"audience"];
  if (!implicit)
    {
      [fields setObject:OASBase64URL(OASSystemDigest(OASDigestSHA256, OASUTF8(verifier))) forKey:@"code_challenge"];
      [fields setObject:@"S256" forKey:@"code_challenge_method"];
    }
  page = [NSString stringWithFormat:@"%@%@%@", [authorization absoluteString],
                   [authorization query] != nil ? @"&" : @"?", OASFormEncode(fields)];
  [delegate credential:self openSignInPage:[NSURL URLWithString:page]];
}

/* RFC 8628: asked for a code, then the token endpoint asked until the
 * user has signed in, the code runs out, or the sign-in is cancelled. */
- (BOOL)deviceSignIn:(NSDictionary *)endpoints scopes:(NSArray *)scopes transport:(id<OASTransport>)transport
            delegate:(id<OASSignInDelegate>)delegate
{
  NSMutableDictionary *fields = [NSMutableDictionary dictionary];
  NSArray *all = [self scopesFor:scopes];
  NSError *error = nil;
  NSDictionary *answer;
  NSString *deviceCode, *verifier = OASRandomToken(32);
  NSTimeInterval interval, deadline;

  _deviceError = nil;
  if ([endpoints objectForKey:@"device"] == nil)
    {
      _deviceError = [self missing:@"device authorization URL"];
      return NO;
    }
  if ([all count] > 0)
    [fields setObject:[all componentsJoinedByString:@" "] forKey:@"scope"];
  if ([self settingNamed:@"audience"] != nil)
    [fields setObject:[self settingNamed:@"audience"] forKey:@"audience"];
  [fields setObject:OASBase64URL(OASSystemDigest(OASDigestSHA256, OASUTF8(verifier))) forKey:@"code_challenge"];
  [fields setObject:@"S256" forKey:@"code_challenge_method"];
  answer = [self requestToken:[endpoints objectForKey:@"device"] fields:fields transport:transport error:&error];
  deviceCode = [answer objectForKey:@"device_code"];
  if (answer == nil || ![deviceCode isKindOfClass:[NSString class]])
    {
      _deviceError = error ?: OASRuntimeErrorMake(OASRuntimeErrorSignIn, @"%@: no device code was given", [self name]);
      return NO;
    }
  if ([delegate respondsToSelector:@selector(credential:showCode:page:completePage:)])
    {
      NSString *complete = [answer objectForKey:@"verification_uri_complete"];

      [delegate credential:self showCode:[answer objectForKey:@"user_code"] ?: @""
                      page:[NSURL URLWithString:[answer objectForKey:@"verification_uri"] ?: @""]
              completePage:complete ? [NSURL URLWithString:complete] : nil];
    }
  interval = [[answer objectForKey:@"interval"] doubleValue] > 0 ? [[answer objectForKey:@"interval"] doubleValue] : 5;
  deadline = [[NSDate date] timeIntervalSince1970] + ([[answer objectForKey:@"expires_in"] doubleValue] > 0
                                                       ? [[answer objectForKey:@"expires_in"] doubleValue] : 600);
  while ([[NSDate date] timeIntervalSince1970] < deadline)
    {
      NSString *oauthError;

      [NSThread sleepForTimeInterval:interval];
      if ([self isCancelled])
        {
          _deviceError = OASRuntimeErrorMake(OASRuntimeErrorSignIn, @"%@: the sign-in was cancelled", [self name]);
          return NO;
        }
      error = nil;
      answer = [self requestToken:[endpoints objectForKey:@"token"]
                           fields:@{ @"grant_type" : @"urn:ietf:params:oauth:grant-type:device_code",
                                     @"device_code" : deviceCode, @"code_verifier" : verifier }
                        transport:transport error:&error];
      if (answer != nil)
        {
          NSError *why = nil;
          BOOL kept = [self keepTokens:answer error:&why];

          _deviceError = why;
          return kept;
        }
      oauthError = [[error userInfo] objectForKey:@"OASOAuthError"];
      if ([oauthError isEqualToString:@"slow_down"])
        interval += 5;
      else if (![oauthError isEqualToString:@"authorization_pending"])
        {
          _deviceError = error;
          return NO;
        }
    }
  _deviceError = OASRuntimeErrorMake(OASRuntimeErrorSignIn, @"%@: the code ran out before the sign-in", [self name]);
  return NO;
}

@end

@implementation OASOpenIDCredential
{
  NSDictionary *_discovery;
  NSURL *_discoveredFrom;
}

+ (NSString *)type { return @"openIdConnect"; }
+ (NSString *)displayName { return @"OpenID Connect"; }
+ (OASCredentialField *)flowField
{
  return OASChoiceField(@"flow", @"Flow", @"How the user signs in: in the browser, with a code entered on another device, or with a password.",
                        @[ OASFlowAuthorizationCode, OASFlowDeviceAuthorization, OASFlowPassword ],
                        @[ @"Authorization code", @"Device code", @"Password" ]);
}

+ (NSArray *)fields
{
  NSMutableArray *fields = [[super fields] mutableCopy];

  [fields insertObject:OASField(@"issuer", @"Issuer", OASCredentialFieldURL, NO,
                                @"The OpenID provider, when the description gives no discovery URL: https://accounts.example.com.")
               atIndex:1];
  return fields;
}

- (BOOL)canServeScheme:(OASAuthScheme *)scheme
{
  return scheme == nil || [scheme type] == OASAuthSchemeOpenIDConnect;
}

- (NSArray *)requiredScopes
{
  return @[ @"openid" ];
}

- (NSString *)flowForScheme:(OASAuthScheme *)scheme
{
  return [self settingNamed:@"flow"] ?: OASFlowAuthorizationCode;
}

- (NSURL *)discoveryURLForScheme:(OASAuthScheme *)scheme
{
  NSString *issuer = [self settingNamed:@"issuer"];

  if ([scheme openIDConnectURL] != nil)
    return [scheme openIDConnectURL];
  if (issuer == nil)
    return nil;
  while ([issuer hasSuffix:@"/"])
    issuer = [issuer substringToIndex:[issuer length] - 1];
  return [NSURL URLWithString:[issuer stringByAppendingString:@"/.well-known/openid-configuration"]];
}

- (NSDictionary *)endpointsForScheme:(OASAuthScheme *)scheme transport:(id<OASTransport>)transport error:(NSError **)error
{
  NSURL *from = [self discoveryURLForScheme:scheme];
  NSDictionary *discovery;
  NSMutableDictionary *endpoints = [NSMutableDictionary dictionary];
  NSDictionary *names = @{ @"authorization" : @"authorization_endpoint", @"token" : @"token_endpoint",
                           @"device" : @"device_authorization_endpoint" };
  NSDictionary *settings = @{ @"authorization" : @"authorizationURL", @"token" : @"tokenURL", @"device" : @"deviceAuthorizationURL" };

  if (from == nil)
    {
      if (error != NULL)
        *error = [self missing:@"issuer"];
      return nil;
    }
  @synchronized(self)
    {
      discovery = [_discoveredFrom isEqual:from] ? _discovery : nil;
    }
  if (discovery == nil)
    {
      OASExchange *exchange = OASSendAndWait(transport, [NSURLRequest requestWithURL:from], nil);

      discovery = [exchange data] ? [NSJSONSerialization JSONObjectWithData:[exchange data] options:0 error:NULL] : nil;
      if (![discovery isKindOfClass:[NSDictionary class]] || [[exchange URLResponse] statusCode] != 200)
        {
          if (error != NULL)
            *error = [exchange error] ?: OASRuntimeErrorMake(OASRuntimeErrorSignIn, @"%@: %@ has no OpenID configuration",
                                                             [self name], from);
          return nil;
        }
      @synchronized(self)
        {
          _discovery = discovery;
          _discoveredFrom = from;
        }
    }
  for (NSString *key in names)
    {
      NSString *value = [self settingNamed:[settings objectForKey:key]] ?: [discovery objectForKey:[names objectForKey:key]];

      if ([value isKindOfClass:[NSString class]])
        [endpoints setObject:[NSURL URLWithString:value] forKey:key];
    }
  if ([endpoints objectForKey:@"token"] == nil)
    {
      if (error != NULL)
        *error = [self missing:@"token endpoint"];
      return nil;
    }
  return endpoints;
}

- (NSDictionary *)claims
{
  NSArray *parts = [[self secretNamed:@"idToken"] componentsSeparatedByString:@"."];
  NSData *payload = [parts count] == 3 ? OASDataFromBase64URL(parts[1]) : nil;
  id claims = payload ? [NSJSONSerialization JSONObjectWithData:payload options:0 error:NULL] : nil;

  return [claims isKindOfClass:[NSDictionary class]] ? claims : nil;
}

@end
