#import "OASClient.h"
#import <objc/message.h>
#import "OASRuntimePrivate.h"

@implementation OASService
{
  NSMutableDictionary *_credentials;
}

- (instancetype)init
{
  [self doesNotRecognizeSelector:_cmd];
  return [self initWithBaseURL:[NSURL URLWithString:@"about:blank"]];
}

- (instancetype)initWithBaseURL:(NSURL *)baseURL
{
  if ((self = [super init]) != nil)
    {
      _baseURL = [baseURL copy];
      _schemes = @{};
      _headers = @{};
      _credentials = [NSMutableDictionary dictionary];
      _transport = OASDefaultTransport();
    }
  return self;
}

- (void)setCredential:(OASCredential *)credential forScheme:(NSString *)scheme
{
  @synchronized(self)
    {
      if (credential != nil)
        [_credentials setObject:credential forKey:scheme];
      else
        [_credentials removeObjectForKey:scheme];
    }
}

- (OASCredential *)credentialForScheme:(NSString *)scheme
{
  @synchronized(self)
    {
      return [_credentials objectForKey:scheme];
    }
}

- (NSDictionary *)credentials
{
  @synchronized(self)
    {
      return [_credentials copy];
    }
}

@end

/* A credential chosen for a request, with the scheme and scopes it serves. */
@interface OASAuthorization : NSObject
@property (nonatomic, strong) OASCredential *credential;
@property (nonatomic, strong) OASAuthScheme *scheme;
@property (nonatomic, copy) NSArray *scopes;
@end

@implementation OASAuthorization
@end

@implementation OASClient

- (instancetype)init
{
  [self doesNotRecognizeSelector:_cmd];
  return [self initWithService:[[OASService alloc] initWithBaseURL:[NSURL URLWithString:@"about:blank"]]];
}

- (instancetype)initWithService:(OASService *)service
{
  if ((self = [super init]) != nil)
    {
      _service = service;
      _maxRetries = 2;
      _maxRetryDelay = 30;
    }
  return self;
}

/* The credentials of the first requirement all of whose schemes have one
 * that can serve them; nil and why when there is none. */
- (NSArray *)authorizationsFor:(OASRequest *)request error:(NSError **)error
{
  NSMutableArray *unmet = [NSMutableArray array];

  if ([[request security] count] == 0)
    {
      OASCredential *credential = [_service credential];
      OASAuthorization *authorization = [[OASAuthorization alloc] init];

      if (credential == nil)
        return @[];
      [authorization setCredential:credential];
      [authorization setScopes:@[]];
      return @[ authorization ];
    }
  for (NSDictionary *requirement in [request security])
    {
      NSMutableArray *chosen = [NSMutableArray array];
      BOOL met = YES;

      for (NSString *name in [[requirement allKeys] sortedArrayUsingSelector:@selector(compare:)])
        {
          OASAuthScheme *scheme = [[_service schemes] objectForKey:name];
          OASCredential *credential = [_service credentialForScheme:name];
          OASAuthorization *authorization;

          if (scheme == nil || credential == nil || ![credential canServeScheme:scheme])
            {
              met = NO;
              [unmet addObject:name];
              break;
            }
          authorization = [[OASAuthorization alloc] init];
          [authorization setCredential:credential];
          [authorization setScheme:scheme];
          [authorization setScopes:[requirement objectForKey:name] ?: @[]];
          [chosen addObject:authorization];
        }
      if (met)
        return chosen;
    }
  if (error != NULL)
    *error = OASRuntimeErrorMake(OASRuntimeErrorNoCredential, @"%@ needs a credential for %@",
                                 [request operationId] ?: [request path], [unmet componentsJoinedByString:@" or "]);
  return nil;
}

- (NSMutableURLRequest *)URLRequestFor:(OASRequest *)request authorizations:(NSArray **)authorizations
                              identity:(OASClientIdentity **)identity error:(NSError **)error
{
  NSArray *missing = [request missingPathParameters];
  NSArray *chosen;
  NSMutableURLRequest *URLRequest;

  if ([missing count] > 0)
    {
      if (error != NULL)
        *error = OASRuntimeErrorMake(OASRuntimeErrorBadValue, @"%@ needs a value for %@", [request operationId] ?: [request path],
                                     [missing componentsJoinedByString:@", "]);
      return nil;
    }
  chosen = [self authorizationsFor:request error:error];
  if (chosen == nil)
    return nil;
  URLRequest = [request URLRequestWithBaseURL:[_service baseURL]];
  if (URLRequest == nil || [URLRequest URL] == nil)
    {
      if (error != NULL)
        *error = OASRuntimeErrorMake(OASRuntimeErrorBadValue, @"%@ makes no URL against %@", [request path], [_service baseURL]);
      return nil;
    }
  for (NSString *name in [_service headers])
    if ([URLRequest valueForHTTPHeaderField:name] == nil)
      [URLRequest setValue:[[_service headers] objectForKey:name] forHTTPHeaderField:name];
  for (OASAuthorization *authorization in chosen)
    {
      if (![[authorization credential] authorizeRequest:URLRequest scheme:[authorization scheme] scopes:[authorization scopes]
                                              transport:[_service transport] error:error])
        return nil;
      if (identity != NULL && [[authorization credential] clientIdentity] != nil)
        *identity = [[authorization credential] clientIdentity];
    }
  if (authorizations != NULL)
    *authorizations = chosen;
  return URLRequest;
}

- (NSMutableURLRequest *)URLRequestFor:(OASRequest *)request identity:(OASClientIdentity **)identity error:(NSError **)error
{
  return [self URLRequestFor:request authorizations:NULL identity:identity error:error];
}

/* What the authorizations' API keys are called in a request. */
static NSSet *OASHiddenNames(NSArray *authorizations)
{
  NSMutableSet *names = [NSMutableSet set];

  for (OASAuthorization *authorization in authorizations)
    if ([[authorization scheme] type] == OASAuthSchemeAPIKey && [[authorization scheme] name] != nil)
      [names addObject:[[authorization scheme] name]];
  return names;
}

static BOOL OASIsIdempotent(NSString *method)
{
  return [@[ @"GET", @"HEAD", @"OPTIONS", @"PUT", @"DELETE", @"TRACE" ] containsObject:[method uppercaseString]];
}

/* How long Retry-After asks to wait: seconds or an HTTP date; -1 for none. */
static NSTimeInterval OASRetryAfter(OASHTTPResponse *response)
{
  NSString *value = [response valueForHeader:@"Retry-After"];
  NSDateFormatter *formatter;
  NSDate *date;

  if (value == nil)
    return -1;
  if ([[value stringByTrimmingCharactersInSet:[NSCharacterSet decimalDigitCharacterSet]] length] == 0)
    return [value doubleValue];
  formatter = [[NSDateFormatter alloc] init];
  [formatter setLocale:[[NSLocale alloc] initWithLocaleIdentifier:@"en_US_POSIX"]];
  [formatter setTimeZone:[NSTimeZone timeZoneForSecondsFromGMT:0]];
  [formatter setDateFormat:@"EEE, dd MMM yyyy HH:mm:ss 'GMT'"];
  date = [formatter dateFromString:value];
  return date ? MAX(0, [date timeIntervalSinceNow]) : -1;
}

- (OASHTTPResponse *)send:(OASRequest *)request error:(NSError **)error
{
  OASClientIdentity *identity = nil;
  NSArray *authorizations = nil;
  NSMutableURLRequest *URLRequest = [self URLRequestFor:request authorizations:&authorizations identity:&identity error:error];
  NSUInteger attempts = 0;
  BOOL authorizedAgain = NO;

  if (URLRequest == nil)
    return nil;
  for (;;)
    {
      OASExchange *exchange = OASSendAndWait([_service transport], URLRequest, identity);
      OASHTTPResponse *response;
      NSInteger status;
      NSTimeInterval delay;

      [exchange setHiddenNames:OASHiddenNames(authorizations)];
      [_observer client:self didFinishExchange:exchange];
      if ([exchange error] != nil || [exchange URLResponse] == nil)
        {
          if (OASIsIdempotent([URLRequest HTTPMethod]) && attempts < _maxRetries)
            {
              [NSThread sleepForTimeInterval:0.5 * (1 << attempts)];
              attempts++;
              continue;
            }
          if (error != NULL)
            *error = [exchange error] ?: OASRuntimeErrorMake(OASRuntimeErrorStatus, @"%@ got no answer", [[URLRequest URL] host]);
          return nil;
        }
      response = [exchange response];
      status = [response status];
      if (status == 401 && !authorizedAgain)
        {
          BOOL again = NO;

          authorizedAgain = YES;
          for (OASAuthorization *authorization in authorizations)
            if ([[authorization credential] shouldRetryRequest:URLRequest afterResponse:[exchange URLResponse]
                                                        scheme:[authorization scheme] scopes:[authorization scopes]
                                                     transport:[_service transport]])
              again = YES;
          if (again)
            continue;
        }
      if ((status == 429 || status == 503) && attempts < _maxRetries)
        {
          delay = OASRetryAfter(response);
          if (delay < 0)
            delay = 0.5 * (1 << attempts);
          if (delay <= _maxRetryDelay)
            {
              [NSThread sleepForTimeInterval:delay];
              attempts++;
              continue;
            }
        }
      return response;
    }
}

- (id)send:(OASRequest *)request decode:(id (^)(OASHTTPResponse *, NSError **))decode
  response:(OASHTTPResponse **)response error:(NSError **)error
{
  OASHTTPResponse *answer = [self send:request error:error];
  NSError *failure;

  if (response != NULL)
    *response = answer;
  if (answer == nil)
    return nil;
  failure = [answer statusError];
  if (failure != nil)
    {
      if (error != NULL)
        *error = failure;
      return nil;
    }
  return decode ? decode(answer, error) : answer;
}

- (void)send:(OASRequest *)request decode:(id (^)(OASHTTPResponse *, NSError **))decode
        done:(void (^)(id, OASHTTPResponse *, NSError *))done
{
  dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
    NSError *error = nil;
    OASHTTPResponse *response = nil;
    id result = [self send:request decode:decode response:&response error:&error];

    done(result, response, result ? nil : error);
  });
}

- (void)send:(OASRequest *)request decode:(id (^)(OASHTTPResponse *, NSError **))decode target:(id)target action:(SEL)action
{
  [self send:request decode:decode done:^(id result, OASHTTPResponse *response, NSError *error) {
    [self sendResult:result error:error toTarget:target action:action];
  }];
}

- (void)sendResult:(id)result error:(NSError *)error toTarget:(id)target action:(SEL)action
{
  dispatch_async(dispatch_get_main_queue(), ^{
    void (*send)(id, SEL, id, id) = (void (*)(id, SEL, id, id))objc_msgSend;

    send(target, action, result, error);
  });
}

- (void)send:(OASRequest *)request done:(void (^)(OASHTTPResponse *, NSError *))done
{
  dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
    NSError *error = nil;
    OASHTTPResponse *response = [self send:request error:&error];

    done(response, response ? nil : error);
  });
}

@end
