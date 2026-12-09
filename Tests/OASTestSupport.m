#import "OASTestSupport.h"

NSString *OASFixtureText(id test, NSString *name)
{
  NSBundle *bundle = [NSBundle bundleForClass:[test class]];
  NSString *folder = [@"Fixtures" stringByAppendingPathComponent:[name stringByDeletingLastPathComponent]];
  NSString *path = [bundle pathForResource:[name lastPathComponent] ofType:nil inDirectory:folder];
  NSData *data = path ? [NSData dataWithContentsOfFile:path] : nil;

  NSCAssert(data != nil, @"no fixture %@ in %@", name, [bundle resourcePath]);
  return [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
}

OASDocument *OASFixtureDocument(id test, NSString *name)
{
  NSError *error = nil;
  OASDocument *document = [OASDocument documentWithText:OASFixtureText(test, name)
                                                 format:[name hasSuffix:@".json"] ? OASFormatJSON : OASFormatYAML
                                                  error:&error];

  NSCAssert(document != nil, @"%@: %@", name, error);
  return document;
}

NSArray *OASChangedLines(NSString *a, NSString *b)
{
  NSArray *linesA = [a componentsSeparatedByString:@"\n"], *linesB = [b componentsSeparatedByString:@"\n"];
  NSMutableArray *changed = [NSMutableArray array];
  NSUInteger i;

  if ([linesA count] != [linesB count])
    return nil;
  for (i = 0; i < [linesA count]; i++)
    if (![[linesA objectAtIndex:i] isEqualToString:[linesB objectAtIndex:i]])
      [changed addObject:[linesB objectAtIndex:i]];
  return changed;
}

static BOOL OASSameValue(id a, id b, NSString *path, NSString **where);

static BOOL OASSameTreeAt(OASObject *a, OASObject *b, NSString *path, NSString **where)
{
  if ([a class] != [b class])
    {
      if (where)
        *where = path;
      return NO;
    }
  if ([a isKindOfClass:[OASSchema class]]
      && !([(OASSchema *)a booleanSchema] == [(OASSchema *)b booleanSchema]
           || [[(OASSchema *)a booleanSchema] isEqual:[(OASSchema *)b booleanSchema]]))
    {
      if (where)
        *where = path;
      return NO;
    }
  for (OASField *field in [[a class] fields])
    {
      id va = [a valueForField:[field name]], vb = [b valueForField:[field name]];
      NSString *at = [NSString stringWithFormat:@"%@/%@", path, [field key]];

      if (va == nil && vb == nil)
        continue;
      if (va == nil || vb == nil)
        {
          if (where)
            *where = at;
          return NO;
        }
      if (![field holdsObjects])
        {
          if (!OASSameValue(va, vb, at, where))
            return NO;
          continue;
        }
      switch ([field kind])
        {
        case OASFieldObject:
          if (!OASSameTreeAt(va, vb, at, where))
            return NO;
          break;
        case OASFieldList:
          {
            NSUInteger i;

            if ([va count] != [vb count])
              {
                if (where)
                  *where = at;
                return NO;
              }
            for (i = 0; i < [va count]; i++)
              if (!OASSameTreeAt([va objectAtIndex:i], [vb objectAtIndex:i], [NSString stringWithFormat:@"%@/%lu", at, (unsigned long)i], where))
                return NO;
          }
          break;
        default:
          {
            OASMap *ma = va, *mb = vb;
            NSUInteger i;

            if (![[ma keys] isEqualToArray:[mb keys]])
              {
                if (where)
                  *where = at;
                return NO;
              }
            for (i = 0; i < [ma count]; i++)
              if (!OASSameTreeAt([[ma objects] objectAtIndex:i], [[mb objects] objectAtIndex:i],
                                 [NSString stringWithFormat:@"%@/%@", at, [[ma keys] objectAtIndex:i]], where))
                return NO;
          }
          break;
        }
    }
  return YES;
}

static BOOL OASSameValue(id a, id b, NSString *path, NSString **where)
{
  if (![a isEqual:b])
    {
      if (where)
        *where = [NSString stringWithFormat:@"%@ (%@ vs %@)", path, a, b];
      return NO;
    }
  return YES;
}

BOOL OASSameTree(OASObject *a, OASObject *b, NSString **where)
{
  return OASSameTreeAt(a, b, @"#", where);
}
