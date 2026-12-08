#import "OASFakeService.h"

@implementation OASFakeAnswer

+ (instancetype)status:(NSInteger)status JSON:(id)JSON
{
  NSData *body = JSON ? [NSJSONSerialization dataWithJSONObject:JSON options:0 error:NULL] : [NSData data];

  return [self status:status headers:@{ @"Content-Type" : @"application/json" } body:body];
}

+ (instancetype)status:(NSInteger)status headers:(NSDictionary *)headers body:(NSData *)body
{
  OASFakeAnswer *answer = [[self alloc] init];

  [answer setStatus:status];
  [answer setHeaders:headers];
  [answer setBody:body ?: [NSData data]];
  return answer;
}

@end

@implementation OASFakeTransport
{
  OASFakeAnswer *(^_answer)(NSURLRequest *, NSUInteger);
  NSMutableArray *_requests;
}

- (instancetype)initWithAnswer:(OASFakeAnswer *(^)(NSURLRequest *, NSUInteger))answer
{
  if ((self = [super init]) != nil)
    {
      _answer = [answer copy];
      _requests = [NSMutableArray array];
    }
  return self;
}

- (NSArray *)requests
{
  @synchronized(self)
    {
      return [_requests copy];
    }
}

- (void)startExchange:(OASExchange *)exchange
{
  NSUInteger index;
  OASFakeAnswer *answer;

  @synchronized(self)
    {
      index = [_requests count];
      [_requests addObject:[exchange request]];
    }
  answer = _answer([exchange request], index);
  [exchange setURLResponse:[[NSHTTPURLResponse alloc] initWithURL:[[exchange request] URL] statusCode:[answer status]
                                                      HTTPVersion:@"HTTP/1.1" headerFields:[answer headers]]];
  [exchange setData:[answer body]];
  [exchange finish];
}

@end

NSDictionary *OASFakeFormFields(NSURLRequest *request)
{
  NSMutableDictionary *fields = [NSMutableDictionary dictionary];
  NSString *body = [[NSString alloc] initWithData:[request HTTPBody] ?: [NSData data] encoding:NSUTF8StringEncoding];

  for (NSArray *pair in OASFormPairs(body))
    [fields setObject:pair[1] forKey:pair[0]];
  return fields;
}
