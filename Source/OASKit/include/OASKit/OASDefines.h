#import <Foundation/Foundation.h>

/* What the library exports besides its classes: "export" while it is built
 * as a Windows DLL (the GNUmakefile says so), FOUNDATION_EXPORT's import
 * everywhere else. */
#ifndef OASKIT_EXPORT
#define OASKIT_EXPORT FOUNDATION_EXPORT
#endif
