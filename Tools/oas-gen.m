/* oas-gen: an OpenAPI description's Objective-C client.
 *
 *   oas-gen [-prefix PS] [-name Petstore] -o DIR petstore.yaml
 *
 * Writes DIR/Name.h and DIR/Name.m (Name: -name, else the description's
 * file name up to its first dot), each only when its text changed. A
 * description that does not read, that the validator finds wrong, or that
 * oas-gen cannot generate in full is reported as a compiler reports
 * errors, and nothing is written. */

#import <Foundation/Foundation.h>
#import <OASKit/OASKit.h>

static void Report(NSString *path, NSArray *problems)
{
  for (OASProblem *problem in problems)
    fprintf(stderr, "%s:%s\n", [path fileSystemRepresentation], [[problem description] UTF8String]);
}

static BOOL WriteIfChanged(NSString *text, NSString *path)
{
  NSData *data = [text dataUsingEncoding:NSUTF8StringEncoding];
  NSError *error = nil;

  if ([[NSData dataWithContentsOfFile:path] isEqualToData:data])
    return YES;
  if (![data writeToFile:path options:NSDataWritingAtomic error:&error])
    {
      fprintf(stderr, "oas-gen: %s: %s\n", [path fileSystemRepresentation], [[error localizedDescription] UTF8String]);
      return NO;
    }
  return YES;
}

static int Usage(void)
{
  fprintf(stderr, "usage: oas-gen [-prefix PREFIX] [-name NAME] -o DIRECTORY DESCRIPTION\n");
  return 2;
}

int main(int argc, const char *argv[])
{
  @autoreleasepool
    {
      NSArray *arguments = [[NSProcessInfo processInfo] arguments];
      NSString *prefix = @"", *name = nil, *directory = nil, *path = nil;
      NSMutableArray *errors = [NSMutableArray array];
      OASDocument *document;
      OASGenerator *generator;
      NSError *error = nil;
      NSData *data;
      NSUInteger i;

      for (i = 1; i < [arguments count]; i++)
        {
          NSString *argument = arguments[i];

          if (i + 1 < [arguments count] && [argument isEqualToString:@"-prefix"])
            prefix = arguments[++i];
          else if (i + 1 < [arguments count] && [argument isEqualToString:@"-name"])
            name = arguments[++i];
          else if (i + 1 < [arguments count] && [argument isEqualToString:@"-o"])
            directory = arguments[++i];
          else if (path == nil && ![argument hasPrefix:@"-"])
            path = argument;
          else
            return Usage();
        }
      if (path == nil || directory == nil)
        return Usage();
      if ([name length] == 0)
        name = [[[path lastPathComponent] componentsSeparatedByString:@"."] firstObject];

      data = [NSData dataWithContentsOfFile:path options:0 error:&error];
      document = data ? [OASDocument documentWithData:data error:&error] : nil;
      if (document == nil)
        {
          fprintf(stderr, "%s: error: %s\n", [path fileSystemRepresentation], [[error localizedDescription] UTF8String]);
          return 1;
        }
      for (OASProblem *problem in [[document readingProblems] arrayByAddingObjectsFromArray:[OASValidator problemsInDocument:document]])
        if ([problem severity] == OASProblemError)
          [errors addObject:problem];
      if ([errors count] > 0)
        {
          Report(path, errors);
          return 1;
        }
      generator = [[OASGenerator alloc] initWithDocument:document name:name prefix:prefix];
      if (![generator generate])
        {
          Report(path, [generator problems]);
          return 1;
        }
      if (![[NSFileManager defaultManager] createDirectoryAtPath:directory withIntermediateDirectories:YES attributes:nil error:&error])
        {
          fprintf(stderr, "oas-gen: %s: %s\n", [directory fileSystemRepresentation], [[error localizedDescription] UTF8String]);
          return 1;
        }
      if (!WriteIfChanged([generator header], [directory stringByAppendingPathComponent:[name stringByAppendingPathExtension:@"h"]])
          || !WriteIfChanged([generator implementation], [directory stringByAppendingPathComponent:[name stringByAppendingPathExtension:@"m"]]))
        return 1;
      return 0;
    }
}
