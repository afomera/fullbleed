// AppKit supplies sidebar material, selection, keyboard navigation and the
// tracking toolbar separator. The split view owns the user's sidebar width.
static NSImage *categoryIcon(NSInteger index){
    NSColor *color=@[NSColor.systemGrayColor,NSColor.systemPurpleColor,NSColor.systemBlueColor,
                    NSColor.systemOrangeColor,NSColor.systemTealColor][index];
    NSString *symbol=@[@"gearshape.fill",@"paintpalette.fill",@"square.and.pencil",@"rectangle.split.2x1",@"keyboard"][index];
    NSImage *image=[NSImage imageWithSystemSymbolName:symbol accessibilityDescription:nil];
    NSImageSymbolConfiguration *config=[NSImageSymbolConfiguration configurationWithPointSize:12 weight:NSFontWeightMedium];
    config=[config configurationByApplyingConfiguration:[NSImageSymbolConfiguration configurationWithPaletteColors:@[NSColor.whiteColor]]];
    image=[image imageWithSymbolConfiguration:config];
    return [NSImage imageWithSize:NSMakeSize(21,21) flipped:NO drawingHandler:^BOOL(NSRect rect){
        NSBezierPath *shape=[NSBezierPath bezierPathWithRoundedRect:rect xRadius:5 yRadius:5];
        [color setFill];[shape fill];
        NSSize size=image.size;
        CGFloat scale=MIN(15/size.width,15/size.height);
        [image drawInRect:NSMakeRect((21-scale*size.width)/2,(21-scale*size.height)/2,scale*size.width,scale*size.height)];
        return YES;
    }];
}
static void pinSettingsView(NSView *parent,NSView *child){
    [parent addSubview:child];
    child.translatesAutoresizingMaskIntoConstraints=NO;
    NSLayoutGuide *area=parent.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [child.topAnchor constraintEqualToAnchor:area.topAnchor],
        [child.bottomAnchor constraintEqualToAnchor:area.bottomAnchor],
        [child.leadingAnchor constraintEqualToAnchor:area.leadingAnchor],
        [child.trailingAnchor constraintEqualToAnchor:area.trailingAnchor]]];
}

@interface SettingsNavigation : NSObject <NSTableViewDataSource,NSTableViewDelegate,NSSearchFieldDelegate,NSToolbarDelegate>
@property NSTableView *table;
@property NSSearchField *search;
@property NSTextField *empty;
@property NSArray *matches;
@property NSMutableArray *history;
@property NSInteger index;
@property NSToolbarItem *back, *forward;
@property NSScrollView *detail;
@property BOOL updating;
@property (copy) void (^onSelect)(NSString *);
@end
@implementation SettingsNavigation
- (NSArray *)toolbarDefaultItemIdentifiers:(NSToolbar *)toolbar {
    return @[NSToolbarSidebarTrackingSeparatorItemIdentifier,@"Back",@"Forward",NSToolbarFlexibleSpaceItemIdentifier];
}
- (NSArray *)toolbarAllowedItemIdentifiers:(NSToolbar *)toolbar {return [self toolbarDefaultItemIdentifiers:toolbar];}
- (NSToolbarItem *)toolbar:(NSToolbar *)toolbar itemForItemIdentifier:(NSString *)key willBeInsertedIntoToolbar:(BOOL)insert {
    BOOL back=[key isEqual:@"Back"];
    NSToolbarItem *item=[[NSToolbarItem alloc] initWithItemIdentifier:key];
    item.label=key;item.toolTip=key;item.navigational=YES;
    item.target=self;item.action=@selector(navigate:);item.autovalidates=NO;
    item.image=[NSImage imageWithSystemSymbolName:back?@"chevron.backward":@"chevron.forward" accessibilityDescription:key];
    if(back)self.back=item;else self.forward=item;
    item.enabled=NO;
    return item;
}
- (void)navigate:(NSToolbarItem *)item {
    if(!item.enabled)return;
    self.index+=item==self.back?-1:1;
    self.search.stringValue=@"";
    [self filter];
    self.onSelect(self.history[self.index]);
}
- (void)highlight:(NSString *)page {
    if(!self.history.count || ![self.history[self.index] isEqual:page]){
        while(self.history.count>self.index+1)[self.history removeLastObject];
        [self.history addObject:page];self.index=self.history.count-1;
    }
    self.back.enabled=self.index>0;self.forward.enabled=self.index+1<self.history.count;
    self.updating=YES;
    NSUInteger row=[self.matches indexOfObject:page];
    if(row!=NSNotFound){
        [self.table selectRowIndexes:[NSIndexSet indexSetWithIndex:row] byExtendingSelection:NO];
        [self.table scrollRowToVisible:row];
    }else [self.table deselectAll:nil];
    self.updating=NO;
}
- (NSInteger)numberOfRowsInTableView:(NSTableView *)table {return self.matches.count;}
- (NSView *)tableView:(NSTableView *)table viewForTableColumn:(NSTableColumn *)column row:(NSInteger)row {
    NSString *page=self.matches[row];
    NSTableCellView *cell=[[NSTableCellView alloc] initWithFrame:NSMakeRect(0,0,column.width,32)];
    // NSTableCellView's outlets are weak. Install both views before wiring them up.
    NSImageView *icon=[NSImageView imageViewWithImage:categoryIcon([pages() indexOfObject:page])];
    icon.frame=NSMakeRect(3,5,21,21);
    [cell addSubview:icon];
    cell.imageView=icon;
    NSTextField *title=formLabel(page,NO);
    // AppKit gives the selected row a heavier font.
    placeControl(cell,title,31,16,column.width-36);
    title.autoresizingMask=NSViewWidthSizable;
    cell.textField=title;
    return cell;
}
- (void)tableViewSelectionDidChange:(NSNotification *)note {
    NSInteger row=self.table.selectedRow;
    if(!self.updating && row>=0 && row<self.matches.count)self.onSelect(self.matches[row]);
}
- (void)filter {
    NSArray *keywords=@[@"documents launch start screen remote images default Markdown editor Finder CLI MCP local agents access read edit",
        @"theme library colors light dark system palette custom browse folder reload",
        @"documents startup view source visual split preview default editor tabs text size zoom line numbers wrap highlight slash commands code blocks",
        @"split view position preview left right top bottom width height balance scrolling synchronize window separate pop out dock",
        @"keyboard keys commands bindings record restore"];
    NSString *query=[self.search.stringValue stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    NSMutableArray *results=[NSMutableArray array];
    for(NSUInteger i=0;i<pages().count;i++){
        NSString *page=pages()[i];
        NSString *terms=[NSString stringWithFormat:@"%@ %@",page,keywords[i]];
        if(!query.length || [terms localizedCaseInsensitiveContainsString:query])[results addObject:page];
    }
    self.matches=results;
    self.empty.hidden=results.count>0;
    self.updating=YES;
    [self.table reloadData];
    self.updating=NO;
    if(self.history.count)[self highlight:self.history[self.index]];
}
- (void)controlTextDidChange:(NSNotification *)note {[self filter];}
- (void)searchReturn:(NSSearchField *)sender {
    if(sender.stringValue.length && self.matches.count)self.onSelect(self.matches.firstObject);
}
- (void)install:(NSWindow *)window {
    self.matches=pages();self.history=[NSMutableArray array];
    NSSplitViewController *split=[NSSplitViewController new];
    split.splitView.vertical=YES;
    split.splitView.dividerStyle=NSSplitViewDividerStyleThin;
    NSViewController *left=[NSViewController new],*right=[NSViewController new];
    left.view=[[NSView alloc] initWithFrame:NSMakeRect(0,0,202,510)];
    right.view=[[NSView alloc] initWithFrame:NSMakeRect(0,0,580,510)];
    NSSplitViewItem *sidebar=[NSSplitViewItem sidebarWithViewController:left];
    sidebar.minimumThickness=165;sidebar.maximumThickness=280;sidebar.canCollapse=NO;
    sidebar.preferredThicknessFraction=.255;
    NSSplitViewItem *detail=[NSSplitViewItem splitViewItemWithViewController:right];
    detail.minimumThickness=535;
    [split addSplitViewItem:sidebar];[split addSplitViewItem:detail];
    window.contentViewController=split;
    window.toolbarStyle=NSWindowToolbarStyleUnified;
    NSToolbar *bar=[[NSToolbar alloc] initWithIdentifier:@"FullBleedSettings"];
    bar.delegate=self;bar.displayMode=NSToolbarDisplayModeIconOnly;
    window.toolbar=bar;
    Form *nav=[[Form alloc] initWithFrame:left.view.bounds];
    pinSettingsView(left.view,nav);
    self.search=[[NSSearchField alloc] initWithFrame:NSMakeRect(10,9,NSWidth(nav.bounds)-20,28)];
    self.search.autoresizingMask=NSViewWidthSizable;
    self.search.placeholderString=@"Search Settings";
    self.search.delegate=self;self.search.target=self;self.search.action=@selector(searchReturn:);
    self.search.sendsWholeSearchString=YES;
    [nav addSubview:self.search];
    NSScrollView *scroll=[[NSScrollView alloc] initWithFrame:NSMakeRect(0,47,NSWidth(nav.bounds),NSHeight(nav.bounds)-47)];
    scroll.autoresizingMask=NSViewWidthSizable|NSViewHeightSizable;
    scroll.drawsBackground=NO;scroll.hasVerticalScroller=YES;scroll.autohidesScrollers=YES;
    [nav addSubview:scroll];
    self.table=[[NSTableView alloc] initWithFrame:scroll.bounds];
    self.table.style=NSTableViewStyleSourceList;
    self.table.headerView=nil;self.table.rowHeight=32;
    self.table.backgroundColor=NSColor.clearColor;
    self.table.focusRingType=NSFocusRingTypeNone;
    self.table.accessibilityLabel=@"Settings categories";
    NSTableColumn *column=[[NSTableColumn alloc] initWithIdentifier:@"category"];
    column.resizingMask=NSTableColumnAutoresizingMask;
    [self.table addTableColumn:column];
    self.table.delegate=self;self.table.dataSource=self;
    scroll.documentView=self.table;
    [self.table sizeLastColumnToFit];
    window.initialFirstResponder=self.table;
    self.empty=caption(@"No matching settings");
    self.empty.frame=NSMakeRect(10,58,NSWidth(nav.bounds)-20,48);
    self.empty.alignment=NSTextAlignmentCenter;
    self.empty.autoresizingMask=NSViewWidthSizable;self.empty.hidden=YES;
    [nav addSubview:self.empty];
    self.detail=[NSScrollView new];
    self.detail.automaticallyAdjustsContentInsets=NO;
    self.detail.drawsBackground=NO;
    self.detail.hasVerticalScroller=YES;self.detail.autohidesScrollers=YES;
    self.detail.verticalScroller.controlSize=NSControlSizeSmall;
    pinSettingsView(right.view,self.detail);
    [window setContentSize:NSMakeSize(784,560)];
    window.contentMinSize=NSMakeSize(705,320);
    [window.contentView layoutSubtreeIfNeeded];
    [split.splitView setPosition:202 ofDividerAtIndex:0];
    if(!testing)split.splitView.autosaveName=@"FullBleedSettingsSplit";
}
@end

// Keep the page (and its first responder) alive during live resize.
@interface SettingsDocument : Form
@property NSView *page;
@end
@implementation SettingsDocument
- (void)layout {
    [super layout];
    CGFloat width=MIN(NSWidth(self.bounds),740);
    self.page.frame=NSMakeRect(round((NSWidth(self.bounds)-width)/2),0,width,NSHeight(self.bounds));
}
@end
