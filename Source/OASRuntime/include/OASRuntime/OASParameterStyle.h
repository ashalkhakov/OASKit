#import <OASRuntime/OASRuntimeDefines.h>

NS_ASSUME_NONNULL_BEGIN

/* Where a parameter goes and how its value is spelled there (OpenAPI 3.1,
 * 4.8.12.4). A value is an NSString, an NSNumber (a boolean as true or
 * false), NSNull, an NSArray of those, or an NSDictionary of them (its keys
 * in sorted order). */
typedef NS_ENUM(NSInteger, OASParameterLocation) {
  OASParameterInPath,
  OASParameterInQuery,
  OASParameterInHeader,
  OASParameterInCookie
};

typedef NS_ENUM(NSInteger, OASParameterStyle) {
  OASParameterStyleDefault,        /* form in the query and cookies, simple in the path and headers */
  OASParameterStyleMatrix,
  OASParameterStyleLabel,
  OASParameterStyleForm,
  OASParameterStyleSimple,
  OASParameterStyleSpaceDelimited,
  OASParameterStylePipeDelimited,
  OASParameterStyleDeepObject
};

/* "path", "query", "header", "cookie"; NO for anything else. */
OASRUNTIME_EXPORT BOOL OASParameterLocationNamed(NSString *name, OASParameterLocation *location);
/* The style a description names; Default for nil, NO for a name that is no style. */
OASRUNTIME_EXPORT BOOL OASParameterStyleNamed(NSString *_Nullable name, OASParameterStyle *style);
/* Whether a location can take a style. */
OASRUNTIME_EXPORT BOOL OASParameterStyleFits(OASParameterStyle style, OASParameterLocation location);

/* A scalar as text: true and false for booleans, the empty string for NSNull. */
OASRUNTIME_EXPORT NSString *OASParameterScalarText(id value);
/* UTF-8 percent-encoded: everything but RFC 3986's unreserved characters,
 * and its reserved ones too when allowReserved. */
OASRUNTIME_EXPORT NSString *OASPercentEncode(NSString *text, BOOL allowReserved);

/* What replaces {name} in the path; nil for a value the style cannot carry. */
OASRUNTIME_EXPORT NSString *_Nullable OASPathParameterText(NSString *name, id value, OASParameterStyle style, BOOL explode);
/* The query's name=value pairs, encoded; nil for a value the style cannot carry. */
OASRUNTIME_EXPORT NSArray<NSString *> *_Nullable OASQueryParameterPairs(NSString *name, id value, OASParameterStyle style,
                                                                        BOOL explode, BOOL allowReserved);
/* A header's value. */
OASRUNTIME_EXPORT NSString *_Nullable OASHeaderParameterText(id value, BOOL explode);
/* A cookie's name=value pairs. */
OASRUNTIME_EXPORT NSArray<NSString *> *_Nullable OASCookieParameterPairs(NSString *name, id value, BOOL explode);

/* Pairs of an application/x-www-form-urlencoded body or query, decoded,
 * in order: each an array of name and value. */
OASRUNTIME_EXPORT NSArray<NSArray<NSString *> *> *OASFormPairs(NSString *_Nullable encoded);

NS_ASSUME_NONNULL_END
