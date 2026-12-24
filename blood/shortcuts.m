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
    _search=[[NSSearchField alloc] initWithFrame:NSMakeRect(24,16,482,28)];
    _search.placeholderString=@"Search commands";_search.delegate=self;
    [self addSubview:_search];
    _scroll=[[NSScrollView alloc] initWithFrame:NSMakeRect(24,56,482,320)];
    _scroll.hasVerticalScroller=YES;_scroll.autohidesScrollers=YES;
    _scroll.drawsBackground=NO;
    _scroll.wantsLayer=YES;_scroll.layer.cornerRadius=10;_scroll.layer.masksToBounds=YES;
    _scroll.layer.backgroundColor=[NSColor.labelColor colorWithAlphaComponent:.035].CGColor;
    [self addSubview:_scroll];
    _hint=[NSTextField wrappingLabelWithString:@""];
    _hint.frame=NSMakeRect(26,389,325,43);
    _hint.font=[NSFont systemFontOfSize:12];[self addSubview:_hint];
    _reset=[NSButton buttonWithTitle:@"Restore Defaults" target:self action:@selector(resetAll:)];
    _reset.frame=NSMakeRect(355,390,153,30);[self addSubview:_reset];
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
        self.recording=nil;
    }
    [self message:@"Click a shortcut to change it. Changes save automatically." error:NO];
}
- (void)viewWillMoveToWindow:(NSWindow *)next {
    if (self.window) [NSNotificationCenter.defaultCenter removeObserver:self];
    [self stop];
    if (next) [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(resign:) name:NSWindowDidResignKeyNotification object:next];
    [super viewWillMoveToWindow:next];
}
- (void)resign:(NSNotification *)note {[self stop];}
- (void)controlTextDidChange:(NSNotification *)note {[self rebuild:NO];}
- (void)rebuild:(BOOL)keepScroll {
    [self stop];
    self.reset.enabled=customKeys.count>0;
    self.buttons=[NSMutableDictionary dictionary];
    CGFloat oldY=keepScroll?self.scroll.contentView.bounds.origin.y:0;
    Form *list=[[Form alloc] initWithFrame:NSMakeRect(0,0,466,320)];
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
            NSTextField *header=[NSTextField labelWithString:group.uppercaseString];
            header.font=[NSFont systemFontOfSize:11 weight:NSFontWeightSemibold];
            header.textColor=NSColor.secondaryLabelColor;
            header.frame=NSMakeRect(15,y+10,320,18);[list addSubview:header];
            last=group;y+=30;
        }
        NSTextField *title=[NSTextField labelWithString:name];
        title.frame=NSMakeRect(15,y+7,260,20);
        [list addSubview:title];
        NSButton *record=[NSButton buttonWithTitle:label target:self action:@selector(begin:)];
        record.tag=i;record.frame=NSMakeRect(282,y+1,138,30);
        record.accessibilityLabel=[@"Shortcut for " stringByAppendingString:name];
        record.toolTip=@"Click to record. Press Delete to clear or Escape to cancel.";
        [list addSubview:record];
        self.buttons[commandID(item)]=record;
        if (customKeys[commandID(item)]) {
            NSImage *image=[NSImage imageWithSystemSymbolName:@"arrow.counterclockwise" accessibilityDescription:@"Reset shortcut"];
            NSButton *restore=[NSButton buttonWithImage:image target:self action:@selector(resetOne:)];
            restore.tag=i;restore.bordered=NO;restore.frame=NSMakeRect(427,y+2,28,28);
            restore.toolTip=@"Restore default shortcut";[list addSubview:restore];
        }
        y+=33;
    }
    if (!y) {
        NSTextField *empty=[NSTextField labelWithString:@"No matching commands"];
        empty.frame=NSMakeRect(0,144,466,24);empty.alignment=NSTextAlignmentCenter;
        empty.textColor=NSColor.secondaryLabelColor;[list addSubview:empty];
    }
    [list setFrameSize:NSMakeSize(466,MAX(320,y+10))];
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
    sender.title=@"Press keys…";sender.bezelColor=NSColor.controlAccentColor;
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
