#import "OASTransport.h"
#import "OASRuntimePrivate.h"

NSString *const OASResponseKey = @"OASResponse";
NSString *const OASProblemKey = @"OASProblem";

@implementation OASHTTPResponse

- (NSString *)valueForHeader:(NSString *)name
{
  for (NSString *key in _headers)
    if ([key caseInsensitiveCompare:name] == NSOrderedSame)
      return [_headers objectForKey:key];
  return nil;
}

- (NSString *)contentType
{
  NSString *type = [self valueForHeader:@"Content-Type"];
  NSRange semicolon = [type rangeOfString:@";"];

  if (type == nil)
    return nil;
  if (semicolon.location != NSNotFound)
    type = [type substringToIndex:semicolon.location];
  return [[type stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]] lowercaseString];
}

- (BOOL)isSuccess
{
  return _status >= 200 && _status < 300;
}

- (id)JSONWithError:(NSError **)error
{
  return [NSJSONSerialization JSONObjectWithData:_data ?: [NSData data] options:NSJSONReadingAllowFragments error:error];
}

- (NSError *)statusError
{
  NSMutableDictionary *info = [NSMutableDictionary dictionary];
  NSString *type = [self contentType];
  NSString *message = [NSString stringWithFormat:@"the service answered %ld", (long)_status];

  if (_status >= 200 && _status < 400)
    return nil;
  [info setObject:self forKey:OASResponseKey];
  if ([type isEqualToString:@"application/problem+json"] || [type hasSuffix:@"+json"] || [type isEqualToString:@"application/json"])
    {
      id problem = [self JSONWithError:NULL];

      if ([problem isKindOfClass:[NSDictionary class]])
        {
          id title = [problem objectForKey:@"title"], detail = [problem objectForKey:@"detail"];

          [info setObject:problem forKey:OASProblemKey];
          if ([title isKindOfClass:[NSString class]] && [detail isKindOfClass:[NSString class]])
            message = [NSString stringWithFormat:@"%@: %@ (%ld)", title, detail, (long)_status];
          else if ([title isKindOfClass:[NSString class]] || [detail isKindOfClass:[NSString class]])
            message = [NSString stringWithFormat:@"%@ (%ld)", [title isKindOfClass:[NSString class]] ? title : detail, (long)_status];
        }
    }
  [info setObject:message forKey:NSLocalizedDescriptionKey];
  return [NSError errorWithDomain:OASRuntimeErrorDomain code:OASRuntimeErrorStatus userInfo:info];
}

@end

@implementation OASClientIdentity

- (instancetype)init
{
  [self doesNotRecognizeSelector:_cmd];
  return [self initWithPKCS12:[NSData data] password:nil];
}

- (instancetype)initWithPKCS12:(NSData *)data password:(NSString *)password
{
  if ((self = [super init]) != nil)
    {
      _PKCS12 = [data copy];
      _password = [password copy];
    }
  return self;
}

@end

@implementation OASExchange
{
  id _target;
  SEL _action;
  BOOL _finished;
}

- (instancetype)init
{
  [self doesNotRecognizeSelector:_cmd];
  return [self initWithRequest:[NSURLRequest requestWithURL:[NSURL URLWithString:@"about:blank"]] target:nil action:NULL];
}

- (instancetype)initWithRequest:(NSURLRequest *)request target:(id)target action:(SEL)action
{
  if ((self = [super init]) != nil)
    {
      _request = [request copy];
      _target = target;
      _action = action;
      _started = [NSDate date];
    }
  return self;
}

- (BOOL)isFinished
{
  @synchronized(self)
    {
      return _finished;
    }
}

- (OASHTTPResponse *)response
{
  OASHTTPResponse *response = [[OASHTTPResponse alloc] init];
  NSMutableDictionary *headers = [NSMutableDictionary dictionary];
  NSDictionary *fields = [_URLResponse allHeaderFields];

  for (id key in fields)
    [headers setObject:[[fields objectForKey:key] description] forKey:[key description]];
  [response setStatus:[_URLResponse statusCode]];
  [response setData:_data ?: [NSData data]];
  [response setHeaders:headers];
  [response setURL:[_URLResponse URL]];
  return response;
}

- (void)finish
{
  id target;
  SEL action;

  @synchronized(self)
    {
      if (_finished)
        return;
      _finished = YES;
      _ended = [NSDate date];
      target = _target;
      action = _action;
      _target = nil;
    }
  if (target != nil && action != NULL)
    {
      void (*send)(id, SEL, id) = (void (*)(id, SEL, id))[target methodForSelector:action];

      send(target, action, self);
    }
}

@end

id<OASTransport> OASDefaultTransport(void)
{
  return OASSystemTransport();
}

@interface OASWaiter : NSObject
@property (nonatomic, readonly) NSCondition *condition;
@property (nonatomic) BOOL done;
- (void)exchangeDidFinish:(OASExchange *)exchange;
@end

@implementation OASWaiter

- (instancetype)init
{
  if ((self = [super init]) != nil)
    _condition = [[NSCondition alloc] init];
  return self;
}

- (void)exchangeDidFinish:(OASExchange *)exchange
{
  [_condition lock];
  _done = YES;
  [_condition signal];
  [_condition unlock];
}

@end

OASExchange *OASSendAndWait(id<OASTransport> transport, NSURLRequest *request, OASClientIdentity *identity)
{
  OASWaiter *waiter = [[OASWaiter alloc] init];
  OASExchange *exchange = [[OASExchange alloc] initWithRequest:request target:waiter action:@selector(exchangeDidFinish:)];

  [exchange setIdentity:identity];
  [transport startExchange:exchange];
  [[waiter condition] lock];
  while (![waiter done])
    [[waiter condition] wait];
  [[waiter condition] unlock];
  return exchange;
}
