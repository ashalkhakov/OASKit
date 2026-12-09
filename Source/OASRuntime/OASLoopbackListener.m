#import "OASRuntimePrivate.h"
#import "OASRuntimeDefines.h"

#if defined(_WIN32)
#include <winsock2.h>
#include <ws2tcpip.h>
typedef SOCKET OASSocket;
#define OAS_NO_SOCKET INVALID_SOCKET
#define OASCloseSocket closesocket
#else
#include <arpa/inet.h>
#include <netinet/in.h>
#include <sys/select.h>
#include <sys/socket.h>
#include <unistd.h>
typedef int OASSocket;
#define OAS_NO_SOCKET (-1)
#define OASCloseSocket close
#endif

@implementation OASLoopbackListener
{
  OASSocket _socket;
  NSString *(^_handler)(NSString *, BOOL *);
  BOOL _stopped;
}

- (instancetype)initWithHandler:(NSString *(^)(NSString *, BOOL *))handler error:(NSError **)error
{
  struct sockaddr_in address;
  socklen_t length = sizeof address;

  if ((self = [super init]) == nil)
    return nil;
#if defined(_WIN32)
  {
    WSADATA data;

    WSAStartup(MAKEWORD(2, 2), &data);
  }
#endif
  _handler = [handler copy];
  _socket = socket(AF_INET, SOCK_STREAM, 0);
  memset(&address, 0, sizeof address);
  address.sin_family = AF_INET;
  address.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
  address.sin_port = 0;
  if (_socket == OAS_NO_SOCKET || bind(_socket, (struct sockaddr *)&address, sizeof address) != 0
      || listen(_socket, 4) != 0 || getsockname(_socket, (struct sockaddr *)&address, &length) != 0)
    {
      if (_socket != OAS_NO_SOCKET)
        OASCloseSocket(_socket);
      if (error != NULL)
        *error = OASRuntimeErrorMake(OASRuntimeErrorSignIn, @"no port on the loopback address could be listened on");
      return nil;
    }
  _port = ntohs(address.sin_port);
  [NSThread detachNewThreadSelector:@selector(serve) toTarget:self withObject:nil];
  return self;
}

- (BOOL)isStopped
{
  @synchronized(self)
    {
      return _stopped;
    }
}

- (void)stop
{
  @synchronized(self)
    {
      _stopped = YES;
    }
}

/* The request's target: the path and query of its first line. */
static NSString *OASReadTarget(OASSocket client)
{
  NSMutableData *data = [NSMutableData data];
  char buffer[2048];
  NSString *text, *line;
  NSArray *words;

  while ([data length] < 65536)
    {
      long count = recv(client, buffer, sizeof buffer, 0);

      if (count <= 0)
        break;
      [data appendBytes:buffer length:(NSUInteger)count];
      if (strstr([[[NSString alloc] initWithData:data encoding:NSISOLatin1StringEncoding] UTF8String], "\r\n\r\n") != NULL)
        break;
    }
  text = [[NSString alloc] initWithData:data encoding:NSISOLatin1StringEncoding];
  line = [[text componentsSeparatedByString:@"\r\n"] firstObject];
  words = [line componentsSeparatedByString:@" "];
  return [words count] >= 2 ? words[1] : nil;
}

static void OASWriteAll(OASSocket client, NSData *data)
{
  const char *bytes = [data bytes];
  NSUInteger written = 0;

  while (written < [data length])
    {
      long count = send(client, bytes + written, (int)([data length] - written), 0);

      if (count <= 0)
        return;
      written += (NSUInteger)count;
    }
}

- (void)serve
{
  while (![self isStopped])
    {
      @autoreleasepool
        {
          fd_set readable;
          struct timeval wait = { 0, 250000 };
          OASSocket client;
          NSString *target, *page;
          NSData *body;
          BOOL last = NO;

          FD_ZERO(&readable);
          FD_SET(_socket, &readable);
          if (select((int)_socket + 1, &readable, NULL, NULL, &wait) <= 0)
            continue;
          client = accept(_socket, NULL, NULL);
          if (client == OAS_NO_SOCKET)
            continue;
          target = OASReadTarget(client);
          page = target ? _handler(target, &last) : @"";
          body = [page dataUsingEncoding:NSUTF8StringEncoding];
          OASWriteAll(client, [[NSString stringWithFormat:@"HTTP/1.1 200 OK\r\nContent-Type: text/html; charset=utf-8\r\n"
                                                        @"Content-Length: %lu\r\nConnection: close\r\n\r\n",
                                                        (unsigned long)[body length]]
                                dataUsingEncoding:NSUTF8StringEncoding]);
          OASWriteAll(client, body);
          OASCloseSocket(client);
          if (last)
            [self stop];
        }
    }
  OASCloseSocket(_socket);
}

@end
