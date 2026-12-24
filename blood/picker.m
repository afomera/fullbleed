@interface LanguagePanel:NSPanel
@end
@implementation LanguagePanel
- (BOOL)canBecomeKeyWindow{return YES;}
@end
@interface LanguagePicker:NSViewController<NSTableViewDataSource,NSTableViewDelegate,NSSearchFieldDelegate,NSWindowDelegate>
@property NSSearchField *search;
@property NSTableView *list;
@property NSArray *all,*filtered;
@property NSData *catalog;
@property NSUInteger position,queryLength;
@property NSString *version;
@property NativeText *anchor;
@property NSNumber *block;
@property BOOL placing;
@end
static LanguagePicker *picker;
static LanguagePanel *languagePanel;
static void closePicker(void){
    if(!picker.anchor)return;
    picker.anchor=nil;
    [languagePanel.parentWindow removeChildWindow:languagePanel];
    [languagePanel orderOut:nil];
}
@implementation LanguagePicker
- (void)loadView{
    self.view=[[NSView alloc] initWithFrame:NSMakeRect(0,0,328,354)];
    self.search=[[NSSearchField alloc] initWithFrame:NSMakeRect(12,316,304,26)];
    self.search.placeholderString=@"Find a language…";self.search.delegate=self;
    // Filtering uses text change notifications. NSSearchField's normal
    // action can fire on a typing pause and must never accept a language.
    self.search.sendsWholeSearchString=YES;
    self.search.autoresizingMask=NSViewMinYMargin;
    self.view.wantsLayer=YES;self.view.layer.cornerRadius=13;
    self.view.layer.masksToBounds=YES;self.view.layer.borderWidth=1;
    [self.view addSubview:self.search];
    NSScrollView *scroll=[[NSScrollView alloc] initWithFrame:NSMakeRect(6,6,316,300)];
    scroll.autoresizingMask=NSViewHeightSizable;scroll.hasVerticalScroller=YES;scroll.drawsBackground=NO;
    self.list=[[NSTableView alloc] initWithFrame:scroll.bounds];
    self.list.headerView=nil;self.list.rowHeight=27;self.list.backgroundColor=NSColor.clearColor;
    NSTableColumn *col=[[NSTableColumn alloc] initWithIdentifier:@"language"];col.width=290;
    [self.list addTableColumn:col];
    self.list.delegate=self;self.list.dataSource=self;self.list.target=self;self.list.action=@selector(accept:);
    scroll.documentView=self.list;[self.view addSubview:scroll];
    self.all=languageCatalog();self.filtered=self.all;
    self.catalog=[NSJSONSerialization dataWithJSONObject:self.all options:0 error:nil];
}
- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView{return self.filtered.count;}
- (NSView *)tableView:(NSTableView *)tableView viewForTableColumn:(NSTableColumn *)column row:(NSInteger)row{
    NSArray *item=self.filtered[row];
    NSView *cell=[[NSView alloc] initWithFrame:NSMakeRect(0,0,290,27)];
    NSImageView *image=[[NSImageView alloc] initWithFrame:NSMakeRect(6,5,17,17)];
    image.image=badge(item[2]);[cell addSubview:image];
    NSTextField *title=[NSTextField labelWithString:item[0]];
    title.frame=NSMakeRect(32,3,250,20);[cell addSubview:title];
    return cell;
}
- (void)controlTextDidChange:(NSNotification *)note{
    extern Key fullbleed_language_filter(const void *,size_t,STR(query));
    NSString *q=self.search.stringValue;
    self.filtered=q.length?bloodJSON(fullbleed_language_filter(self.catalog.bytes,self.catalog.length,FB_TEXT(q))):self.all;
    [self.list reloadData];
    if(self.filtered.count)[self selectRow:0];
}
- (void)selectRow:(NSInteger)row{
    [self.list selectRowIndexes:[NSIndexSet indexSetWithIndex:row] byExtendingSelection:NO];
    [self.list scrollRowToVisible:row];
}
- (void)windowDidResignKey:(NSNotification *)note{if(self.anchor)closePicker();}
- (BOOL)control:(NSControl *)control textView:(NSTextView *)view doCommandBySelector:(SEL)cmd{
    if(cmd==@selector(cancelOperation:)){closePicker();return YES;}
    if(cmd==@selector(insertNewline:)){[self accept:nil];return YES;}
    if(cmd!=@selector(moveUp:) && cmd!=@selector(moveDown:))return NO;
    extern Key fullbleed_language_move(Key,Key,bool);
    if(self.filtered.count)[self selectRow:fullbleed_language_move(self.filtered.count,self.list.selectedRow,cmd==@selector(moveDown:))];
    return YES;
}
- (void)accept:(id)sender{
    NSInteger row=self.list.selectedRow;
    if(row<0 || row>=self.filtered.count)return;
    NSArray *item=self.filtered[row];
    NSString *key=item[1];
    NativeText *editor=self.anchor;
    closePicker();
    [editor.window makeKeyWindow];[editor.window makeFirstResponder:editor];
    if(![revision isEqual:self.version])return;
    extern Key fullbleed_language_edit(STR(body),STR(language),Key,Key,Key,Key);
    NSRange r=sourceText.selectedRange;
    applyChange(bloodJSON(fullbleed_language_edit(FB_TEXT(sourceText.string),FB_TEXT(key),self.position,self.queryLength,r.location,r.length)));
}
@end
static NSRect floatingFrame(NSRect anchor,NSRect screen){
    return overlayFrame(anchor,screen,@"language",0);
}
static void updatePickerAnchor(void){
    NativeText *host=picker.anchor;
    if(!host || picker.placing)return;
    NSWindow *owner=host.window;
    if(!owner || host.isHiddenOrHasHiddenAncestor || owner!=languagePanel.parentWindow || ![picker.version isEqual:revision]){
        closePicker();return;
    }
    picker.placing=YES;
    NSRect screenAnchor=NSZeroRect;
    if(picker.block){
        for(NSDictionary *card in host.cards){
            if(![card[@"fence"] isEqual:picker.block])continue;
            NSRect rect=[host badgeRect:card box:[host cardBounds:card]];
            if(NSIntersectsRect(host.visibleRect,rect))
                screenAnchor=[owner convertRectToScreen:[host convertRect:rect toView:nil]];
            break;
        }
    }else{
        screenAnchor=[host firstRectForCharacterRange:NSMakeRange(host.selectedRange.location,0) actualRange:NULL];
        screenAnchor.size.width=MAX(1,screenAnchor.size.width);
    }
    if(!NSIsEmptyRect(screenAnchor)){
        NSRect screen=testing?owner.frame:(owner.screen?:NSScreen.mainScreen).visibleFrame;
        [languagePanel setFrame:floatingFrame(screenAnchor,NSInsetRect(screen,8,8)) display:YES];
    }else closePicker();
    picker.placing=NO;
}
static void chooseLanguage(NSUInteger pos){
    if(!picker){
        picker=[LanguagePicker new];
        languagePanel=[[LanguagePanel alloc] initWithContentRect:NSMakeRect(0,0,328,354) styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
        languagePanel.delegate=picker;
        languagePanel.opaque=NO;languagePanel.backgroundColor=NSColor.clearColor;
        languagePanel.hasShadow=YES;languagePanel.releasedWhenClosed=NO;
        languagePanel.contentViewController=picker;
    }
    if(picker.anchor)closePicker();
    picker.version=revision;picker.position=pos;picker.queryLength=0;
    picker.block=nil;
    NativeText *host=sourceScroll.hidden?pageText:sourceText;
    if(!pageScroll.hidden){
        for(NSDictionary *card in pageText.cards){
            if(!card[@"fence"] || [card[@"fence"] unsignedIntegerValue]!=pos)continue;
            NSRect badge=[pageText badgeRect:card box:[pageText cardBounds:card]];
            if(NSIntersectsRect(pageText.visibleRect,badge)){
                picker.block=card[@"fence"];host=pageText;
            }
            break;
        }
    }
    languagePanel.appearance=host.window.appearance;
    picker.view.layer.backgroundColor=ink(@"panel").CGColor;
    picker.view.layer.borderColor=ink(@"line").CGColor;
    [host.window addChildWindow:languagePanel ordered:NSWindowAbove];
    picker.anchor=host;
    updatePickerAnchor();
    if(!picker.anchor)return;
    picker.search.stringValue=@"";[picker controlTextDidChange:[NSNotification notificationWithName:NSControlTextDidChangeNotification object:picker.search]];
    [languagePanel makeKeyAndOrderFront:nil];
    [languagePanel makeFirstResponder:picker.search];
}
static void setQuickFence(NSRange range){picker.queryLength=range.length;}
