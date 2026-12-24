@interface LanguagePanel:NSPanel
@end
@implementation LanguagePanel
- (BOOL)canBecomeKeyWindow{return YES;}
@end
@interface LanguagePicker:NSViewController<NSTableViewDataSource,NSTableViewDelegate,NSSearchFieldDelegate,NSWindowDelegate>
@property NSSearchField *search;
@property NSTableView *list;
@property NSArray *all,*filtered;
@property NSRange fence,quickRange;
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
}
- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView{return self.filtered.count;}
- (NSView *)tableView:(NSTableView *)tableView viewForTableColumn:(NSTableColumn *)column row:(NSInteger)row{
    NSArray *item=self.filtered[row];
    NSView *cell=[[NSView alloc] initWithFrame:NSMakeRect(0,0,290,27)];
    NSImageView *image=[[NSImageView alloc] initWithFrame:NSMakeRect(6,5,17,17)];
    image.image=badge([item[1] firstObject]?:item[0]);[cell addSubview:image];
    NSTextField *title=[NSTextField labelWithString:item[0]];
    title.frame=NSMakeRect(32,3,250,20);[cell addSubview:title];
    return cell;
}
- (void)controlTextDidChange:(NSNotification *)note{
    NSString *q=self.search.stringValue.lowercaseString;
    NSMutableArray *items=[NSMutableArray array];
    for(NSArray *item in self.all){
        NSString *label=[item[0] lowercaseString];
        if([label isEqual:q] || [item[1] containsObject:q])[items insertObject:item atIndex:0];
        else if(!q.length || [label containsString:q] || [[[item[1] componentsJoinedByString:@" "] lowercaseString] containsString:q])[items addObject:item];
    }
    self.filtered=items;[self.list reloadData];
    if(items.count){[self.list selectRowIndexes:[NSIndexSet indexSetWithIndex:0] byExtendingSelection:NO];[self.list scrollRowToVisible:0];}
}
- (void)windowDidResignKey:(NSNotification *)note{if(self.anchor)closePicker();}
- (BOOL)control:(NSControl *)control textView:(NSTextView *)view doCommandBySelector:(SEL)cmd{
    if(cmd==@selector(cancelOperation:)){closePicker();return YES;}
    if(cmd==@selector(insertNewline:)){[self accept:nil];return YES;}
    if(cmd!=@selector(moveUp:) && cmd!=@selector(moveDown:))return NO;
    if(self.filtered.count){
        NSInteger row=MAX(0,MIN((NSInteger)self.filtered.count-1,self.list.selectedRow+(cmd==@selector(moveUp:)?-1:1)));
        [self.list selectRowIndexes:[NSIndexSet indexSetWithIndex:row] byExtendingSelection:NO];
        [self.list scrollRowToVisible:row];
    }
    return YES;
}
- (void)accept:(id)sender{
    NSInteger row=self.list.selectedRow;
    if(row<0 || row>=self.filtered.count)return;
    NSArray *item=self.filtered[row];
    NSString *key=@{@"Ruby":@"ruby",@"Python":@"python",@"JavaScript":@"javascript",@"TypeScript":@"typescript",@"Plain Text":@"text"}[item[0]]?:[item[1] firstObject]?:[item[0] lowercaseString];
    NativeText *editor=self.anchor;
    closePicker();
    [editor.window makeKeyWindow];[editor.window makeFirstResponder:editor];
    if(![revision isEqual:self.version])return;
    if(self.quickRange.length){
        NSString *prefix=[NSString stringWithFormat:@"```%@\n",key];
        edit(self.quickRange,[prefix stringByAppendingString:@"code\n```"],NSMakeRange(self.quickRange.location+prefix.length,4));
    }else if(self.fence.location==NSNotFound){
        NSString *s=[sourceText.string substringWithRange:sourceText.selectedRange];
        block([NSString stringWithFormat:@"```%@\n",key],s.length?s:@"code",@"\n```");
    }else insertAt(self.fence,key);
}
@end
static NSRect floatingFrame(NSRect anchor,NSRect screen){
    CGFloat below=NSMinY(anchor)-NSMinY(screen)-6,above=NSMaxY(screen)-NSMaxY(anchor)-6;
    BOOL down=below>=354 || below>=above;
    CGFloat height=MIN(354,MAX(118,down?below:above));
    CGFloat x=MAX(NSMinX(screen),MIN(NSMinX(anchor),NSMaxX(screen)-328));
    CGFloat y=down?NSMinY(anchor)-height-6:NSMaxY(anchor)+6;
    return NSMakeRect(round(x),round(MAX(NSMinY(screen),MIN(y,NSMaxY(screen)-height))),328,height);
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
    picker.version=revision;picker.quickRange=NSMakeRange(0,0);
    picker.fence=NSMakeRange(NSNotFound,0);
    NSString *s=sourceText.string;
    NSRegularExpression *rx=[NSRegularExpression regularExpressionWithPattern:@"(?m)^[ \\t]*(`{3,}|~{3,})[ \\t]*([^\\s]*)" options:0 error:nil];
    for(NSTextCheckingResult *m in [rx matchesInString:s options:0 range:NSMakeRange(0,s.length)]){
        if(m.range.location>pos)break;
        if(picker.fence.location!=NSNotFound && pos<=NSMaxRange(m.range))break;
        picker.fence=picker.fence.location==NSNotFound?[m rangeAtIndex:2]:NSMakeRange(NSNotFound,0);
    }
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
static void setQuickFence(NSRange range){picker.quickRange=range;}
