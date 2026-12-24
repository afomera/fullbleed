// Standard macOS preferences window. Changes go through the same Blood model
// as View menu actions and the in-document split handle.
extern Key fullbleed_settings_pages(STR(query));
static NSArray *pages(void){
    static NSArray *all;
    if(!all)all=bloodJSON(fullbleed_settings_pages("",0));
    return all;
}
static NSColor *rgb(NSString *hex) {
    unsigned int v=0;
    if (hex.length==7) [[NSScanner scannerWithString:[hex substringFromIndex:1]] scanHexInt:&v];
    return [NSColor colorWithSRGBRed:(v>>16)/255.0 green:(v>>8&255)/255.0 blue:(v&255)/255.0 alpha:1];
}
static NSString *hexColor(NSColor *c) {
    c=[c colorUsingColorSpace:NSColorSpace.sRGBColorSpace];
    return [NSString stringWithFormat:@"#%02x%02x%02x",(int)round(c.redComponent*255),(int)round(c.greenComponent*255),(int)round(c.blueComponent*255)];
}
@interface Form : NSView @end
@implementation Form
- (BOOL)isFlipped {return YES;}
@end

#include "settingsform.m"
#include "shortcuts.m"
#include "settingsnav.m"

static NSDictionary *galleryCatalog(void);
static NSArray *installPalettes(NSArray *);
static void useThemePair(NSString *,NSString *);

#include "themebuilder.m"

@interface Sample : NSButton
@property NSDictionary *palette;
@property NSArray *pair;
@end
@implementation Sample
- (void)drawRect:(NSRect)r {
    NSRect area=NSInsetRect(self.bounds,4,4);
    NSBezierPath *clip=[NSBezierPath bezierPathWithRoundedRect:area xRadius:8 yRadius:8];
    [NSGraphicsContext saveGraphicsState];
    [clip addClip];
    CGFloat half=NSWidth(area)/2;
    for(int i=0;i<2;i++){
        NSDictionary *t=self.pair?self.pair[i]:self.palette;
        CGFloat x=NSMinX(area)+i*half,y=NSMinY(area);
        [rgb(t[i?@"paper":@"editor"]) setFill];
        NSRectFill(NSMakeRect(x,y,half,NSHeight(area)));
        [rgb(t[@"bar"]) setFill];NSRectFill(NSMakeRect(x,y,half,16));
        [rgb(t[@"line"]) setFill];NSRectFill(NSMakeRect(x,y+15,half,1));
        NSRectFill(NSMakeRect(NSMidX(area),y+16,1,NSHeight(area)-16));
        NSArray *colors=i?@[@"accent",@"muted",@"muted",@"muted"]:@[@"accent",@"violet",@"blue",@"green"];
        for(int k=0;k<4;k++){
            CGFloat width=(half-18)*(k==0?.68:k==3?.58:k==2?.92:1);
            [[rgb(t[colors[k]]) colorWithAlphaComponent:k==0?1:i?.45:.78] setFill];
            [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(x+9,y+24+k*10,width,k?3:5) xRadius:1.5 yRadius:1.5] fill];
        }
    }
    for(int i=0;i<3;i++){
        [@[NSColor.systemRedColor,NSColor.systemYellowColor,NSColor.systemGreenColor][i] setFill];
        [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(12+6*i,10,4,4)] fill];
    }
    [NSGraphicsContext restoreGraphicsState];
    [NSColor.separatorColor setStroke];[clip stroke];
    if([self.title isEqual:appearance] || self.highlighted){
        [NSColor.controlAccentColor setStroke];
        NSBezierPath *ring=[NSBezierPath bezierPathWithRoundedRect:NSInsetRect(self.bounds,1.5,1.5) xRadius:10 yRadius:10];
        ring.lineWidth=2.5;[ring stroke];
    }
}
@end

@interface Settings : NSWindowController
@property SettingsNavigation *nav;
@property NSView *content;
@property NSString *page;
@property SettingsForm *form;
@property NSSegmentedControl *position, *separate;
@property NSSlider *ratioSlider;
@property NSTextField *ratioLabel, *ratioValue;
@property NSButton *balance;
@property NSPopUpButton *themeList;
@property NSArray<NSPopUpButton *> *pairPickers;
@property NSArray *pair;
@property ThemeBuilder *builder;
@property NSTextField *nameField;
@property NSMutableDictionary *controls;
@property NSArray *catalog;
@property NSTextField *feedback;
@end
static Settings *settings;
@implementation Settings
- (void)toggle:(NSString *)key title:(NSString *)title {
    NSSwitch *sw=[NSSwitch new];sw.controlSize=NSControlSizeSmall;
    sw.target=self;sw.action=@selector(change:);sw.identifier=key;
    sw.state=[preferences[key] boolValue]?NSControlStateValueOn:NSControlStateValueOff;
    [self.form setting:title help:nil control:sw width:0];
    self.controls[key]=sw;
}
- (void)change:(NSControl *)sender {
    NSString *key=sender.identifier;
    NSMutableDictionary *p=[preferences mutableCopy];
    if ([key isEqual:@"initial"] || [key isEqual:@"editor"]) p[key]=[(NSPopUpButton *)sender selectedItem].representedObject;
    else if ([sender isKindOfClass:NSPopUpButton.class]) p[key]=@([(NSPopUpButton *)sender selectedItem].tag);
    else p[key]=[(NSSwitch *)sender state]==NSControlStateValueOn?@YES:@NO;
    preferences=p;
    enqueue(@{@"op":@"prefs",@"prefs":p});
}
- (void)positionChanged:(NSSegmentedControl *)sender {
    NSInteger n=sender.selectedSegment;
    if([mode isEqual:@"start"]){
        NSMutableDictionary *p=preferences.mutableCopy;
        p[@"vertical"]=@(n>=2);p[@"reverse"]=@(n==0 || n==2);
        enqueue(@{@"op":@"prefs",@"prefs":p});
    }else enqueue(@{@"op":@[@"left",@"right",@"top",@"bottom"][n]});
}
- (void)separateChanged:(NSSegmentedControl *)sender {
    enqueue(@{@"op":@[@"dock",@"detachWrite",@"detachRead"][sender.selectedSegment]});
}
- (void)resizePanes:(NSControl *)sender {
    NSInteger value=sender==self.balance?50:sender.integerValue;
    self.ratioValue.stringValue=[NSString stringWithFormat:@"%ld%%",(long)value];
    enqueue(@{@"op":@"ratio",@"line":@(value)});
}
- (void)refreshPanes {
    self.ratioLabel.stringValue=[preferences[@"vertical"] boolValue]?@"Editor height":@"Editor width";
    self.ratioSlider.accessibilityLabel=self.ratioLabel.stringValue;
    self.position.selectedSegment=([preferences[@"vertical"] boolValue]?2:0)+([preferences[@"reverse"] boolValue]?0:1);
    self.separate.selectedSegment=[detached isEqual:@"write"]?1:[detached isEqual:@"read"]?2:0;
    self.separate.enabled=![mode isEqual:@"start"];
    NSInteger value=[preferences[@"ratio"] integerValue];
    self.ratioSlider.integerValue=value;
    self.ratioValue.stringValue=[NSString stringWithFormat:@"%ld%%",(long)value];
    self.balance.enabled=value!=50;
}
- (void)openFolder:(id)sender {[NSWorkspace.sharedWorkspace openURL:themeFolder];}
- (void)browseThemes:(id)sender {external([NSURL URLWithString:@"https://fullbleed.app/themes/"]);}
- (void)choose:(NSControl *)control {
    NSString *name=control ? ([control isKindOfClass:Sample.class]?[(Sample *)control title]:self.themeList.titleOfSelectedItem) : appearance;
    if(!name) name=appearance;
    NSArray *list=themes();
    if (![name isEqual:@"System"] && ![[list valueForKey:@"name"] containsObject:name]) name=@"Dark";
    appearance=name;
    enqueue(@{@"op":@"theme",@"text":name,@"themes":list,@"dark":@(dark())});
    [self select:@"Appearance"];
}
- (NSDictionary *)systemTheme:(BOOL)night {
    NSString *name=preferences[night?@"dark_theme":@"light_theme"];
    for(NSDictionary *theme in self.catalog)
        if([name isEqual:theme[@"name"]] && [theme[@"dark"] boolValue]==night)return theme;
    return self.catalog[night?1:0];
}
- (NSDictionary *)active {
    if([appearance isEqual:@"System"])return self.pair[dark()?1:0];
    for (NSDictionary *t in self.catalog) if([appearance isEqual:t[@"name"]]) return t;
    return self.catalog[1];
}
- (void)chooseVariant:(NSPopUpButton *)sender {
    NSDictionary *choice=sender.selectedItem.representedObject;
    if(!choice)return;
    NSString *name=choice[@"name"];
    if(![self.catalog containsObject:choice]){
        name=installPalettes(@[choice]).firstObject;
        if(!name){[self select:@"Appearance"];return;}
    }
    useThemePair(sender.tag?self.pair[0][@"name"]:name,sender.tag?name:self.pair[1][@"name"]);
}
- (NSPopUpButton *)variantPicker:(BOOL)night {
    NSPopUpButton *picker=[[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    picker.tag=night;picker.target=self;picker.action=@selector(chooseVariant:);
    NSDictionary *palettes=galleryCatalog()[@"palettes"];
    NSDictionary *partner=nil;
    for(NSDictionary *family in [galleryCatalog()[@"families"] allValues]){
        if([palettes[family[night?@"light":@"dark"]] isEqual:self.pair[!night]]){
            partner=palettes[family[night?@"dark":@"light"]];break;
        }
    }
    NSMutableArray *choices=[NSMutableArray array];
    for(NSDictionary *t in self.catalog)if([t[@"dark"] boolValue]==night)[choices addObject:t];
    NSArray *stock=[palettes.allValues sortedArrayUsingDescriptors:@[[NSSortDescriptor sortDescriptorWithKey:@"name" ascending:YES]]];
    for(NSDictionary *t in stock)if([t[@"dark"] boolValue]==night && ![choices containsObject:t])[choices addObject:t];
    if(partner && [choices containsObject:partner]){
        [choices removeObject:partner];[choices insertObject:partner atIndex:0];
        [picker.menu addItem:[NSMenuItem sectionHeaderWithTitle:@"Matching theme"]];
    }else partner=nil;
    for(NSDictionary *t in choices){
        NSString *title=t[@"name"];
        if(![self.catalog containsObject:t] && [[self.catalog valueForKey:@"name"] containsObject:title])
            title=[title stringByAppendingString:@" (Gallery)"];
        NSMenuItem *item=[picker.menu addItemWithTitle:title action:nil keyEquivalent:@""];
        item.representedObject=t;
        if([t isEqual:self.pair[night]])[picker selectItem:item];
        if(t==partner)[picker.menu addItem:NSMenuItem.separatorItem];
    }
    [self.form setting:night?@"Dark mode":@"Light mode" help:nil control:picker width:228];
    return picker;
}
- (void)create:(id)sender {
    NSString *name=[self.nameField.stringValue stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if(!self.builder.save.enabled)return;
    NSDictionary *draft=self.builder.preview.colors;
    NSString *problem=saveTheme(draft,name);
    if(problem){self.feedback.stringValue=problem;return;}
    if(self.builder.pairToggle.state==NSControlStateValueOn){
        BOOL night=[draft[@"dark"] boolValue];
        useThemePair(night?self.pair[0][@"name"]:name,night?name:self.pair[1][@"name"]);
    }else{
        appearance=name;
        [self choose:nil];
    }
}
- (void)appearancePage {
    self.catalog=themes();
    self.pair=@[[self systemTheme:NO],[self systemTheme:YES]];
    self.pairPickers=nil;
    NSArray *names=@[@"System",@"Light",@"Dark"];
    if(![names containsObject:appearance])names=[names arrayByAddingObject:appearance];
    CGFloat gap=10,width=floor((settingsWidth-2*margin+gap)/names.count)-gap;
    CGFloat x=(settingsWidth-(width+gap)*names.count+gap)/2;
    for(NSString *name in names){
        Sample *sample=[Sample buttonWithTitle:name target:self action:@selector(choose:)];
        sample.bordered=NO;
        if([name isEqual:@"System"])sample.pair=self.pair;
        else sample.palette=[name isEqual:@"Light"]?self.catalog[0]:[name isEqual:@"Dark"]?self.catalog[1]:self.active;
        sample.frame=NSMakeRect(x,self.form.cursor,width,78);
        sample.autoresizingMask=NSViewMinXMargin|NSViewMaxXMargin;
        sample.accessibilityLabel=name;
        sample.accessibilityValue=[name isEqual:appearance]?@"Selected":@"";
        sample.toolTip=name;
        [self.form addSubview:sample];
        NSTextField *label=formLabel(name,[name isEqual:appearance]);
        label.alignment=NSTextAlignmentCenter;label.lineBreakMode=NSLineBreakByTruncatingTail;
        placeControl(self.form,label,x,self.form.cursor+91,width);
        label.autoresizingMask=sample.autoresizingMask;
        x+=width+gap;
    }
    self.form.cursor+=119;
    [self.form section:@"Theme library"];
    self.themeList=[[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    [self.themeList addItemWithTitle:@"System"];
    [self.themeList addItemsWithTitles:[self.catalog valueForKey:@"name"]];
    [self.themeList selectItemWithTitle:appearance];
    self.themeList.target=self;self.themeList.action=@selector(choose:);
    self.themeList.autoresizingMask=NSViewWidthSizable;
    self.themeList.accessibilityLabel=@"Current theme";
    Form *row=[self.form row:52];
    NSButton *browse=[NSButton buttonWithTitle:@"Browse Themes" target:self action:@selector(browseThemes:)];
    browse.image=[NSImage imageWithSystemSymbolName:@"arrow.up.right" accessibilityDescription:nil];
    browse.imagePosition=NSImageTrailing;
    NSButton *folder=[NSButton buttonWithImage:[NSImage imageWithSystemSymbolName:@"folder" accessibilityDescription:@"Open Themes Folder"] target:self action:@selector(openFolder:)];
    NSButton *reload=[NSButton buttonWithImage:[NSImage imageWithSystemSymbolName:@"arrow.clockwise" accessibilityDescription:@"Reload Themes"] target:self action:@selector(choose:)];
    folder.toolTip=@"Show themes in Finder";reload.toolTip=@"Reload themes from disk";
    CGFloat edge=trailing(row,reload,NSWidth(row.bounds),34);
    edge=trailing(row,folder,edge,34);
    edge=trailing(row,browse,edge,0);
    placeControl(row,self.themeList,0,NSMidY(row.bounds),edge-3);
    if([appearance isEqual:@"System"]){
        self.pairPickers=@[[self variantPicker:NO],[self variantPicker:YES]];
        [self.form note:@"FullBleed switches themes when macOS changes appearance."];
    }

    [self.form section:@"Theme builder"];
    row=[self.form row:354];
    self.builder=[[ThemeBuilder alloc] initWithWidth:NSWidth(row.bounds) themes:availableThemes(self.catalog) active:self.active];
    [row addSubview:self.builder];
    row=[self.form row:52];
    self.nameField=[NSTextField new];self.nameField.placeholderString=@"New theme name";
    self.nameField.autoresizingMask=NSViewWidthSizable;
    self.nameField.accessibilityLabel=@"New theme name";
    self.nameField.target=self;self.nameField.action=@selector(create:);
    self.nameField.bezelStyle=NSTextFieldRoundedBezel;
    NSButton *save=[NSButton buttonWithTitle:@"Save Theme" target:self action:@selector(create:)];
    self.builder.save=save;
    edge=trailing(row,save,NSWidth(row.bounds),0);
    edge=trailing(row,self.builder.pairToggle,edge,160);
    placeControl(row,self.nameField,0,NSMidY(row.bounds),edge-3);
    self.feedback=[self.form note:@"Save a new copy. The original theme stays unchanged."];
}
- (UTType *)markdownType {
    UTType *type=[UTType typeWithFilenameExtension:@"md"];
    if (!type.isDynamic && [type.identifier isEqual:@"net.daringfireball.markdown"]) return type;
    return [UTType typeWithIdentifier:@"net.daringfireball.markdown"];
}
- (void)makeDefault:(NSButton *)sender {
    UTType *type=self.markdownType;
    if (testing || !type) return;
    sender.enabled=NO;
    [NSWorkspace.sharedWorkspace setDefaultApplicationAtURL:NSBundle.mainBundle.bundleURL toOpenContentType:type
        completionHandler:^(NSError *err){
            dispatch_async(dispatch_get_main_queue(),^{
                if ([self.page isEqual:@"General"]) [self select:@"General"];
                if (err && err.code!=NSUserCancelledError) error(err.localizedDescription);
            });
        }];
}
- (void)access:(NSPopUpButton *)sender {
    if (!setAgentAccess(sender.indexOfSelectedItem)) {
        [sender selectItemAtIndex:agentAccess];
        error(@"Couldn’t start local access. Check whether another copy of FullBleed is running.");
        return;
    }
    if (!testing) [defaults setInteger:agentAccess forKey:@"AgentAccess"];
}
- (void)copyCommand:(NSButton *)sender {
    NSString *path=[resources URLByAppendingPathComponent:@"fullbleed"].path;
    NSString *value=path;
    if (sender.tag==1) {
        NSArray *args=agentAccess==2?@[@"mcp",@"--edit"]:@[@"mcp"];
        NSDictionary *config=@{@"mcpServers":@{@"fullbleed":@{@"command":path,@"args":args}}};
        value=[[NSString alloc] initWithData:[NSJSONSerialization dataWithJSONObject:config options:NSJSONWritingPrettyPrinted error:nil] encoding:NSUTF8StringEncoding];
    }
    [NSPasteboard.generalPasteboard clearContents];
    [NSPasteboard.generalPasteboard setString:value forType:NSPasteboardTypeString];
    NSString *label=sender.title;
    if ([label isEqual:@"Copied"]) return;
    sender.title=@"Copied";
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,NSEC_PER_SEC),dispatch_get_main_queue(),^{sender.title=label;});
}
- (void)generalPage {
    [self.form section:@"Documents"];
    [self toggle:@"start_screen" title:@"Show start screen on launch"];
    [self toggle:@"remote_images" title:@"Load remote images automatically"];
    UTType *type=self.markdownType;
    NSURL *app=type?[NSWorkspace.sharedWorkspace URLForApplicationToOpenContentType:type]:nil;
    BOOL ours=[app.URLByResolvingSymlinksInPath isEqual:NSBundle.mainBundle.bundleURL.URLByResolvingSymlinksInPath];
    NSButton *button=[NSButton buttonWithTitle:ours?@"Default Editor":@"Make Default…" target:self action:@selector(makeDefault:)];
    button.enabled=!ours && type!=nil;
    [self.form setting:@"Default Markdown editor" help:@"Open Markdown files from Finder in FullBleed." control:button width:0];

    [self.form section:@"Local agents"];
    NSPopUpButton *access=[[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    [access addItemsWithTitles:@[@"Off",@"Read Only",@"Read & Edit"]];
    [access selectItemAtIndex:agentAccess];access.target=self;access.action=@selector(access:);
    [self.form setting:@"CLI and MCP access" help:nil control:access width:154];
    for(int i=0;i<2;i++){
        NSButton *copy=[NSButton buttonWithTitle:i?@"Copy Path":@"Copy Config" target:self action:@selector(copyCommand:)];
        copy.image=[NSImage imageWithSystemSymbolName:@"doc.on.doc" accessibilityDescription:nil];
        copy.imagePosition=NSImageLeading;copy.tag=i?0:1;
        [self.form setting:i?@"Command-line tool":@"MCP server" help:nil control:copy width:132];
    }
    [self.form note:@"Local tools with access can list tabs and read the active draft, including unsaved text. Read & Edit also lets them switch tabs, change drafts, and save or apply themes. You control when documents are saved."];
}
- (void)editorPage {
    [self.form section:@"Documents"];
    for(NSString *key in @[@"initial",@"editor"]){
        BOOL layout=[key isEqual:@"initial"];
        NSPopUpButton *picker=[[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
        NSArray *titles=layout?@[@"Edit",@"Split",@"Preview"]:@[@"Source",@"Visual"];
        NSArray *values=layout?@[@"edit",@"split",@"read"]:@[@"write",@"visual"];
        [picker addItemsWithTitles:titles];
        for(NSUInteger i=0;i<values.count;i++){
            [picker itemAtIndex:i].representedObject=values[i];
            if([preferences[key] isEqual:values[i]])[picker selectItemAtIndex:i];
        }
        picker.identifier=key;picker.target=self;picker.action=@selector(change:);
        [self.form setting:layout?@"Open documents in":@"Default editor" help:nil control:picker width:154];
    }
    [self toggle:@"tabs" title:@"Open documents in tabs"];

    [self.form section:@"Writing"];
    NSPopUpButton *scale=[[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    for(int n=70;n<=180;n+=10){
        [scale addItemWithTitle:[NSString stringWithFormat:@"%d%%",n]];scale.lastItem.tag=n;
    }
    [scale selectItemWithTag:[preferences[@"zoom"] integerValue]];
    scale.identifier=@"zoom";scale.target=self;scale.action=@selector(change:);
    self.controls[@"zoom"]=scale;
    [self.form setting:@"Text size" help:nil control:scale width:154];
    [self toggle:@"numbers" title:@"Show line numbers in Source"];
    [self toggle:@"code_numbers" title:@"Show line numbers in code blocks"];
    [self toggle:@"wrap" title:@"Wrap long lines"];
    [self toggle:@"current" title:@"Highlight the current line"];
    [self toggle:@"slash" title:@"Enable slash commands in Source and Visual"];
}
- (void)panesPage {
    [self.form section:@"Split view"];
    self.position=[NSSegmentedControl segmentedControlWithLabels:@[@"Left",@"Right",@"Top",@"Bottom"]
        trackingMode:NSSegmentSwitchTrackingSelectOne target:self action:@selector(positionChanged:)];
    for(int i=0;i<4;i++){
        NSString *sym=[NSString stringWithFormat:@"rectangle.%@half.filled",[[self.position labelForSegment:i] lowercaseString]];
        [self.position setImage:[NSImage imageWithSystemSymbolName:sym accessibilityDescription:nil] forSegment:i];
        [self.position setImageScaling:NSImageScaleProportionallyDown forSegment:i];
    }
    self.position.segmentDistribution=NSSegmentDistributionFillEqually;
    [self.form setting:@"Preview position" help:nil control:self.position width:340];
    Form *row=[self.form row:46];
    self.ratioLabel=formLabel(@"Editor width",NO);
    placeControl(row,self.ratioLabel,0,NSMidY(row.bounds),120);
    self.balance=[NSButton buttonWithTitle:@"Balance" target:self action:@selector(resizePanes:)];
    CGFloat right=trailing(row,self.balance,NSWidth(row.bounds),0);
    self.ratioValue=formLabel(@"50%",NO);
    self.ratioValue.font=[NSFont monospacedDigitSystemFontOfSize:12 weight:NSFontWeightRegular];
    self.ratioValue.textColor=NSColor.secondaryLabelColor;
    self.ratioValue.alignment=NSTextAlignmentRight;
    right=trailing(row,self.ratioValue,right,38);
    self.ratioSlider=[NSSlider sliderWithValue:50 minValue:20 maxValue:80 target:self action:@selector(resizePanes:)];
    self.ratioSlider.autoresizingMask=NSViewWidthSizable;
    self.ratioSlider.continuous=YES;
    placeControl(row,self.ratioSlider,146,NSMidY(row.bounds),right-146);
    [self toggle:@"sync" title:@"Synchronize scrolling"];
    [self.form note:@"Drag the grip to move Preview. Double-click the divider to balance the panes."];
    [self.form section:@"Windows"];
    self.separate=[NSSegmentedControl segmentedControlWithLabels:@[@"None",@"Editor",@"Preview"]
        trackingMode:NSSegmentSwitchTrackingSelectOne target:self action:@selector(separateChanged:)];
    self.separate.segmentDistribution=NSSegmentDistributionFillEqually;
    [self.form setting:@"Open in a separate window" help:nil control:self.separate width:243];
    [self.form note:[mode isEqual:@"start"]?@"Open a document to move a pane to a separate window.":
        @"Close the separate window to bring the panes back together."];
    [self refreshPanes];
}
- (void)select:(NSString *)page {
    self.page=page;
    self.window.title=page;
    [self.nav highlight:page];
    self.controls=[NSMutableDictionary dictionary];
    self.form=[SettingsForm new];
    NSView *content=self.form;
    if ([page isEqual:@"Appearance"]) [self appearancePage];
    else if ([page isEqual:@"General"]) [self generalPage];
    else if ([page isEqual:@"Editor"]) [self editorPage];
    else if ([page isEqual:@"Shortcuts"]) content=[[ShortcutPane alloc] initWithFrame:NSMakeRect(0,0,settingsWidth,480)];
    else [self panesPage];
    if(content==self.form)[content setFrameSize:NSMakeSize(settingsWidth,self.form.cursor+22)];

    NSScrollView *scroll=self.nav.detail;
    self.content=content;
    BOOL shortcuts=[content isKindOfClass:ShortcutPane.class];
    SettingsDocument *doc=[[SettingsDocument alloc] initWithFrame:NSMakeRect(0,0,scroll.contentSize.width,shortcuts?scroll.contentSize.height:NSHeight(content.frame))];
    doc.page=content;
    [doc addSubview:content];
    doc.autoresizingMask=NSViewWidthSizable|(shortcuts?NSViewHeightSizable:0);
    scroll.documentView=doc;
    [doc scrollPoint:NSZeroPoint];
    doc.needsLayout=YES;
    [self.window recalculateKeyViewLoop];
    if(shortcuts && self.window.firstResponder!=self.nav.table)[self.window makeFirstResponder:((ShortcutPane *)content).search];

}
@end

static void updateSettings(void) {
    if(!settings.window.isVisible) return;
    if ([settings.page isEqual:@"Panes"]) {
        if(settings.separate.enabled==[mode isEqual:@"start"])[settings select:@"Panes"];
        else [settings refreshPanes];
    } else if ([settings.page isEqual:@"Appearance"]) {
        if(![settings.themeList.titleOfSelectedItem isEqual:appearance] ||
           ([appearance isEqual:@"System"] && (![settings.pair[0][@"name"] isEqual:preferences[@"light_theme"]] ||
                                               ![settings.pair[1][@"name"] isEqual:preferences[@"dark_theme"]])))
            [settings select:@"Appearance"];
    }
    for (NSString *key in settings.controls){
        NSControl *control=settings.controls[key];
        if([control isKindOfClass:NSPopUpButton.class])[(NSPopUpButton *)control selectItemWithTag:[preferences[key] integerValue]];
        else [(NSSwitch *)control setState:[preferences[key] boolValue]?NSControlStateValueOn:NSControlStateValueOff];
    }
}
static void showSettings(void) {
    if (!settings) {
        NSWindow *w=[[NSWindow alloc] initWithContentRect:NSMakeRect(0,0,784,510)
            styleMask:NSWindowStyleMaskTitled|NSWindowStyleMaskClosable|NSWindowStyleMaskResizable|NSWindowStyleMaskFullSizeContentView backing:NSBackingStoreBuffered defer:NO];
        w.releasedWhenClosed=NO;
        settings=[[Settings alloc] initWithWindow:w];
        settings.page=@"General";
        settings.nav=[SettingsNavigation new];
        settings.nav.onSelect=^(NSString *page){if(![settings.page isEqual:page])[settings select:page];};
        [settings.nav install:w];
        [w center];
        if (testing) [w setFrameOrigin:NSMakePoint(-5000,-3000)];
        else [w setFrameAutosaveName:@"FullBleedSettingsWindow"];
    }
    settings.window.appearance=window.appearance;
    if(!settings.window.visible){
        settings.nav.search.stringValue=@"";
        [settings.nav filter];
        [settings select:settings.page];
    }
    [settings showWindow:nil];
}
static BOOL closeSettings(void) {
    if(!settings.window.isKeyWindow) return NO;
    [settings close];return YES;
}
static BOOL searchSettings(void) {
    if(!settings.window.isKeyWindow) return NO;
    [settings.nav.search selectText:nil];
    return YES;
}
static void testBindings(NSString *op) {
    ShortcutPane *pane=(ShortcutPane *)settings.content;
    NSButton *button=pane.buttons[@"read"];
    if (!button) {fprintf(stderr,"TEST FAIL Shortcut list missing Preview\n");return;}
    if ([op isEqual:@"checkBindings"]) {
        pane.search.stringValue=@"Preview";[pane rebuild:NO];
        if (!pane.buttons[@"read"] || pane.buttons[@"newTab"]) {fprintf(stderr,"TEST FAIL Shortcut filtering\n");return;}
        pane.search.stringValue=@"";[pane rebuild:NO];
        [pane.buttons[@"read"] performClick:nil];
        for (NSString *key in @[@"s",@"j"]) {
            NSEvent *event=[NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint modifierFlags:NSEventModifierFlagCommand
                timestamp:0 windowNumber:settings.window.windowNumber context:nil characters:key charactersIgnoringModifiers:key
                isARepeat:NO keyCode:[key isEqual:@"s"]?1:38];
            [NSApp sendEvent:event];
            if ([key isEqual:@"s"] && (![pane.hint.stringValue containsString:@"Save"] || customKeys.count))
                fprintf(stderr,"TEST FAIL Conflict detection\n");
        }
        loadBindings();
        if (![customKeys[@"read"] isEqual:binding(@"j",NSEventModifierFlagCommand)] ||
            ![currentKey(commands[button.tag]) isEqual:customKeys[@"read"]])
            fprintf(stderr,"TEST FAIL Shortcut restore from defaults\n");
    } else {
        [pane begin:button];
        [pane capture:[NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint modifierFlags:0 timestamp:0
            windowNumber:settings.window.windowNumber context:nil characters:@"\x7f" charactersIgnoringModifiers:@"\x7f" isARepeat:NO keyCode:51]];
        if (commands[button.tag].keyEquivalent.length) fprintf(stderr,"TEST FAIL Clear shortcut\n");
        [pane resetOne:button];
        if (![currentKey(commands[button.tag]) isEqual:factoryKeys[@"read"]] || customKeys.count)
            fprintf(stderr,"TEST FAIL Restore default shortcut\n");
    }
}
static void testSettings(NSString *op) {
    if ([op isEqual:@"checkBindings"] || [op isEqual:@"resetBindings"]) {testBindings(op);return;}
    if ([op isEqual:@"open"]) {
        NSEvent *event=[NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint modifierFlags:NSEventModifierFlagCommand
            timestamp:0 windowNumber:window.windowNumber context:nil characters:@"," charactersIgnoringModifiers:@"," isARepeat:NO keyCode:43];
        [NSApp.mainMenu performKeyEquivalent:event];
        fprintf(stderr,"SETTINGS %ld\n",(long)settings.window.windowNumber);
    } else if ([op isEqual:@"close"]) [settings close];
    else if ([op isEqual:@"custom"]) {
        settings.nameField.stringValue=@"Test theme";
        NSColorWell *well=settings.builder.wells[@"accent"];
        well.color=rgb(@"#5080ff");[settings.builder changed:well];
        [settings create:nil];
    } else if ([op isEqual:@"numbers"] || [op isEqual:@"code_numbers"] || [op isEqual:@"slash"] || [op isEqual:@"tabs"]) {
        NSSwitch *sw=settings.controls[op];sw.state=!sw.state;
        [settings change:sw];
    } else [settings select:op];
}
