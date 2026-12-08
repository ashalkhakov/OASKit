#import <XCTest/XCTest.h>
#import <OASKit/OASKit.h>

NS_ASSUME_NONNULL_BEGIN

/* A fixture's text (Tests/Fixtures). */
NSString *OASFixtureText(id test, NSString *name);
OASDocument *OASFixtureDocument(id test, NSString *name);

/* The lines of b that are not a's, where both have as many lines; nil
 * when the counts differ. */
NSArray<NSString *> *_Nullable OASChangedLines(NSString *a, NSString *b);

/* Whether two documents hold the same objects with the same values. */
BOOL OASSameTree(OASObject *a, OASObject *b, NSString *_Nullable *_Nullable where);

/* The text, read again, holds what the document holds. */
#define OASAssertRereads(document)                                                                 \
  do {                                                                                             \
    NSError *rereadError = nil;                                                                    \
    OASDocument *reread = [OASDocument documentWithText:[(document) text]                          \
                                                 format:[(document) format] error:&rereadError];   \
    NSString *where = nil;                                                                         \
    XCTAssertNotNil(reread, @"%@\n%@", rereadError, [(document) text]);                            \
    XCTAssertEqual([[reread readingProblems] count], 0u, @"%@", [reread readingProblems]);         \
    XCTAssertTrue(OASSameTree((document), reread, &where), @"differs at %@:\n%@", where,           \
                  [(document) text]);                                                              \
  } while (0)

NS_ASSUME_NONNULL_END
