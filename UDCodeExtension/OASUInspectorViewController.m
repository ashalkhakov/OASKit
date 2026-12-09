#import "OASUInspectorViewController.h"

@interface OASUInspectorViewController ()
@property (nonatomic, readwrite, weak) IBOutlet NSTextField *titleLabel;
@property (nonatomic, readwrite, weak) IBOutlet NSTableView *fieldsTable;
@property (nonatomic, strong) IBOutlet NSTableColumn *textColumn;
@property (nonatomic, strong) IBOutlet NSTableColumn *switchColumn;
@property (nonatomic, readwrite, copy) NSArray<OASField *> *fields;
@end

/* A JSON value as the description holds it: objects as maps, their keys
 * sorted. */
static id OASUDescriptionValue(id json)
{
  if ([json isKindOfClass:[NSDictionary class]])
    {
      NSArray *keys = [[json allKeys] sortedArrayUsingSelector:@selector(compare:)];
      NSMutableArray *objects = [NSMutableArray array];

      for (NSString *key in keys)
        [objects addObject:OASUDescriptionValue([json objectForKey:key])];
      return [OASMap mapWithObjects:objects forKeys:keys];
    }
  if ([json isKindOfClass:[NSArray class]])
    {
      NSMutableArray *items = [NSMutableArray array];

      for (id item in json)
        [items addObject:OASUDescriptionValue(item)];
      return items;
    }
  return json;
}

/* The description's value as NSJSONSerialization takes it. */
static id OASUJSONValue(id value)
{
  if ([value isKindOfClass:[OASMap class]])
    {
      NSMutableDictionary *dictionary = [NSMutableDictionary dictionary];

      [value enumerateKeysAndObjectsUsingBlock:^(id key, id object, BOOL *stop) {
        [dictionary setObject:OASUJSONValue(object) forKey:key];
      }];
      return dictionary;
    }
  if ([value isKindOfClass:[NSArray class]])
    {
      NSMutableArray *items = [NSMutableArray array];

      for (id item in value)
        [items addObject:OASUJSONValue(item)];
      return items;
    }
  return value;
}

@implementation OASUInspectorViewController

- (instancetype)init
{
  if ((self = [super initWithNibName:@"OASUInspector" bundle:[NSBundle bundleForClass:[OASUInspectorViewController class]]]) != nil)
    {
      _fields = @[];
      [self setTitle:@"Element"];
    }
  return self;
}

/* gnustep-gui has no -viewDidLoad. The template columns lend their cells
 * to the value column's rows. */
- (void)loadView
{
  [super loadView];
  [_fieldsTable removeTableColumn:_textColumn];
  [_fieldsTable removeTableColumn:_switchColumn];
  [self reload];
}

- (void)setObject:(OASObject *)object
{
  _object = object;
  [self reload];
}

- (void)reload
{
  NSMutableArray *fields = [NSMutableArray array];
  OASObject *object = _object;

  for (OASField *field in [[object class] fields])
    if (![field holdsObjects])
      [fields addObject:field];
  [self setFields:fields];
  if (![self isViewLoaded])
    return;
  if (object == nil)
    [_titleLabel setStringValue:@"No element chosen"];
  else
    [_titleLabel setStringValue:[NSString stringWithFormat:@"%@ %@", [[object class] kindName], [object label]]];
  [_fieldsTable reloadData];
}

#pragma mark Values as text

- (NSString *)textOfField:(OASField *)field
{
  id value = [_object valueForField:[field name]];
  id json;
  NSData *data;

  if (value == nil)
    return @"";
  switch ([field kind])
    {
    case OASFieldString:
      return value;
    case OASFieldNumber:
    case OASFieldBool:
      return [value description];
    default:
      if ([value isKindOfClass:[NSString class]])
        return value;
      json = OASUJSONValue(value);
      data = [NSJSONSerialization isValidJSONObject:@[ json ]] ? [NSJSONSerialization dataWithJSONObject:@[ json ] options:0 error:NULL] : nil;
      if (data == nil || [data length] < 2)
        return [value description];
      return [[NSString alloc] initWithData:[data subdataWithRange:NSMakeRange(1, [data length] - 2)] encoding:NSUTF8StringEncoding];
    }
}

/* Text as a value of the field's kind; nil for none (empty text) and
 * NSNull's absence told apart by *ok. */
- (id)valueOfText:(NSString *)text field:(OASField *)field ok:(BOOL *)ok
{
  NSString *trimmed = [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
  NSScanner *scanner;
  double number;
  id json;

  *ok = YES;
  if ([trimmed length] == 0)
    return nil;
  switch ([field kind])
    {
    case OASFieldString:
      return text;
    case OASFieldBool:
      if ([@[ @"true", @"yes", @"1" ] containsObject:[trimmed lowercaseString]])
        return @YES;
      if ([@[ @"false", @"no", @"0" ] containsObject:[trimmed lowercaseString]])
        return @NO;
      *ok = NO;
      return nil;
    case OASFieldNumber:
      scanner = [NSScanner scannerWithString:trimmed];
      if ([scanner scanDouble:&number] && [scanner isAtEnd])
        return number == floor(number) && fabs(number) < 1e15 ? @((long long)number) : @(number);
      *ok = NO;
      return nil;
    default:
      json = [NSJSONSerialization JSONObjectWithData:[trimmed dataUsingEncoding:NSUTF8StringEncoding]
                                             options:NSJSONReadingAllowFragments error:NULL];
      return json ? OASUDescriptionValue(json) : text;
    }
}

- (BOOL)setText:(NSString *)text ofField:(OASField *)field
{
  OASObject *object = _object;
  OASEditor *editor = _editor;
  BOOL ok;
  id value = [self valueOfText:text field:field ok:&ok];

  if (!ok || object == nil || editor == nil)
    return NO;
  if ([[self textOfField:field] isEqualToString:text])
    return YES;
  [editor change:[NSString stringWithFormat:@"Change %@", [field key]] block:^{
    [object setValue:value forField:[field name]];
  }];
  return YES;
}

#pragma mark NSTableViewDataSource

- (NSInteger)numberOfRowsInTableView:(NSTableView *)table
{
  return (NSInteger)[_fields count];
}

- (OASField *)fieldAtRow:(NSInteger)row
{
  return row >= 0 && (NSUInteger)row < [_fields count] ? [_fields objectAtIndex:row] : nil;
}

- (id)tableView:(NSTableView *)table objectValueForTableColumn:(NSTableColumn *)column row:(NSInteger)row
{
  OASField *field = [self fieldAtRow:row];

  if (![[column identifier] isEqualToString:@"value"])
    return [field key];
  if ([field kind] == OASFieldBool)
    return @([[_object valueForField:[field name]] boolValue]);
  return [self textOfField:field];
}

- (void)tableView:(NSTableView *)table setObjectValue:(id)value forTableColumn:(NSTableColumn *)column row:(NSInteger)row
{
  OASField *field = [self fieldAtRow:row];
  NSString *text;

  if (field == nil || ![[column identifier] isEqualToString:@"value"])
    return;
  if ([field kind] == OASFieldBool)
    text = [value boolValue] ? @"true" : @"false";
  else
    text = [value isKindOfClass:[NSString class]] ? value : [value description];
  if (![self setText:text ofField:field])
    NSBeep();
}

- (NSCell *)tableView:(NSTableView *)table dataCellForTableColumn:(NSTableColumn *)column row:(NSInteger)row
{
  OASField *field = [self fieldAtRow:row];

  if (column == nil || ![[column identifier] isEqualToString:@"value"])
    return [column dataCell];
  return [field kind] == OASFieldBool ? [_switchColumn dataCell] : [_textColumn dataCell];
}

- (BOOL)tableView:(NSTableView *)table shouldEditTableColumn:(NSTableColumn *)column row:(NSInteger)row
{
  return [[column identifier] isEqualToString:@"value"] && _editor != nil && [self fieldAtRow:row] != nil;
}

@end
