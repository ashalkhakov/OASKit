#import <AppKit/AppKit.h>
#import <UDCodeKit/UDCodeKit.h>
#import <OASKit/OASKit.h>

NS_ASSUME_NONNULL_BEGIN

@class OASRequestFile;

/* Posted when a service or a credential is added, changed or removed;
 * object: the OASUServices. */
FOUNDATION_EXPORT NSNotificationName const OASUServicesDidChangeNotification;
/* An exchange added to the wire log; object: the OASUServices. */
FOUNDATION_EXPORT NSNotificationName const OASUExchangeLogDidChangeNotification;
/* A request's answer come (or why none did); object: the OASUServices,
 * userInfo OASUAnswerKey: the OASUAnswer. */
FOUNDATION_EXPORT NSNotificationName const OASUAnswerNotification;
FOUNDATION_EXPORT NSString *const OASUAnswerKey;

/* A service the window knows: a description, where it is served, and the
 * credential that fills each of its security schemes. Never a secret. */
@interface OASUService : NSObject
+ (instancetype)serviceNamed:(NSString *)name description:(NSString *)path baseURL:(nullable NSURL *)baseURL
                   inProject:(BOOL)inProject;
@property (nonatomic, copy) NSString *name;
/* The description's path: in the project, or absolute. */
@property (nonatomic, copy) NSString *descriptionPath;
/* Where it is served; nil: the description's first server. */
@property (nonatomic, copy, nullable) NSURL *baseURL;
/* The credentials' names, by security scheme. */
@property (nonatomic, copy) NSDictionary<NSString *, NSString *> *credentialNames;
/* Kept in the project's settings (else the user's). */
@property (nonatomic) BOOL inProject;
@end

/* A request sent, and what came back. */
@interface OASUAnswer : NSObject
@property (nonatomic, readonly, copy) NSString *serviceName;
@property (nonatomic, readonly, copy) NSString *title;
@property (nonatomic, readonly, nullable) NSURLRequest *request;
/* 0: no answer (see failure). */
@property (nonatomic, readonly) NSInteger status;
@property (nonatomic, readonly, copy) NSDictionary<NSString *, NSString *> *headers;
@property (nonatomic, readonly, copy, nullable) NSData *data;
@property (nonatomic, readonly, copy, nullable) NSString *failure;
@property (nonatomic, readonly) NSTimeInterval duration;
/* The body as text: JSON indented, else as it came. */
@property (nonatomic, readonly, copy) NSString *text;
/* 200 OK, 143 ms, 2.1 kB; or why there was no answer. */
@property (nonatomic, readonly, copy) NSString *summary;
@end

/* A UDCode window's services (one of these a window, OASUExtension's) and
 * the user's credentials:
 *
 * - services are the project's, in its .udcode/settings.json
 *   ("openapiServices"), shared with the folder, then the user's (UDCode's
 *   defaults);
 * - credentials are the user's, every project's, as n8n's are: their
 *   settings in UDCode's defaults, their secrets where UDCode keeps
 *   passwords (OASUSecretStore).
 *
 * A request file's request is sent to the service it names, with the
 * credentials its security asks for; its answer goes to the bottom area's
 * Results, every exchange to the Wire Log. */
@interface OASUServices : NSObject <OASClientObserver>

- (instancetype)initWithWorkbench:(id<UDWorkbench>)workbench NS_DESIGNATED_INITIALIZER;
- (instancetype)init NS_UNAVAILABLE;
@property (nonatomic, weak, readonly) id<UDWorkbench> workbench;
/* The extension it is of: its segment of the bottom area. */
@property (nonatomic, weak, nullable) id<UDExtension> extension;
/* What that segment shows, made by the extension (OASUBottomViewController). */
@property (nonatomic, strong, nullable) NSViewController *bottomPane;

/* How requests reach the services; nil: the system's. */
@property (nonatomic, strong, nullable) id<OASTransport> transport;

/* Where credentials' secrets are kept: UDCode's credential store. */
+ (id<OASSecretStoring>)secretStore;
/* Where its credentials' secrets are kept: the class's store unless set. */
@property (nonatomic, strong) id<OASSecretStoring> secretStore;

/* The project's first, then the user's. */
@property (nonatomic, readonly, copy) NSArray<OASUService *> *services;
- (nullable OASUService *)serviceNamed:(NSString *)name;
/* Kept where it says, in place of the one of its name. */
- (void)addService:(OASUService *)service;
- (void)removeService:(OASUService *)service;

@property (nonatomic, readonly, copy) NSArray<OASCredential *> *credentials;
- (nullable OASCredential *)credentialNamed:(NSString *)name;
/* Kept (its settings; its secrets are its store's), in place of the one of
 * its identifier. */
- (void)addCredential:(OASCredential *)credential;
/* Forgotten, its secrets too. */
- (void)removeCredential:(OASCredential *)credential;

/* The file at a path: from the project's folder when it is relative, or
 * from the home folder when no project is open. */
- (NSURL *)URLOfPath:(NSString *)path;
/* The folder a new service of the name is put in: the name, in the
 * project; else beside the file it comes from, or in the home folder. */
- (NSString *)suggestedFolderNamed:(NSString *)name besideURL:(nullable NSURL *)source;
/* Its description's file. */
- (NSURL *)descriptionURLOfService:(OASUService *)service;
/* The first service whose description is the file; nil when none is. */
- (nullable OASUService *)serviceOfDescriptionURL:(NSURL *)url;
/* Its description: the open document's model when it is open (unsaved
 * changes and all), else read from its file. Nil, and why, when it does
 * not read. */
- (nullable OASDocument *)descriptionOfService:(OASUService *)service error:(NSError **)error;
/* What its requests are sent with: its base URL, its schemes, its
 * credentials. */
- (nullable OASClient *)clientOfService:(OASUService *)service error:(NSError **)error;

/* The file's request, titled, sent to its service; NO, and why, when it
 * cannot be made. Its answer is told by OASUAnswerNotification. */
- (BOOL)sendRequestFile:(OASRequestFile *)file title:(NSString *)title error:(NSError **)error;
/* The request as it would be sent: the service's URL, headers and
 * credentials. Nil, and why, when it cannot be made. */
- (nullable NSURLRequest *)URLRequestOfFile:(OASRequestFile *)file error:(NSError **)error;

/* The credential signed in for one of the service's schemes (the scopes its
 * operations ask for); the delegate shows what signing in asks of the
 * user. Done on the main thread. */
- (void)signIn:(OASCredential *)credential service:(OASUService *)service scheme:(NSString *)scheme
      delegate:(nullable id<OASSignInDelegate>)delegate done:(void (^)(NSError *_Nullable error))done;

/* A service made of an import: its description and request files written
 * to the folder (in the project, or absolute), its credentials kept, their
 * secrets in the secret store. Nil, and why, when the name is taken or a
 * file is there already; nothing is written then. */
- (nullable OASUService *)addServiceNamed:(NSString *)name import:(OASImport *)import folder:(NSString *)folder
                                inProject:(BOOL)inProject error:(NSError **)error;
/* A collection's requests (a curl command's) added to a service: the
 * operations its description lacks added to it (in its editor when it is
 * open, as one step), a credential for each of its schemes that has none.
 * Nil, and why, when the description does not read or the requests cannot
 * be described; the description is unchanged then. */
- (nullable OASImport *)addCollection:(OASCollection *)collection toService:(OASUService *)service error:(NSError **)error;
/* A new request to the operation, sent to the service, its required
 * parameters' examples and a sample body in it: untitled, in the window. */
- (void)openNewRequestForOperation:(OASOperation *)operation service:(nullable OASUService *)service;
/* Its request files: the .oasreq files under its description's folder
 * that name it, their paths from there. */
- (NSArray<OASNamedRequest *> *)requestFilesOfService:(OASUService *)service;
/* It as a Postman collection: its description, its request files, its
 * base URL; no secret. Nil, and why, when its description does not read. */
- (nullable NSData *)postmanCollectionOfService:(OASUService *)service error:(NSError **)error;

/* Every exchange with the services, newest first. */
@property (nonatomic, readonly, copy) NSArray<OASExchange *> *exchanges;
- (void)clearExchanges;
/* The last answer, for the Results pane opened later. */
@property (nonatomic, readonly, nullable) OASUAnswer *lastAnswer;

@end

/* An operation as a popup lists it: GET /pets/{id} — getPet. */
@interface OASOperation (OASUChoosing)
- (NSString *)choiceTitle;
@end

NS_ASSUME_NONNULL_END
