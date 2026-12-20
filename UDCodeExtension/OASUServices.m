#import "OASUServices.h"
#import "OASUDocument.h"
#import <OASKit/OASRequestFile.h>

NSNotificationName const OASUServicesDidChangeNotification = @"OASUServicesDidChangeNotification";
NSNotificationName const OASUExchangeLogDidChangeNotification = @"OASUExchangeLogDidChangeNotification";
NSNotificationName const OASUAnswerNotification = @"OASUAnswerNotification";
NSString *const OASUAnswerKey = @"OASUAnswer";

/* Where they are kept: the project's settings, the user's defaults. */
static NSString *const OASUSettingsKey = @"openapiServices";
static NSString *const OASUServicesDefaultsKey = @"OASUServices";
static NSString *const OASUCredentialsDefaultsKey = @"OASUCredentials";
/* Credentials' secrets: UDCredentialStore's service, by identifier. */
static NSString *const OASUCredentialService = @"UDCode API Workbench";
/* How many exchanges the wire log keeps. */
static const NSUInteger OASUExchangesKept = 200;

static NSError *OASUServicesError(NSString *message)
{
  return [NSError errorWithDomain:OASErrorDomain code:4 userInfo:@{ NSLocalizedDescriptionKey : message }];
}

/* Credentials' secrets kept where UDCode keeps passwords (the Keychain,
 * the Secret Service, Windows Credential Manager), as JSON. */
@interface OASUSecretStore : NSObject <OASSecretStoring>
@end

@implementation OASUSecretStore

- (NSDictionary *)secretsForAccount:(NSString *)account
{
  NSString *kept = [[UDCredentialStore sharedStore] passwordForService:OASUCredentialService account:account];
  NSData *data = [kept dataUsingEncoding:NSUTF8StringEncoding];
  id secrets = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL] : nil;

  return [secrets isKindOfClass:[NSDictionary class]] ? secrets : nil;
}

- (BOOL)setSecrets:(NSDictionary *)secrets forAccount:(NSString *)account
{
  UDCredentialStore *store = [UDCredentialStore sharedStore];
  NSData *data;

  if ([secrets count] == 0)
    return [store removePasswordForService:OASUCredentialService account:account error:NULL];
  data = [NSJSONSerialization dataWithJSONObject:secrets options:0 error:NULL];
  return data && [store setPassword:[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding]
                         forService:OASUCredentialService account:account error:NULL];
}

@end

#pragma mark - A service

@implementation OASUService

+ (instancetype)serviceNamed:(NSString *)name description:(NSString *)path baseURL:(NSURL *)baseURL inProject:(BOOL)inProject
{
  OASUService *service = [[self alloc] init];

  [service setName:name];
  [service setDescriptionPath:path];
  [service setBaseURL:baseURL];
  [service setInProject:inProject];
  return service;
}

- (instancetype)init
{
  if ((self = [super init]) != nil)
    {
      _name = @"";
      _descriptionPath = @"";
      _credentialNames = @{};
    }
  return self;
}

+ (instancetype)serviceWithPropertyList:(NSDictionary *)plist inProject:(BOOL)inProject
{
  NSString *name = [plist objectForKey:@"name"], *path = [plist objectForKey:@"description"], *URL = [plist objectForKey:@"url"];
  NSDictionary *credentials = [plist objectForKey:@"credentials"];
  OASUService *service;

  if (![name isKindOfClass:[NSString class]] || [name length] == 0 || ![path isKindOfClass:[NSString class]] || [path length] == 0)
    return nil;
  service = [self serviceNamed:name description:path
                       baseURL:[URL isKindOfClass:[NSString class]] && [URL length] ? [NSURL URLWithString:URL] : nil
                     inProject:inProject];
  if ([credentials isKindOfClass:[NSDictionary class]])
    {
      NSMutableDictionary *names = [NSMutableDictionary dictionary];

      for (NSString *scheme in credentials)
        if ([[credentials objectForKey:scheme] isKindOfClass:[NSString class]])
          [names setObject:[credentials objectForKey:scheme] forKey:scheme];
      [service setCredentialNames:names];
    }
  return service;
}

- (NSDictionary *)propertyList
{
  NSMutableDictionary *plist = [NSMutableDictionary dictionaryWithObjectsAndKeys:_name, @"name", _descriptionPath, @"description", nil];

  if (_baseURL)
    [plist setObject:[_baseURL absoluteString] forKey:@"url"];
  if ([_credentialNames count] > 0)
    [plist setObject:_credentialNames forKey:@"credentials"];
  return plist;
}

@end

#pragma mark - An answer

@interface OASUAnswer ()
@property (nonatomic, readwrite, copy) NSString *serviceName;
@property (nonatomic, readwrite, copy) NSString *title;
@property (nonatomic, readwrite, nullable) NSURLRequest *request;
@property (nonatomic, readwrite) NSInteger status;
@property (nonatomic, readwrite, copy) NSDictionary *headers;
@property (nonatomic, readwrite, copy, nullable) NSData *data;
@property (nonatomic, readwrite, copy, nullable) NSString *failure;
@property (nonatomic, readwrite) NSTimeInterval duration;
@end

@implementation OASUAnswer

- (NSString *)text
{
  id json = [_data length] ? [NSJSONSerialization JSONObjectWithData:_data options:NSJSONReadingAllowFragments error:NULL] : nil;
  NSData *pretty = json && [NSJSONSerialization isValidJSONObject:json]
    ? [NSJSONSerialization dataWithJSONObject:json options:NSJSONWritingPrettyPrinted error:NULL] : nil;

  if (pretty != nil)
    return [[NSString alloc] initWithData:pretty encoding:NSUTF8StringEncoding];
  if ([_data length] == 0)
    return @"";
  return [[NSString alloc] initWithData:_data encoding:NSUTF8StringEncoding]
    ?: [NSString stringWithFormat:@"(%lu bytes)", (unsigned long)[_data length]];
}

- (NSString *)summary
{
  NSString *size = [_data length] < 1024 ? [NSString stringWithFormat:@"%lu B", (unsigned long)[_data length]]
                                         : [NSString stringWithFormat:@"%.1f kB", [_data length] / 1024.0];

  if (_status == 0)
    return _failure ?: @"No answer";
  return [NSString stringWithFormat:@"%ld %@, %.0f ms, %@", (long)_status,
                   [[NSHTTPURLResponse localizedStringForStatusCode:_status] capitalizedString], _duration * 1000, size];
}

@end

#pragma mark - The services

@implementation OASUServices
{
  NSMutableArray<OASUService *> *_services;
  NSMutableArray<OASCredential *> *_credentials;
  NSMutableArray<OASExchange *> *_exchanges;
  /* The clients sending, kept until their answers come. */
  NSMutableSet<OASClient *> *_sending;
}

+ (id<OASSecretStoring>)secretStore
{
  static OASUSecretStore *store;
  static dispatch_once_t once;

  dispatch_once(&once, ^{
    store = [[OASUSecretStore alloc] init];
  });
  return store;
}

- (instancetype)initWithWorkbench:(id<UDWorkbench>)workbench
{
  if ((self = [super init]) != nil)
    {
      _workbench = workbench;
      _secretStore = [OASUServices secretStore];
      _exchanges = [NSMutableArray array];
      _sending = [NSMutableSet set];
      [self readKept];
    }
  return self;
}

- (instancetype)init
{
  [self doesNotRecognizeSelector:_cmd];
  return [self initWithWorkbench:(id<UDWorkbench>)[NSNull null]];
}

- (void)changed
{
  [[NSNotificationCenter defaultCenter] postNotificationName:OASUServicesDidChangeNotification object:self];
}

#pragma mark Kept

- (void)readKept
{
  UDProject *project = [_workbench project];
  id fromProject = [[project settings] objectForKey:OASUSettingsKey];
  NSArray *fromUser = [[NSUserDefaults standardUserDefaults] arrayForKey:OASUServicesDefaultsKey] ?: @[];

  _services = [NSMutableArray array];
  for (NSArray *pair in @[ @[ [fromProject isKindOfClass:[NSArray class]] ? fromProject : @[], @YES ], @[ fromUser, @NO ] ])
    for (NSDictionary *entry in pair[0])
      {
        OASUService *service = [entry isKindOfClass:[NSDictionary class]]
          ? [OASUService serviceWithPropertyList:entry inProject:[pair[1] boolValue] && project != nil] : nil;

        if (service != nil && [self serviceNamed:[service name]] == nil)
          [_services addObject:service];
      }
  _credentials = [NSMutableArray array];
  for (NSDictionary *plist in [[NSUserDefaults standardUserDefaults] arrayForKey:OASUCredentialsDefaultsKey] ?: @[])
    {
      OASCredential *credential = [plist isKindOfClass:[NSDictionary class]] ? [OASCredential credentialWithPropertyList:plist] : nil;

      if (credential != nil)
        {
          [credential setSecretStore:_secretStore];
          [_credentials addObject:credential];
        }
    }
}

- (void)writeServices
{
  NSMutableArray *project = [NSMutableArray array], *user = [NSMutableArray array];
  UDProject *folder = [_workbench project];
  NSMutableDictionary *settings;
  id before;

  for (OASUService *service in _services)
    [([service inProject] ? project : user) addObject:[service propertyList]];
  [[NSUserDefaults standardUserDefaults] setObject:user forKey:OASUServicesDefaultsKey];
  if (folder == nil)
    return;
  settings = [[folder settings] mutableCopy] ?: [NSMutableDictionary dictionary];
  before = [settings objectForKey:OASUSettingsKey];
  if ([project count] > 0)
    [settings setObject:project forKey:OASUSettingsKey];
  else
    [settings removeObjectForKey:OASUSettingsKey];
  if ((before != nil || [project count] > 0) && ![before isEqual:[settings objectForKey:OASUSettingsKey]])
    {
      NSError *error = nil;

      if (![folder setSettings:settings error:&error])
        NSLog(@"OASUServices: the project's settings were not written: %@", error);
    }
}

- (void)writeCredentials
{
  NSMutableArray *plists = [NSMutableArray array];

  for (OASCredential *credential in _credentials)
    [plists addObject:[credential propertyList]];
  [[NSUserDefaults standardUserDefaults] setObject:plists forKey:OASUCredentialsDefaultsKey];
}

#pragma mark Services

- (NSArray *)services
{
  return [_services copy];
}

- (OASUService *)serviceNamed:(NSString *)name
{
  for (OASUService *service in _services)
    if ([[service name] isEqualToString:name])
      return service;
  return nil;
}

- (void)addService:(OASUService *)service
{
  OASUService *old = [self serviceNamed:[service name]];

  if ([_workbench project] == nil)
    [service setInProject:NO];
  if (old != nil && old != service)
    [_services replaceObjectAtIndex:[_services indexOfObjectIdenticalTo:old] withObject:service];
  else if (![_services containsObject:service])
    {
      NSUInteger at = [_services count];

      if ([service inProject])
        for (at = 0; at < [_services count] && [[_services objectAtIndex:at] inProject]; at++)
          ;
      [_services insertObject:service atIndex:at];
    }
  [self writeServices];
  [self changed];
}

- (void)removeService:(OASUService *)service
{
  if (![_services containsObject:service])
    return;
  [_services removeObject:service];
  [self writeServices];
  [self changed];
}

#pragma mark Credentials

- (NSArray *)credentials
{
  return [_credentials copy];
}

- (OASCredential *)credentialNamed:(NSString *)name
{
  for (OASCredential *credential in _credentials)
    if ([[credential name] isEqualToString:name])
      return credential;
  return nil;
}

- (void)addCredential:(OASCredential *)credential
{
  NSUInteger i;

  [credential setSecretStore:_secretStore];
  for (i = 0; i < [_credentials count]; i++)
    if ([[_credentials[i] identifier] isEqualToString:[credential identifier]])
      break;
  if (i < [_credentials count])
    [_credentials replaceObjectAtIndex:i withObject:credential];
  else
    [_credentials addObject:credential];
  [self writeCredentials];
  [self changed];
}

- (void)removeCredential:(OASCredential *)credential
{
  if (![_credentials containsObject:credential])
    return;
  [credential forgetSecrets];
  [_credentials removeObject:credential];
  [self writeCredentials];
  [self changed];
}

#pragma mark A service's description and client

- (NSURL *)URLOfPath:(NSString *)path
{
  NSURL *folder = [[_workbench project] folderURL];

  if ([path isAbsolutePath] || [path hasPrefix:@"~"])
    return [NSURL fileURLWithPath:[path stringByExpandingTildeInPath]];
  return [folder ?: [NSURL fileURLWithPath:NSHomeDirectory() isDirectory:YES] URLByAppendingPathComponent:path];
}

- (NSString *)suggestedFolderNamed:(NSString *)name besideURL:(NSURL *)source
{
  NSString *folder;

  if ([_workbench project] != nil)
    return name;
  folder = source ? [[source URLByDeletingLastPathComponent] path] : NSHomeDirectory();
  return [[folder stringByAppendingPathComponent:name] stringByAbbreviatingWithTildeInPath];
}

- (NSURL *)descriptionURLOfService:(OASUService *)service
{
  return [self URLOfPath:[service descriptionPath]];
}

- (OASUService *)serviceOfDescriptionURL:(NSURL *)url
{
  NSString *path = [[[url URLByResolvingSymlinksInPath] URLByStandardizingPath] path];

  for (OASUService *service in [self services])
    if ([[[[[self descriptionURLOfService:service] URLByResolvingSymlinksInPath] URLByStandardizingPath] path] isEqualToString:path])
      return service;
  return nil;
}

- (OASDocument *)descriptionOfService:(OASUService *)service error:(NSError **)error
{
  NSURL *URL = [self descriptionURLOfService:service];
  OASUDocument *open = [OASUDocument openDocumentAtURL:URL];
  NSData *data;

  if (open != nil)
    return [open document];
  data = [NSData dataWithContentsOfURL:URL options:0 error:error];
  return data ? [OASDocument documentWithData:data error:error] : nil;
}

#pragma mark Importing and exporting

/* The path a service keeps for a file: from the project's folder when it
 * is in it, else absolute. */
- (NSString *)keptPathOfURL:(NSURL *)url
{
  NSString *path = [[url URLByStandardizingPath] path];
  NSString *project = [[[[_workbench project] folderURL] URLByStandardizingPath] path];

  if (project != nil && [path hasPrefix:[project stringByAppendingString:@"/"]])
    return [path substringFromIndex:[project length] + 1];
  return path;
}

- (NSString *)unusedCredentialName:(NSString *)name
{
  NSString *candidate = name;
  NSUInteger n = 2;

  while ([self credentialNamed:candidate] != nil)
    candidate = [NSString stringWithFormat:@"%@ %lu", name, (unsigned long)n++];
  return candidate;
}

- (OASUService *)addServiceNamed:(NSString *)name import:(OASImport *)import folder:(NSString *)folder
                       inProject:(BOOL)inProject error:(NSError **)error
{
  NSFileManager *files = [NSFileManager defaultManager];
  NSURL *folderURL = [self URLOfPath:folder];
  NSURL *descriptionURL = [folderURL URLByAppendingPathComponent:[name stringByAppendingPathExtension:
                                                                   [[import document] format] == OASFormatJSON ? @"json" : @"yaml"]];
  NSMutableArray<NSURL *> *targets = [NSMutableArray arrayWithObject:descriptionURL];
  NSMutableDictionary *credentialNames = [NSMutableDictionary dictionary];
  OASUService *service;
  NSUInteger i;

  if ([self serviceNamed:name] != nil)
    {
      if (error != NULL)
        *error = OASUServicesError([NSString stringWithFormat:@"There is a service named %@ already.", name]);
      return nil;
    }
  for (OASNamedRequest *request in [import requests])
    [targets addObject:[folderURL URLByAppendingPathComponent:[request path]]];
  for (NSURL *target in targets)
    if ([files fileExistsAtPath:[target path]])
      {
        if (error != NULL)
          *error = OASUServicesError([NSString stringWithFormat:@"%@ is there already: import into another folder.", [self keptPathOfURL:target]]);
        return nil;
      }
  for (i = 0; i < [targets count]; i++)
    {
      NSURL *target = [targets objectAtIndex:i];
      NSData *data = i == 0 ? [[import document] data]
                            : [[[[[import requests] objectAtIndex:i - 1] file] text] dataUsingEncoding:NSUTF8StringEncoding];

      if (![files createDirectoryAtURL:[target URLByDeletingLastPathComponent] withIntermediateDirectories:YES attributes:nil error:error]
          || ![data writeToURL:target options:NSDataWritingAtomic error:error])
        {
          for (NSUInteger j = 0; j < i; j++)
            [files removeItemAtURL:[targets objectAtIndex:j] error:NULL];
          return nil;
        }
    }
  for (NSString *scheme in [[[import credentials] allKeys] sortedArrayUsingSelector:@selector(compare:)])
    {
      OASCredential *credential = [[import credentials] objectForKey:scheme];

      [credential setName:[self unusedCredentialName:[credential name]]];
      [credential moveSecretsToStore:_secretStore];
      [self addCredential:credential];
      [credentialNames setObject:[credential name] forKey:scheme];
    }
  service = [OASUService serviceNamed:name description:[self keptPathOfURL:descriptionURL] baseURL:nil inProject:inProject];
  [service setCredentialNames:credentialNames];
  [self addService:service];
  return service;
}

- (OASImport *)addCollection:(OASCollection *)collection toService:(OASUService *)service error:(NSError **)error
{
  NSURL *URL = [self descriptionURLOfService:service];
  OASUDocument *open = [OASUDocument openDocumentAtURL:URL];
  OASDocument *current = [self descriptionOfService:service error:error], *trial;
  NSURL *baseURL = [service baseURL] ?: [[[current servers] firstObject] URLWithVariables:nil];
  NSMutableDictionary *credentialNames = [[service credentialNames] mutableCopy];
  __block OASImport *import = nil;
  __block NSError *failure = nil;

  if (current == nil)
    return nil;
  trial = [OASDocument documentWithText:[current text] format:[current format] error:error];
  if (trial == nil || [collection importIntoDocument:trial baseURL:baseURL service:[service name] error:error] == nil)
    return nil;
  if (open != nil)
    [[open editor] change:@"Add Request" block:^{
      import = [collection importIntoDocument:[open document] baseURL:baseURL service:[service name] error:&failure];
    }];
  else
    {
      import = [collection importIntoDocument:current baseURL:baseURL service:[service name] error:&failure];
      if (import != nil && ![[current data] writeToURL:URL options:NSDataWritingAtomic error:&failure])
        import = nil;
    }
  if (import == nil)
    {
      if (error != NULL)
        *error = failure;
      return nil;
    }
  for (NSString *scheme in [[[import credentials] allKeys] sortedArrayUsingSelector:@selector(compare:)])
    {
      OASCredential *credential = [[import credentials] objectForKey:scheme];

      if ([self credentialNamed:[credentialNames objectForKey:scheme] ?: @""] != nil)
        continue;
      [credential setName:[self unusedCredentialName:[credential name]]];
      [credential moveSecretsToStore:_secretStore];
      [self addCredential:credential];
      [credentialNames setObject:[credential name] forKey:scheme];
    }
  if (![credentialNames isEqualToDictionary:[service credentialNames]])
    {
      [service setCredentialNames:credentialNames];
      [self addService:service];
    }
  return import;
}

- (void)openNewRequestForOperation:(OASOperation *)operation service:(OASUService *)service
{
  OASRequestFile *file = [OASRequestFile fileForOperation:operation service:[service name]];

  [_workbench openUntitledDocumentWithText:[file text] languageMode:@"oasreq"
                                      name:[[operation operationId] ?: @"Request" stringByAppendingPathExtension:@"oasreq"]];
}

- (NSArray<OASNamedRequest *> *)requestFilesOfService:(OASUService *)service
{
  NSURL *folder = [[self descriptionURLOfService:service] URLByDeletingLastPathComponent];
  NSString *root = [[folder URLByStandardizingPath] path];
  NSDirectoryEnumerator *walk = [[NSFileManager defaultManager] enumeratorAtURL:folder includingPropertiesForKeys:nil
                                                                       options:NSDirectoryEnumerationSkipsHiddenFiles errorHandler:nil];
  NSMutableArray *requests = [NSMutableArray array];

  for (NSURL *url in walk)
    {
      OASRequestFile *file;
      OASNamedRequest *named;
      NSString *path;

      if (![[[url pathExtension] lowercaseString] isEqualToString:@"oasreq"])
        continue;
      file = [OASRequestFile fileWithData:[NSData dataWithContentsOfURL:url] ?: [NSData data] error:NULL];
      if (file == nil || ![[file serviceName] isEqualToString:[service name]])
        continue;
      path = [[url URLByStandardizingPath] path];
      named = [[OASNamedRequest alloc] init];
      [named setPath:[path hasPrefix:[root stringByAppendingString:@"/"]] ? [path substringFromIndex:[root length] + 1] : [path lastPathComponent]];
      [named setFile:file];
      [requests addObject:named];
    }
  [requests sortUsingDescriptors:@[ [NSSortDescriptor sortDescriptorWithKey:@"path" ascending:YES] ]];
  return requests;
}

- (NSData *)postmanCollectionOfService:(OASUService *)service error:(NSError **)error
{
  OASDocument *document = [self descriptionOfService:service error:error];

  return document ? [document postmanCollectionNamed:[service name] baseURL:[service baseURL] requests:[self requestFilesOfService:service]] : nil;
}

- (OASClient *)clientOfService:(OASUService *)service error:(NSError **)error
{
  OASDocument *document = [self descriptionOfService:service error:error];
  NSURL *baseURL = [service baseURL] ?: [[[document servers] firstObject] URLWithVariables:nil];
  OASService *served;
  OASClient *client;

  if (document == nil)
    return nil;
  if (baseURL == nil || [[baseURL scheme] length] == 0)
    {
      if (error != NULL)
        *error = OASUServicesError([NSString stringWithFormat:@"%@ has no base URL, and its description names no server with one.",
                                                             [service name]]);
      return nil;
    }
  served = [[OASService alloc] initWithBaseURL:baseURL];
  if (_transport != nil)
    [served setTransport:_transport];
  [served setSchemes:[document authSchemes]];
  for (NSString *scheme in [service credentialNames])
    {
      OASCredential *credential = [self credentialNamed:[[service credentialNames] objectForKey:scheme]];

      if (credential != nil)
        [served setCredential:credential forScheme:scheme];
    }
  client = [[OASClient alloc] initWithService:served];
  [client setObserver:self];
  return client;
}

#pragma mark Sending

/* The file's service, client and request; nil, and why, when one is not
 * there. */
- (OASRequest *)requestOfFile:(OASRequestFile *)file service:(OASUService **)service client:(OASClient **)client
                        error:(NSError **)error
{
  OASUService *named = [file serviceName] ? [self serviceNamed:[file serviceName]] : nil;
  OASDocument *document;

  if (named == nil)
    {
      if (error != NULL)
        *error = OASUServicesError([file serviceName] ? [NSString stringWithFormat:@"There is no service %@.", [file serviceName]]
                                                      : @"No service is chosen.");
      return nil;
    }
  document = [self descriptionOfService:named error:error];
  *service = named;
  *client = document ? [self clientOfService:named error:error] : nil;
  return *client ? [file requestIn:document error:error] : nil;
}

- (NSURLRequest *)URLRequestOfFile:(OASRequestFile *)file error:(NSError **)error
{
  OASUService *service = nil;
  OASClient *client = nil;
  OASRequest *request = [self requestOfFile:file service:&service client:&client error:error];

  return request ? [client URLRequestFor:request identity:NULL error:error] : nil;
}

- (BOOL)sendRequestFile:(OASRequestFile *)file title:(NSString *)title error:(NSError **)error
{
  OASUService *service = nil;
  OASClient *client = nil;
  OASRequest *request = [self requestOfFile:file service:&service client:&client error:error];
  NSURLRequest *sent = request ? [client URLRequestFor:request identity:NULL error:NULL] : nil;
  NSDate *started = [NSDate date];
  NSString *serviceName = [service name];

  if (request == nil)
    return NO;
  [_sending addObject:client];
  [client send:request done:^(OASHTTPResponse *response, NSError *failure) {
    dispatch_async(dispatch_get_main_queue(), ^{
      OASUAnswer *answer = [[OASUAnswer alloc] init];

      [answer setServiceName:serviceName];
      [answer setTitle:title];
      [answer setRequest:sent];
      [answer setStatus:[response status]];
      [answer setHeaders:[response headers] ?: @{}];
      [answer setData:[response data]];
      [answer setFailure:response ? nil : [failure localizedDescription] ?: @"No answer"];
      [answer setDuration:-[started timeIntervalSinceNow]];
      self->_lastAnswer = answer;
      [self->_sending removeObject:client];
      [[NSNotificationCenter defaultCenter] postNotificationName:OASUAnswerNotification object:self
                                                        userInfo:@{ OASUAnswerKey : answer }];
      [self showBottomPane];
    });
  }];
  return YES;
}

/* The answers' segment of the bottom area, brought forward. */
- (void)showBottomPane
{
  id<UDExtension> extension = _extension;

  if (extension != nil && _bottomPane != nil)
    [_workbench showBottomAreaViewController:_bottomPane title:@"API" extension:extension];
}

- (void)client:(OASClient *)client didFinishExchange:(OASExchange *)exchange
{
  dispatch_async(dispatch_get_main_queue(), ^{
    [self->_exchanges insertObject:exchange atIndex:0];
    if ([self->_exchanges count] > OASUExchangesKept)
      [self->_exchanges removeLastObject];
    [[NSNotificationCenter defaultCenter] postNotificationName:OASUExchangeLogDidChangeNotification object:self];
  });
}

- (NSArray *)exchanges
{
  return [_exchanges copy];
}

- (void)clearExchanges
{
  [_exchanges removeAllObjects];
  [[NSNotificationCenter defaultCenter] postNotificationName:OASUExchangeLogDidChangeNotification object:self];
}

#pragma mark Signing in

- (void)signIn:(OASCredential *)credential service:(OASUService *)service scheme:(NSString *)scheme
      delegate:(id<OASSignInDelegate>)delegate done:(void (^)(NSError *))done
{
  NSError *error = nil;
  OASDocument *document = [self descriptionOfService:service error:&error];
  OASClient *client = document ? [self clientOfService:service error:&error] : nil;
  NSMutableOrderedSet *scopes = [NSMutableOrderedSet orderedSet];

  if (client == nil)
    {
      done(error);
      return;
    }
  for (OASOperation *operation in [document operations])
    for (NSDictionary *requirement in [operation effectiveSecurity])
      [scopes addObjectsFromArray:[requirement objectForKey:scheme] ?: @[]];
  [credential signInForScheme:[[document authSchemes] objectForKey:scheme] scopes:[scopes array]
                    transport:[[client service] transport] delegate:delegate done:^(NSError *failure) {
    dispatch_async(dispatch_get_main_queue(), ^{
      done(failure);
    });
  }];
}

@end

@implementation OASOperation (OASUChoosing)

- (NSString *)choiceTitle
{
  NSString *title = [NSString stringWithFormat:@"%@ %@", [[self method] uppercaseString], [self path]];

  return [self operationId] ? [NSString stringWithFormat:@"%@ — %@", title, [self operationId]] : title;
}

@end
