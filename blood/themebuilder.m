// Use the same bases, validation and color checks in Settings and local tools.
static NSArray *availableThemes(NSArray *local){
    NSMutableArray *out=local.mutableCopy;
    NSMutableSet *names=[NSMutableSet setWithArray:[local valueForKey:@"name"]];
    for(NSDictionary *entry in [galleryCatalog()[@"palettes"] allValues]){
        if(![names containsObject:entry[@"name"]])[out addObject:entry];
    }
    return [out sortedArrayUsingDescriptors:@[[NSSortDescriptor sortDescriptorWithKey:@"name" ascending:YES]]];
}
static NSDictionary *namedTheme(NSArray *library,NSString *name){
    for(NSDictionary *entry in library)if([entry[@"name"] isEqual:name])return entry;
    return nil;
}
extern bool fullbleed_theme_hex(const char *,size_t);
extern Key fullbleed_contrast(const void *,size_t,const void *,size_t);
Key fullbleed_copy_json(STR(bytes)){return (Key)strndup(bytes,bytesLen);}
static BOOL themeHex(id value){
    return [value isKindOfClass:NSString.class] && fullbleed_theme_hex([value UTF8String],[value lengthOfBytesUsingEncoding:NSUTF8StringEncoding]);
}
static NSArray *themeContrast(NSDictionary *theme){
    NSData *input=[NSJSONSerialization dataWithJSONObject:theme options:0 error:nil];
    NSData *rules=[NSJSONSerialization dataWithJSONObject:galleryCatalog()[@"contrast"] options:0 error:nil];
    char *raw=(char *)fullbleed_contrast(input.bytes,input.length,rules.bytes,rules.length);
    if(!raw)return @[];
    NSArray *checks=json([NSData dataWithBytesNoCopy:raw length:strlen(raw) freeWhenDone:YES]);
    return [checks sortedArrayUsingDescriptors:@[[NSSortDescriptor sortDescriptorWithKey:@"aa" ascending:YES],
        [NSSortDescriptor sortDescriptorWithKey:@"ratio" ascending:YES]]];
}
static NSString *saveTheme(NSDictionary *draft,NSString *name){
    if(!name.length || name.length>80 || [name rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location!=NSNotFound)
        return @"Enter a name between 1 and 80 characters.";
    if([name.lowercaseString isEqual:@"system"] || [[[availableThemes(themes()) valueForKey:@"name"] valueForKey:@"lowercaseString"] containsObject:name.lowercaseString])
        return @"That name is already in use. Choose a different name.";
    NSMutableDictionary *theme=draft.mutableCopy;
    theme[@"name"]=name;
    NSURL *file=[themeFolder URLByAppendingPathComponent:[NSUUID.UUID.UUIDString stringByAppendingString:@".json"]];
    NSError *err=nil;
    NSData *bytes=[NSJSONSerialization dataWithJSONObject:theme options:NSJSONWritingPrettyPrinted|NSJSONWritingSortedKeys error:&err];
    if(![bytes writeToURL:file options:NSDataWritingWithoutOverwriting error:&err])return err.localizedDescription?:@"Could not save theme.";
    return nil;
}

@interface ThemePreview : Form
@property NSDictionary *colors;
@end
@implementation ThemePreview
- (CGFloat)text:(NSString *)text at:(CGFloat)x y:(CGFloat)y key:(NSString *)key font:(NSFont *)font {
    NSDictionary *attributes=@{NSFontAttributeName:font, NSForegroundColorAttributeName:rgb(self.colors[key])};
    [text drawAtPoint:NSMakePoint(x,y) withAttributes:attributes];
    return x+[text sizeWithAttributes:attributes].width;
}
- (void)drawRect:(NSRect)dirty {
    CGFloat w=NSWidth(self.bounds),mid=floor(w*.53),h=NSHeight(self.bounds);
    [[NSBezierPath bezierPathWithRoundedRect:self.bounds xRadius:8 yRadius:8] addClip];
    [rgb(self.colors[@"editor"]) setFill];NSRectFill(self.bounds);
    [rgb(self.colors[@"paper"]) setFill];NSRectFill(NSMakeRect(mid,0,w-mid,h));
    [rgb(self.colors[@"bar"]) setFill];NSRectFill(NSMakeRect(0,0,w,29));
    [rgb(self.colors[@"line"]) setFill];NSRectFill(NSMakeRect(0,28,w,1));NSRectFill(NSMakeRect(mid,29,1,h-29));
    NSFont *mono=[NSFont monospacedSystemFontOfSize:12 weight:NSFontWeightRegular];
    NSFont *regular=[NSFont systemFontOfSize:12 weight:NSFontWeightMedium];
    [self text:@"Field Notes.md" at:12 y:7 key:@"muted" font:regular];
    [rgb(self.colors[@"button"]) setFill];[[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(w-61,5,50,19) xRadius:5 yRadius:5] fill];
    [self text:@"Edit" at:w-47 y:7 key:@"buttonText" font:regular];
    [rgb(self.colors[@"selected"]) setFill];NSRectFill(NSMakeRect(0,37,mid,20));
    [self text:@"# Morning light" at:13 y:40 key:@"accent" font:mono];
    CGFloat x=[self text:@"const " at:13 y:65 key:@"violet" font:mono];
    x=[self text:@"sky = " at:x y:65 key:@"ink" font:mono];
    [self text:@"'rose'" at:x y:65 key:@"green" font:mono];
    x=[self text:@"paint" at:13 y:85 key:@"blue" font:mono];
    x=[self text:@"(sky, " at:x y:85 key:@"ink" font:mono];
    x=[self text:@"42" at:x y:85 key:@"gold" font:mono];
    [self text:@")" at:x y:85 key:@"ink" font:mono];
    [self text:@"Morning light" at:mid+14 y:39 key:@"ink" font:[NSFont boldSystemFontOfSize:19]];
    [rgb(self.colors[@"code"]) setFill];[[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(mid+14,70,w-mid-28,28) xRadius:5 yRadius:5] fill];
    [self text:@"paint(sky, 42)" at:mid+23 y:76 key:@"ink" font:mono];
}
@end

static NSArray *colorGroups(void){
    return @[@[@"editor",@"paper",@"ink",@"accent",@"muted",@"code"],
             @[@"bar",@"panel",@"line",@"hover",@"selected"],
             @[@"violet",@"blue",@"green",@"gold",@"button",@"buttonText"]];
}
static NSArray *colorNames(void){
    return @[@[@"Editor",@"Preview",@"Text",@"Accent",@"Secondary",@"Code block"],
             @[@"Toolbar",@"Sidebar",@"Divider",@"Hover",@"Selection"],
             @[@"Keyword",@"Function",@"String",@"Number",@"Button",@"Button text"]];
}
@interface ThemeBuilder : Form <NSTextFieldDelegate>
@property NSPopUpButton *base;
@property NSButton *pairToggle;
@property ThemePreview *preview;
@property NSSegmentedControl *group;
@property NSMutableDictionary *wells,*fields;
@property NSTextField *feedback;
@property NSButton *save,*review;
@property NSArray *checks;
@property NSPopover *popover;
@end
@implementation ThemeBuilder
- (void)refresh {
    NSMutableDictionary *draft=[self.base.selectedItem.representedObject mutableCopy];
    BOOL valid=YES;
    for(NSString *key in self.wells){
        NSTextField *field=self.fields[key];
        if(!themeHex(field.stringValue)){valid=NO;continue;}
        draft[key]=field.stringValue;
    }
    self.preview.colors=draft;self.preview.needsDisplay=YES;
    self.save.enabled=valid;
    self.checks=themeContrast(draft);
    self.review.enabled=valid;
    NSUInteger issues=0;
    for(NSDictionary *check in self.checks)if(![check[@"aa"] boolValue])issues++;
    self.feedback.textColor=valid?NSColor.secondaryLabelColor:NSColor.systemRedColor;
    self.feedback.stringValue=!valid?@"Enter a hex color like #FF708F.":
        [NSString stringWithFormat:@"WCAG AA  ·  %lu of %lu pairs pass",self.checks.count-issues,self.checks.count];
}
- (void)reviewContrast:(NSButton *)sender {
    NSViewController *controller=[NSViewController new];
    Form *body=[[Form alloc] initWithFrame:NSMakeRect(0,0,388,360)];
    controller.view=body;
    placeControl(body,formLabel(@"WCAG 2.2 contrast",YES),16,21,355);
    NSTextField *info=caption(@"Normal text needs 4.5:1 for AA and 7:1 for AAA. Icons need 3:1 for AA. These checks cover solid palette colors only.");
    info.frame=NSMakeRect(16,38,355,49);[body addSubview:info];
    NSScrollView *scroll=[[NSScrollView alloc] initWithFrame:NSMakeRect(0,91,388,259)];
    scroll.hasVerticalScroller=YES;scroll.drawsBackground=NO;
    Form *rows=[[Form alloc] initWithFrame:NSMakeRect(0,0,369,30*self.checks.count)];
    CGFloat y=15;
    for(NSDictionary *check in self.checks){
        BOOL icon=[check[@"kind"] isEqual:@"icon"],ok=[check[@"aa"] boolValue];
        NSString *fg=check[@"foreground"],*bg=check[@"background"];
        NSTextField *chip=formLabel(icon?@"◆":@"Aa",YES);
        chip.drawsBackground=YES;chip.backgroundColor=rgb(self.preview.colors[bg]);
        chip.textColor=rgb(self.preview.colors[fg]);chip.alignment=NSTextAlignmentCenter;
        chip.accessibilityLabel=icon?@"Icon":@"Text";
        placeControl(rows,chip,16,y,28);
        placeControl(rows,formLabel([NSString stringWithFormat:@"%@ on %@",fg,bg],NO),52,y,178);
        double ratio=[check[@"ratio"] doubleValue];
        placeControl(rows,formLabel([NSString stringWithFormat:@"%.2f:1",floor(ratio*100)/100],NO),231,y,68);
        NSString *grade=!ok?@"Fail":icon?@"AA":[check[@"aaa"] boolValue]?@"AAA":@"AA";
        NSTextField *status=formLabel(grade,YES);
        if(!ok)status.textColor=NSColor.systemRedColor;
        placeControl(rows,status,307,y,60);
        y+=30;
    }
    scroll.documentView=rows;[body addSubview:scroll];
    NSPopover *popover=[NSPopover new];self.popover=popover;popover.contentViewController=controller;
    popover.behavior=NSPopoverBehaviorTransient;
    [popover showRelativeToRect:sender.bounds ofView:sender preferredEdge:NSRectEdgeMaxY];
}
- (void)reset:(id)sender {
    NSDictionary *base=self.base.selectedItem.representedObject;
    for(NSString *key in self.wells){
        [self.fields[key] setTextColor:NSColor.labelColor];[self.wells[key] setColor:rgb(base[key])];[self.fields[key] setStringValue:base[key]];
    }
    self.pairToggle.title=[base[@"dark"] boolValue]?@"Use for dark mode":@"Use for light mode";
    [self refresh];
}
- (void)controlTextDidChange:(NSNotification *)note {
    NSTextField *field=note.object;
    BOOL valid=themeHex(field.stringValue);
    field.textColor=valid?NSColor.labelColor:NSColor.systemRedColor;
    if(valid)[self.wells[field.identifier] setColor:rgb(field.stringValue)];
    [self refresh];
}
- (void)changed:(NSColorWell *)well {
    NSTextField *field=self.fields[well.identifier];
    field.stringValue=hexColor(well.color);field.textColor=NSColor.labelColor;
    [self refresh];
}
- (void)showGroup:(id)sender {
    NSArray *keys=colorGroups()[self.group.selectedSegment];
    for(NSString *key in self.wells)[self.wells[key] superview].hidden=![keys containsObject:key];
}
- (instancetype)initWithWidth:(CGFloat)width themes:(NSArray *)library active:(NSDictionary *)active {
    if(!(self=[super initWithFrame:NSMakeRect(0,0,width,354)]))return nil;
    self.autoresizingMask=NSViewWidthSizable;
    placeControl(self,formLabel(@"Start with",NO),0,23,84);
    NSButton *reset=[NSButton buttonWithTitle:@"Reset" target:self action:@selector(reset:)];
    reset.autoresizingMask=NSViewMinXMargin;
    placeControl(self,reset,width-77,23,77);
    self.base=[[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    self.base.accessibilityLabel=@"Base theme";self.base.target=self;self.base.action=@selector(reset:);
    for(NSDictionary *t in library){
        [self.base addItemWithTitle:t[@"name"]];self.base.lastItem.representedObject=t;
    }
    [self.base selectItemWithTitle:active[@"name"]];
    self.base.autoresizingMask=NSViewWidthSizable;
    placeControl(self,self.base,88,23,width-178);
    self.preview=[[ThemePreview alloc] initWithFrame:NSMakeRect(0,46,width,110)];
    self.preview.autoresizingMask=NSViewWidthSizable;
    [self addSubview:self.preview];
    self.group=[NSSegmentedControl segmentedControlWithLabels:@[@"Basics",@"Interface",@"Syntax & buttons"] trackingMode:NSSegmentSwitchTrackingSelectOne target:self action:@selector(showGroup:)];
    self.group.selectedSegment=0;self.group.autoresizingMask=NSViewWidthSizable;
    self.group.segmentDistribution=NSSegmentDistributionFillEqually;
    placeControl(self,self.group,0,182,width);
    self.wells=[NSMutableDictionary dictionary];self.fields=[NSMutableDictionary dictionary];
    for(int group=0;group<3;group++){
        NSArray *keys=colorGroups()[group];
        for(int i=0;i<keys.count;i++){
            NSString *key=keys[i],*name=colorNames()[group][i];
            Form *cell=[[Form alloc] initWithFrame:NSMakeRect(0,205+i/3*51,142,50)];
            [self addSubview:cell];
            NSTextField *label=caption(name);placeControl(cell,label,0,10,142);
            NSColorWell *well=[NSColorWell colorWellWithStyle:NSColorWellStyleMinimal];
            well.identifier=key;well.accessibilityLabel=name;well.target=self;well.action=@selector(changed:);
            well.frame=NSMakeRect(0,20,26,26);
            [cell addSubview:well];self.wells[key]=well;
            NSTextField *field=[NSTextField new];field.identifier=key;field.delegate=self;
            field.font=[NSFont monospacedSystemFontOfSize:12 weight:NSFontWeightRegular];
            field.bezelStyle=NSTextFieldRoundedBezel;field.accessibilityLabel=[name stringByAppendingString:@" hex"];
            placeControl(cell,field,33,33,102);self.fields[key]=field;
        }
    }
    self.feedback=caption(@"");self.feedback.autoresizingMask=NSViewWidthSizable;
    self.review=[NSButton buttonWithTitle:@"Check Contrast…" target:self action:@selector(reviewContrast:)];
    self.review.autoresizingMask=NSViewMinXMargin;
    placeControl(self,self.review,width-154,330,154);
    self.feedback.frame=NSMakeRect(0,322,width-164,28);[self addSubview:self.feedback];
    self.pairToggle=[NSButton checkboxWithTitle:@"Use for light mode" target:nil action:nil];
    self.pairToggle.state=[appearance isEqual:@"System"]?NSControlStateValueOn:NSControlStateValueOff;
    [self showGroup:nil];[self reset:nil];
    return self;
}
- (void)layout {
    [super layout];
    for(NSArray *group in colorGroups()){
        NSInteger i=0;
        for(NSString *key in group){
            NSView *cell=[self.wells[key] superview];
            [cell setFrameOrigin:NSMakePoint(round((i++%3)*(NSWidth(self.bounds)-135)/2),NSMinY(cell.frame))];
        }
    }
}
@end
