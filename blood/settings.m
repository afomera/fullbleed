// Standard macOS preferences window. Changes go through the same Blood model
// as View menu actions and the in-document split handle.
static NSArray *pages(void) {return @[@"General",@"Appearance",@"Editor",@"Panes",@"Shortcuts"];}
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

#include "shortcuts.m"

@interface Sample : NSButton
@property NSDictionary *palette;
@end
@implementation Sample
- (void)drawRect:(NSRect)r {
    NSRect area=NSInsetRect(self.bounds,3,3);
    NSBezierPath *clip=[NSBezierPath bezierPathWithRoundedRect:area xRadius:9 yRadius:9];
    [NSGraphicsContext saveGraphicsState];
    [clip addClip];
    for (int i=0;i<2;i++) {
        BOOL system=[self.title isEqual:@"System"];
        NSDictionary *t=system?self.palette[@(i)]:self.palette;
        [rgb(t[i?@"paper":@"editor"]) setFill];
        NSRectFill(NSMakeRect(i*75,0,75,80));
        [rgb(t[@"bar"]) setFill];NSRectFill(NSMakeRect(i*75,0,75,17));
        for (int k=0;k<4;k++){
            [[rgb(t[k?@"muted":@"accent"]) colorWithAlphaComponent:k?.52:1] setFill];
            CGFloat width=k==0?35:k==3?39:53;
            [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(13+i*72,25+k*10,width,k?3:5) xRadius:1.5 yRadius:1.5] fill];
        }
    }
    for(int i=0;i<3;i++) {
        [@[NSColor.systemRedColor,NSColor.systemYellowColor,NSColor.systemGreenColor][i] setFill];
        [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(11+6*i,8,4,4)] fill];
    }
    [NSGraphicsContext restoreGraphicsState];
    BOOL selected=[self.title isEqual:appearance];
    [(selected?NSColor.controlAccentColor:NSColor.separatorColor) setStroke];
    clip.lineWidth=selected?3:1;[clip stroke];
}
@end

@interface Settings : NSWindowController <NSToolbarDelegate>
@property NSString *page;
@property NSPopUpButton *themeList;
@property NSMutableDictionary *wells;
@property NSTextField *nameField;
@property NSMutableDictionary *controls;
@property NSArray *catalog;
@property NSTextField *feedback;
@end
static Settings *settings;
@implementation Settings
- (NSArray *)toolbarAllowedItemIdentifiers:(NSToolbar *)t {return pages();}
- (NSArray *)toolbarDefaultItemIdentifiers:(NSToolbar *)t {return pages();}
- (NSArray *)toolbarSelectableItemIdentifiers:(NSToolbar *)t {return pages();}
- (NSToolbarItem *)toolbar:(NSToolbar *)toolbar itemForItemIdentifier:(NSString *)key willBeInsertedIntoToolbar:(BOOL)insert {
    NSToolbarItem *item=[[NSToolbarItem alloc] initWithItemIdentifier:key];
    item.label=key;
    item.target=self;item.action=@selector(tab:);
    NSString *sym=@[@"gearshape",@"paintpalette",@"square.and.pencil",@"rectangle.split.2x1",@"keyboard"][[pages() indexOfObject:key]];
    item.image=[NSImage imageWithSystemSymbolName:sym accessibilityDescription:key];
    return item;
}
- (void)tab:(NSToolbarItem *)item {[self select:item.itemIdentifier];}
- (void)add:(NSView *)v rect:(NSRect)r {
    v.frame=r;
    [self.window.contentView addSubview:v];
}
- (NSTextField *)label:(NSString *)text x:(CGFloat)x y:(CGFloat)y width:(CGFloat)width strong:(BOOL)strong {
    NSTextField *label=[NSTextField labelWithString:text];
    label.font=[NSFont systemFontOfSize:13 weight:strong?NSFontWeightSemibold:NSFontWeightRegular];
    [self add:label rect:NSMakeRect(x,y,width,21)];
    return label;
}
- (void)group:(NSString *)title y:(CGFloat)y h:(CGFloat)h {
    [self label:title x:26 y:y width:400 strong:YES];
    NSBox *box=[NSBox new];box.boxType=NSBoxCustom;box.cornerRadius=10;
    box.fillColor=[NSColor.labelColor colorWithAlphaComponent:0.032];
    box.borderColor=[NSColor.labelColor colorWithAlphaComponent:0.09];box.borderWidth=1;
    [self add:box rect:NSMakeRect(24,y+24,482,h)];
}
- (NSButton *)button:(NSString *)name action:(SEL)action x:(CGFloat)x y:(CGFloat)y w:(CGFloat)w {
    NSButton *b=[NSButton buttonWithTitle:name target:self action:action];
    [self add:b rect:NSMakeRect(x,y,w,30)];
    return b;
}
- (void)toggle:(NSString *)key title:(NSString *)title y:(CGFloat)y {
    [self label:title x:40 y:y+4 width:348 strong:NO];
    NSSwitch *sw=[NSSwitch new];sw.target=self;sw.action=@selector(change:);sw.identifier=key;sw.accessibilityLabel=title;
    sw.state=[preferences[key] boolValue]?NSControlStateValueOn:NSControlStateValueOff;
    [self add:sw rect:NSMakeRect(448,y,42,26)];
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
- (void)layoutAction:(NSButton *)b {
    enqueue(@{@"op":b.identifier});
}
- (void)openFolder:(id)sender {[NSWorkspace.sharedWorkspace openURL:themeFolder];}
- (void)choose:(NSControl *)control {
    NSString *name=control ? ([control isKindOfClass:Sample.class]?[(Sample *)control title]:self.themeList.titleOfSelectedItem) : appearance;
    if(!name) name=appearance;
    NSArray *list=themes();
    if (![name isEqual:@"System"] && ![[list valueForKey:@"name"] containsObject:name]) name=@"Dark";
    appearance=name;
    enqueue(@{@"op":@"theme",@"text":name,@"themes":list,@"dark":@(dark())});
    [self select:@"Appearance"];
}
- (NSDictionary *)active {
    NSString *name=[appearance isEqual:@"System"]?(dark()?@"Dark":@"Light"):appearance;
    for (NSDictionary *t in self.catalog) if([name isEqual:t[@"name"]]) return t;
    return self.catalog[1];
}
- (void)create:(id)sender {
    NSString *name=[self.nameField.stringValue stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if(!name.length || [name isEqual:@"System"] || [[[themes() valueForKey:@"name"] valueForKey:@"lowercaseString"] containsObject:name.lowercaseString]){
        self.feedback.stringValue=@"Give this theme a unique name.";return;
    }
    NSMutableDictionary *theme=[self.active mutableCopy];
    theme[@"name"]=name;
    for (NSString *key in self.wells) theme[key]=hexColor([(NSColorWell *)self.wells[key] color]);
    theme[@"dark"]=([rgb(theme[@"paper"]) colorUsingColorSpace:NSColorSpace.genericGrayColorSpace].whiteComponent<0.55)?@YES:@NO;
    NSURL *target=[themeFolder URLByAppendingPathComponent:[NSUUID.UUID.UUIDString stringByAppendingString:@".json"]];
    NSError *err=nil;
    NSData *bytes=[NSJSONSerialization dataWithJSONObject:theme options:NSJSONWritingPrettyPrinted|NSJSONWritingSortedKeys error:&err];
    if(![bytes writeToURL:target options:NSDataWritingAtomic error:&err]){
        self.feedback.stringValue=err.localizedDescription;return;
    }
    appearance=name;
    [self choose:nil];
}
- (void)appearancePage {
    self.catalog=themes();
    self.wells=[NSMutableDictionary dictionary];
    int x=27;
    for(NSString *name in @[@"System",@"Light",@"Dark"]){
        Sample *b=[Sample buttonWithTitle:name target:self action:@selector(choose:)];
        b.bordered=NO;b.palette=[name isEqual:@"System"]?@{@0:self.catalog[0],@1:self.catalog[1]}:self.catalog[[name isEqual:@"Dark"]?1:0];
        [self add:b rect:NSMakeRect(x,14,150,76)];
        NSTextField *l=[self label:name x:x y:94 width:150 strong:[name isEqual:appearance]];
        l.alignment=NSTextAlignmentCenter;
        x+=163;
    }
    [self group:@"Theme library" y:130 h:52];
    self.themeList=[[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    [self.themeList addItemWithTitle:@"System"];
    [self.themeList addItemsWithTitles:[self.catalog valueForKey:@"name"]];
    [self.themeList selectItemWithTitle:appearance];
    self.themeList.target=self;self.themeList.action=@selector(choose:);
    [self add:self.themeList rect:NSMakeRect(36,166,225,29)];
    [self button:@"Open Folder…" action:@selector(openFolder:) x:274 y:165 w:130];
    NSButton *reload=[self button:@"Reload" action:@selector(choose:) x:404 y:165 w:90];
    reload.toolTip=@"Reload JSON themes from disk";
    [self group:@"Create a theme from the current palette" y:228 h:138];
    NSArray *keys=@[@"editor",@"paper",@"ink",@"accent",@"violet",@"green"];
    NSArray *labels=@[@"Editor",@"Preview",@"Text",@"Accent",@"Keyword",@"String"];
    int i=0;
    for(NSString *key in keys){
        NSColorWell *well=[NSColorWell new];
        well.color=rgb(self.active[key]);
        well.toolTip=labels[i];
        [self add:well rect:NSMakeRect(51+i*77,267,45,27)];
        NSTextField *label=[self label:labels[i] x:36+i*77 y:299 width:75 strong:NO];
        label.font=[NSFont systemFontOfSize:11];label.alignment=NSTextAlignmentCenter;
        label.textColor=NSColor.secondaryLabelColor;
        self.wells[key]=well;i++;
    }
    self.nameField=[NSTextField new];self.nameField.placeholderString=@"New theme name";
    self.nameField.bezelStyle=NSTextFieldRoundedBezel;
    [self add:self.nameField rect:NSMakeRect(40,340,318,26)];
    [self button:@"Save Theme" action:@selector(create:) x:365 y:337 w:126];
    self.feedback=[self label:@"All colors are available in the theme’s JSON file." x:27 y:402 width:480 strong:NO];
    self.feedback.textColor=NSColor.secondaryLabelColor;
    self.feedback.font=[NSFont systemFontOfSize:12];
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
    [self group:@"Markdown files" y:20 h:100];
    UTType *type=self.markdownType;
    NSURL *app=type?[NSWorkspace.sharedWorkspace URLForApplicationToOpenContentType:type]:nil;
    BOOL ours=[app.URLByResolvingSymlinksInPath isEqual:NSBundle.mainBundle.bundleURL.URLByResolvingSymlinksInPath];
    [self label:@"Default Markdown editor" x:40 y:66 width:257 strong:NO];
    NSButton *b=[self button:ours?@"Default Editor":@"Make Default…" action:@selector(makeDefault:) x:333 y:58 w:160];
    b.enabled=!ours && type!=nil;
    [self label:@"Open .md, .markdown, .mdown and .mkd files from Finder." x:40 y:105 width:453 strong:NO].textColor=NSColor.secondaryLabelColor;
    [self toggle:@"remote_images" title:@"Load remote images automatically" y:135];
    [self group:@"Local agents" y:175 h:211];
    [self label:@"CLI and MCP access" x:40 y:217 width:241 strong:NO];
    NSPopUpButton *access=[[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    [access addItemsWithTitles:@[@"Off",@"Read Only",@"Read & Edit"]];
    [access selectItemAtIndex:agentAccess];access.target=self;access.action=@selector(access:);
    [self add:access rect:NSMakeRect(333,208,160,30)];
    NSTextField *help=[NSTextField wrappingLabelWithString:@"When enabled, programs running as you can list tabs and read the active draft, including unsaved text. Editing also lets them switch tabs and change text. You decide when to save."];
    help.textColor=NSColor.secondaryLabelColor;
    [self add:help rect:NSMakeRect(40,257,437,76)];
    [self button:@"Copy MCP Config" action:@selector(copyCommand:) x:36 y:348 w:174].tag=1;
    [self button:@"Copy CLI Path" action:@selector(copyCommand:) x:333 y:348 w:160];
}
- (void)editorPage {
    [self group:@"Writing" y:16 h:215];
    [self label:@"Text size" x:40 y:56 width:200 strong:NO];
    NSPopUpButton *scale=[[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    for(int n=70;n<=180;n+=10){
        [scale addItemWithTitle:[NSString stringWithFormat:@"%d%%",n]];scale.lastItem.tag=n;
    }
    [scale selectItemWithTag:[preferences[@"zoom"] integerValue]];
    scale.identifier=@"zoom";scale.target=self;scale.action=@selector(change:);
    [self add:scale rect:NSMakeRect(359,49,134,30)];
    [self toggle:@"numbers" title:@"Show line numbers in source" y:88];
    [self toggle:@"code_numbers" title:@"Show line numbers in code blocks" y:121];
    [self toggle:@"wrap" title:@"Wrap long lines" y:154];
    [self toggle:@"current" title:@"Highlight the current line" y:187];
    [self toggle:@"slash" title:@"Enable / commands in Source and Visual" y:220];
    [self group:@"Documents" y:266 h:136];
    for(NSString *key in @[@"initial",@"editor"]){
        BOOL layout=[key isEqual:@"initial"];
        CGFloat y=layout?298:338;
        [self label:layout?@"Start in":@"Default editor" x:40 y:y+7 width:234 strong:NO];
        NSPopUpButton *picker=[[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
        NSArray *titles=layout?@[@"Edit",@"Split",@"Preview"]:@[@"Source",@"Visual"];
        NSArray *values=layout?@[@"edit",@"split",@"read"]:@[@"write",@"visual"];
        [picker addItemsWithTitles:titles];
        for(NSUInteger i=0;i<values.count;i++){
            [picker itemAtIndex:i].representedObject=values[i];
            if([preferences[key] isEqual:values[i]])[picker selectItemAtIndex:i];
        }
        picker.identifier=key;picker.target=self;picker.action=@selector(change:);
        [self add:picker rect:NSMakeRect(335,y,158,30)];
    }
    [self toggle:@"tabs" title:@"Open documents in tabs" y:383];
}
- (void)panesPage {
    [self group:@"Preview position" y:22 h:160];
    int n=0;
    for(NSString *op in @[@"left",@"right",@"top",@"bottom"]){
        NSButton *b=[self button:op.capitalizedString action:@selector(layoutAction:) x:35+n*116 y:63 w:111];
        b.identifier=op;
        b.image=[NSImage imageWithSystemSymbolName:[@"rectangle." stringByAppendingFormat:@"%@half.filled",op] accessibilityDescription:op];
        b.imagePosition=NSImageLeading;
        if([op isEqual:[preferences[@"vertical"] boolValue]?([preferences[@"reverse"] boolValue]?@"top":@"bottom"):([preferences[@"reverse"] boolValue]?@"left":@"right")])b.bezelColor=NSColor.controlAccentColor;
        n++;
    }
    [self label:@"Drag the dotted grip in Split to move Preview to any edge." x:40 y:111 width:456 strong:NO];
    [self toggle:@"sync" title:@"Synchronize scrolling" y:163];
    [self group:@"Windows" y:235 h:111];
    int i=0;
    for(NSString *op in @[@"detachWrite",@"detachRead",@"dock",@"balance"]){
        NSString *name=@[@"Pop Out Editor",@"Pop Out Preview",@"Dock Panes",@"Balance Panes"][i];
        [self button:name action:@selector(layoutAction:) x:35+i%2*231 y:272+i/2*47 w:227].identifier=op;i++;
    }
    NSTextField *help=[self label:@"Drag the divider to resize. Double-click the line to balance." x:27 y:389 width:480 strong:NO];
    help.textColor=NSColor.secondaryLabelColor;help.font=[NSFont systemFontOfSize:12];
}
- (void)select:(NSString *)page {
    self.page=page;
    self.window.title=page;
    self.window.toolbar.selectedItemIdentifier=page;
    self.window.contentView=[[Form alloc] initWithFrame:NSMakeRect(0,0,530,440)];
    self.controls=[NSMutableDictionary dictionary];
    if ([page isEqual:@"Appearance"]) [self appearancePage];
    else if ([page isEqual:@"General"]) [self generalPage];
    else if ([page isEqual:@"Editor"]) [self editorPage];
    else if ([page isEqual:@"Shortcuts"]) self.window.contentView=[[ShortcutPane alloc] initWithFrame:NSMakeRect(0,0,530,440)];
    else [self panesPage];
}
@end

static void updateSettings(void) {
    if(!settings.window.isVisible) return;
    settings.window.appearance=window.appearance;
    if ([settings.page isEqual:@"Panes"]) [settings select:@"Panes"];
    else if ([settings.page isEqual:@"Appearance"]) {
        if(![settings.themeList.titleOfSelectedItem isEqual:appearance]) [settings select:@"Appearance"];
    } else {
        for (NSString *key in settings.controls) [(NSSwitch *)settings.controls[key] setState:[preferences[key] boolValue]?NSControlStateValueOn:NSControlStateValueOff];
    }
}
static void showSettings(void) {
    if (!settings) {
        NSWindow *w=[[NSWindow alloc] initWithContentRect:NSMakeRect(0,0,530,440)
            styleMask:NSWindowStyleMaskTitled|NSWindowStyleMaskClosable backing:NSBackingStoreBuffered defer:NO];
        w.releasedWhenClosed=NO;
        settings=[[Settings alloc] initWithWindow:w];
        NSToolbar *bar=[[NSToolbar alloc] initWithIdentifier:@"FullBleedSettings"];
        bar.delegate=settings;bar.displayMode=NSToolbarDisplayModeIconAndLabel;
        w.toolbarStyle=NSWindowToolbarStylePreference;
        w.toolbar=bar;
        [w setContentSize:NSMakeSize(530,440)];
        [w center];
        if (testing) [w setFrameOrigin:NSMakePoint(-5000,-3000)];
    }
    settings.window.appearance=window.appearance;
    [settings select:settings.page?:@"Appearance"];
    [settings showWindow:nil];
}
static BOOL closeSettings(void) {
    if(!settings.window.isKeyWindow) return NO;
    [settings close];return YES;
}
static void testBindings(NSString *op) {
    ShortcutPane *pane=(ShortcutPane *)settings.window.contentView;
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
        [(NSColorWell *)settings.wells[@"accent"] setColor:rgb(@"#5080ff")];
        [settings create:nil];
    } else if ([op isEqual:@"numbers"] || [op isEqual:@"code_numbers"] || [op isEqual:@"slash"] || [op isEqual:@"tabs"]) {
        NSSwitch *sw=settings.controls[op];sw.state=!sw.state;
        [settings change:sw];
    } else [settings select:op];
}
