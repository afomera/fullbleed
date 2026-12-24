// FullBleed uses AppKit's menu dispatch. Keep a snapshot of the shipped
// equivalents before applying any user overrides, including unassigned commands.
static const NSEventModifierFlags shortcutMask=NSEventModifierFlagCommand|NSEventModifierFlagOption|
    NSEventModifierFlagControl|NSEventModifierFlagShift;
static NSString *const shortcutKey=@"CommandShortcuts";
static NSMutableArray<NSMenuItem *> *commands, *reserved;
static NSMutableDictionary *factoryKeys, *customKeys;
static NSUserDefaults *shortcutStore;

static NSString *commandID(NSMenuItem *item) {
    return item.alternate ? [item.representedObject stringByAppendingString:@".alternate"] : item.representedObject;
}
static NSString *commandName(NSMenuItem *item) {
    if (item.alternate) return [item.title stringByAppendingString:@" (alternate)"];
    if ([item.menu.title isEqual:@"Callout"]) return [item.title stringByAppendingString:@" callout"];
    return item.title;
}
static NSArray *binding(NSString *key,NSEventModifierFlags mods) {
    if (!key.length) return @[@"",@0];
    if (![key.lowercaseString isEqual:key]) mods|=NSEventModifierFlagShift;
    return @[key.lowercaseString,@(mods&shortcutMask)];
}
static NSArray *currentKey(NSMenuItem *item) {
    return binding(item.keyEquivalent,item.keyEquivalentModifierMask);
}
static NSString *keyLabel(NSArray *pair) {
    NSString *key=pair[0];
    if (!key.length) return @"Add Shortcut";
    NSUInteger flags=[pair[1] unsignedIntegerValue];
    NSMutableString *text=[NSMutableString string];
    if (flags&NSEventModifierFlagControl) [text appendString:@"⌃"];
    if (flags&NSEventModifierFlagOption) [text appendString:@"⌥"];
    if (flags&NSEventModifierFlagShift) [text appendString:@"⇧"];
    if (flags&NSEventModifierFlagCommand) [text appendString:@"⌘"];
    unichar ch=[key characterAtIndex:0];
    if (ch>=NSF1FunctionKey && ch<=NSF19FunctionKey) [text appendFormat:@"F%d",ch-NSF1FunctionKey+1];
    else if (ch>=NSUpArrowFunctionKey && ch<=NSRightArrowFunctionKey)
        [text appendString:@[@"↑",@"↓",@"←",@"→"][ch-NSUpArrowFunctionKey]];
    else [text appendString:@{@"\t":@"⇥",@"\r":@"↩",@" ":@"Space"}[key]?:key.uppercaseString];
    return text;
}
static void assignKey(NSMenuItem *item,NSArray *pair) {
    NSUInteger flags=[pair[1] unsignedIntegerValue];
    item.keyEquivalent=(flags&NSEventModifierFlagShift)?[pair[0] uppercaseString]:pair[0];
    item.keyEquivalentModifierMask=flags;
}
static void collectCommands(NSMenu *menu) {
    for (NSMenuItem *item in menu.itemArray) {
        if (item.submenu) collectCommands(item.submenu);
        else if (item.action==@selector(invoke:) && item.representedObject) {
            [commands addObject:item];
            factoryKeys[commandID(item)]=currentKey(item);
        } else if (item.keyEquivalent.length) [reserved addObject:item];
    }
}
static void startKeys(void) {
    NSMutableArray *keys=[NSMutableArray array];
    for(NSString *op in @[@"new",@"open",@"openFolder"]){
        NSArray *pair=customKeys[op]?:factoryKeys[op];
        [keys addObject:[pair[0] length]?keyLabel(pair):@""];
    }
    enqueue(@{@"op":@"startKeys",@"keys":keys});
}
static void loadBindings(void) {
    customKeys=[NSMutableDictionary dictionary];
    NSDictionary *stored=[shortcutStore dictionaryForKey:shortcutKey];
    for (NSMenuItem *item in commands) {
        NSString *key=commandID(item);
        NSArray *pair=stored[key];
        if ([pair isKindOfClass:NSArray.class] && pair.count==2 &&
            [pair[0] isKindOfClass:NSString.class] && [pair[1] isKindOfClass:NSNumber.class])
            customKeys[key]=pair;
        assignKey(item,customKeys[key]?:factoryKeys[key]);
    }
    startKeys();
}
static void installShortcuts(void) {
    commands=[NSMutableArray array];reserved=[NSMutableArray array];
    factoryKeys=[NSMutableDictionary dictionary];
    collectCommands(NSApp.mainMenu);
    shortcutStore=testing?[[NSUserDefaults alloc] initWithSuiteName:@"app.fullbleed.tests.shortcuts"]:defaults;
    if (testing) [shortcutStore removeObjectForKey:shortcutKey];
    loadBindings();
}

@interface ShortcutPane : Form <NSSearchFieldDelegate>
@property NSSearchField *search;
@property NSScrollView *scroll;
@property NSTextField *hint;
@property NSButton *reset;
@property NSButton *recording;
@property id monitor;
@property NSMutableDictionary *buttons;
@end

@implementation ShortcutPane
- (instancetype)initWithFrame:(NSRect)rect {
    if (!(self=[super initWithFrame:rect])) return nil;
    CGFloat width=NSWidth(rect)-margin*2;
    _search=[[NSSearchField alloc] initWithFrame:NSMakeRect(margin,18,width,28)];
    _search.autoresizingMask=NSViewWidthSizable;
    _search.placeholderString=@"Search commands";_search.delegate=self;
    _search.accessibilityLabel=@"Search commands";
    [self addSubview:_search];
    NSBox *box=formBox();
    box.frame=NSMakeRect(margin,58,width,NSHeight(rect)-119);
    box.autoresizingMask=NSViewWidthSizable|NSViewHeightSizable;
    [self addSubview:box];
    _scroll=[[NSScrollView alloc] initWithFrame:NSInsetRect(box.frame,1,1)];
    _scroll.autoresizingMask=box.autoresizingMask;
    _scroll.hasVerticalScroller=YES;
    _scroll.verticalScroller.controlSize=NSControlSizeSmall;
    _scroll.drawsBackground=NO;
    _scroll.wantsLayer=YES;_scroll.layer.cornerRadius=9;_scroll.layer.masksToBounds=YES;
    [self addSubview:_scroll];
    _reset=[NSButton buttonWithTitle:@"Restore Defaults…" target:self action:@selector(resetAll:)];
    CGFloat right=NSWidth(rect)-margin-ceil(_reset.fittingSize.width);
    placeControl(self,_reset,right,NSHeight(rect)-32,_reset.fittingSize.width);
    _reset.autoresizingMask=NSViewMinXMargin|NSViewMinYMargin;
    _hint=caption(@"");
    _hint.autoresizingMask=NSViewWidthSizable|NSViewMinYMargin;
    _hint.frame=NSMakeRect(margin+2,NSHeight(rect)-41,right-margin-14,38);
    [self addSubview:_hint];
    [self rebuild:NO];
    return self;
}
- (void)message:(NSString *)text error:(BOOL)error {
    self.hint.textColor=error?NSColor.systemRedColor:NSColor.secondaryLabelColor;
    self.hint.stringValue=text;
}
- (void)stop {
    if (self.monitor) [NSEvent removeMonitor:self.monitor];
    self.monitor=nil;
    if (self.recording) {
        NSMenuItem *item=commands[self.recording.tag];
        self.recording.title=keyLabel(currentKey(item));
        self.recording.bezelColor=nil;
        [self sizeKey:self.recording];
        self.recording=nil;
    }
    [self message:@"Click a shortcut to record new keys." error:NO];
}
- (void)viewWillMoveToWindow:(NSWindow *)next {
    if (self.window) [NSNotificationCenter.defaultCenter removeObserver:self];
    [self stop];
    if (next) [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(resign:) name:NSWindowDidResignKeyNotification object:next];
    [super viewWillMoveToWindow:next];
}
- (void)resign:(NSNotification *)note {[self stop];}
- (void)controlTextDidChange:(NSNotification *)note {[self rebuild:NO];}
- (void)sizeKey:(NSButton *)button {
    CGFloat width=MAX(54,ceil(button.fittingSize.width)+6);
    CGFloat right=NSWidth(button.superview.bounds)-inset;
    [button setFrameSize:NSMakeSize(width,24)];
    [button setFrameOrigin:NSMakePoint(right-width,NSMinY(button.frame))];
}
- (void)rebuild:(BOOL)keepScroll {
    [self stop];
    self.reset.enabled=customKeys.count>0;
    self.buttons=[NSMutableDictionary dictionary];
    CGFloat oldY=keepScroll?self.scroll.contentView.bounds.origin.y:0;
    NSSize viewport=self.scroll.contentSize;
    Form *list=[[Form alloc] initWithFrame:NSMakeRect(0,0,viewport.width,viewport.height)];
    list.autoresizingMask=NSViewWidthSizable;
    NSString *query=[self.search.stringValue stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    CGFloat y=0;
    NSString *last=nil;
    for (NSUInteger i=0;i<commands.count;i++) {
        NSMenuItem *item=commands[i];
        NSString *group=item.menu.title;
        NSString *name=commandName(item);
        NSString *label=keyLabel(currentKey(item));
        if (query.length && ![[NSString stringWithFormat:@"%@ %@ %@",group,name,label] localizedCaseInsensitiveContainsString:query]) continue;
        if (![last isEqual:group]) {
            if(last)y+=5;
            NSTextField *header=formLabel(group,YES);
            header.font=[NSFont systemFontOfSize:12 weight:NSFontWeightSemibold];
            header.textColor=NSColor.secondaryLabelColor;
            placeControl(list,header,inset,y+18,viewport.width-2*inset);
            last=group;y+=31;
        }else rule(list,inset,y,viewport.width-2*inset);
        placeControl(list,formLabel(name,NO),inset,y+18,viewport.width-188);
        NSButton *record=[NSButton buttonWithTitle:label target:self action:@selector(begin:)];
        record.controlSize=NSControlSizeSmall;
        record.font=[NSFont systemFontOfSize:12 weight:NSFontWeightMedium];
        record.autoresizingMask=NSViewMinXMargin;
        record.tag=i;record.frame=NSMakeRect(0,y+6,60,24);
        record.accessibilityLabel=[@"Shortcut for " stringByAppendingString:name];
        record.toolTip=@"Click to record. Press Delete to clear or Escape to cancel.";
        [list addSubview:record];
        [self sizeKey:record];
        self.buttons[commandID(item)]=record;
        if (customKeys[commandID(item)]) {
            NSImage *image=[NSImage imageWithSystemSymbolName:@"arrow.counterclockwise" accessibilityDescription:@"Reset shortcut"];
            NSButton *restore=[NSButton buttonWithImage:image target:self action:@selector(resetOne:)];
            restore.autoresizingMask=NSViewMinXMargin;
            restore.tag=i;restore.bordered=NO;restore.frame=NSMakeRect(viewport.width-166,y+4,28,28);
            restore.toolTip=@"Restore default shortcut";[list addSubview:restore];
        }
        y+=36;
    }
    if (!y) {
        NSTextField *empty=formLabel(@"No matching commands",NO);empty.alignment=NSTextAlignmentCenter;
        empty.textColor=NSColor.secondaryLabelColor;
        placeControl(list,empty,0,viewport.height/2,viewport.width);
    }
    [list setFrameSize:NSMakeSize(viewport.width,MAX(viewport.height,y+8))];
    self.scroll.documentView=list;
    [list scrollPoint:NSMakePoint(0,oldY)];
}
- (void)save:(NSArray *)pair forItem:(NSMenuItem *)item {
    if ([pair[0] length]) {
        for (NSMenuItem *other in [commands arrayByAddingObjectsFromArray:reserved]) {
            if (other!=item && [currentKey(other) isEqual:pair]) {
                [self message:[NSString stringWithFormat:@"%@ is used by “%@”. Choose another shortcut.",keyLabel(pair),commandName(other)] error:YES];
                return;
            }
        }
    }
    NSString *key=commandID(item);
    if ([factoryKeys[key] isEqual:pair]) [customKeys removeObjectForKey:key];
    else customKeys[key]=pair;
    assignKey(item,pair);
    startKeys();
    [shortcutStore setObject:customKeys forKey:shortcutKey];
    [self rebuild:YES];
}
- (void)resetOne:(NSButton *)button {
    [self stop];
    NSMenuItem *item=commands[button.tag];
    [self save:factoryKeys[commandID(item)] forItem:item];
}
- (void)resetAll:(id)sender {
    [self stop];
    NSAlert *alert=[NSAlert new];
    alert.messageText=@"Restore all default shortcuts?";
    alert.informativeText=@"This removes your custom shortcuts.";
    [alert addButtonWithTitle:@"Restore Defaults"];[alert addButtonWithTitle:@"Cancel"];
    [alert beginSheetModalForWindow:self.window completionHandler:^(NSModalResponse choice){
        if (choice!=NSAlertFirstButtonReturn) return;
        [shortcutStore removeObjectForKey:shortcutKey];loadBindings();[self rebuild:YES];
    }];
}
- (void)capture:(NSEvent *)event {
    if (event.isARepeat) return;
    if (event.keyCode==53) {[self stop];return;}
    NSMenuItem *item=commands[self.recording.tag];
    if (event.keyCode==51 || event.keyCode==117) {[self save:binding(@"",0) forItem:item];return;}
    NSString *key=[event charactersByApplyingModifiers:0]?:event.charactersIgnoringModifiers;
    NSEventModifierFlags mods=event.modifierFlags&shortcutMask;
    unichar c=key.length?[key characterAtIndex:0]:0;
    BOOL function=c>=NSF1FunctionKey && c<=NSF19FunctionKey;
    if (!function && !(mods&(NSEventModifierFlagCommand|NSEventModifierFlagControl))) {
        [self message:@"Include ⌘ or ⌃ so the key stays available for typing." error:YES];return;
    }
    if (key.length!=1 || !(function || (c>=NSUpArrowFunctionKey && c<=NSRightArrowFunctionKey) ||
            (c>=32 && c<0xf700 && c!=127) || c==9 || c==13)) {
        [self message:@"Choose a letter, number, symbol, arrow or function key." error:YES];return;
    }
    [self save:binding(key,mods) forItem:item];
}
- (void)begin:(NSButton *)sender {
    BOOL cancel=self.recording==sender;
    [self stop];if (cancel) return;
    [self.window makeFirstResponder:nil];
    self.recording=sender;
    sender.title=@"Press keys…";[self sizeKey:sender];sender.bezelColor=NSColor.controlAccentColor;
    [self message:@"Press a shortcut. Delete clears it. Esc cancels." error:NO];
    __weak ShortcutPane *weakSelf=self;
    self.monitor=[NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskKeyDown|NSEventMaskLeftMouseDown handler:^NSEvent *(NSEvent *event){
        ShortcutPane *pane=weakSelf;
        if (!pane || !pane.recording) return event;
        if (event.type==NSEventTypeLeftMouseDown || event.window!=pane.window) {[pane stop];return event;}
        [pane capture:event];return nil;
    }];
}
@end
