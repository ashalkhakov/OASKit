#import <Foundation/Foundation.h>

/* What the library exports besides its classes: "export" while it is built
 * as a Windows DLL (the GNUmakefile says so), FOUNDATION_EXPORT's import
 * everywhere else. */
#ifndef OASRUNTIME_EXPORT
#define OASRUNTIME_EXPORT FOUNDATION_EXPORT
#endif

OASRUNTIME_EXPORT NSString *const OASRuntimeErrorDomain;

typedef NS_ENUM(NSInteger, OASRuntimeError) {
  OASRuntimeErrorBadValue = 1,        /* a value the request cannot carry */
  OASRuntimeErrorNoCredential,        /* none of the operation's security can be met */
  OASRuntimeErrorCredential,          /* a credential could not authorize */
  OASRuntimeErrorSignIn,              /* signing in failed or was cancelled */
  OASRuntimeErrorStatus,              /* the service answered with an error status */
  OASRuntimeErrorKey                  /* a key or certificate could not be read */
};
