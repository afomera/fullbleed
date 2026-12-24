// FullBleed uses AppKit's menu dispatch. Keep a snapshot of the shipped
// equivalents before applying any user overrides, including unassigned commands.
static const NSEventModifierFlags shortcutMask=NSEventModifierFlagCommand|NSEventModifierFlagOption|
    NSEventModifierFlagControl|NSEventModifierFlagShift;
static NSString *const shortcutKey=@"CommandShortcuts";
static NSMutableArray<NSMenuItem *> *commands;
static NSMutableArray *menuKeys;
static NSArray *shortcutRows;
static NSMutableDictionary *factoryKeys, *customKeys;
static NSUserDefaults *shortcutStore;
extern Key fullbleed_shortcuts(STR(input));

static NSArray *binding(NSString *key,NSEventModifierFlags mods) {
    if (!key.length) return @[@"",@0];
    if (![key.lowercaseString isEqual:key]) mods|=NSEventModifierFlagShift;
    return @[key.lowercaseString,@(mods&shortcutMask)];
}
static NSArray *currentKey(NSMenuItem *item) {
    return binding(item.keyEquivalent,item.keyEquivalentModifierMask);
}
static void assignKey(NSMenuItem *item,NSArray *pair) {
    NSUInteger flags=[pair[1] unsignedIntegerValue];
    item.keyEquivalent=(flags&NSEventModifierFlagShift)?[pair[0] uppercaseString]:pair[0];
    item.keyEquivalentModifierMask=flags;
}
static void collectCommands(NSMenu *menu) {
    for (NSMenuItem *item in menu.itemArray) {
        if (item.submenu) {collectCommands(item.submenu);continue;}
        BOOL editable=item.action==@selector(invoke:) && item.representedObject;
        if (editable) [commands addObject:item];
        else if (!item.keyEquivalent.length) continue;
        [menuKeys addObject:@{@"op":editable?item.representedObject:@"",@"group":menu.title,@"name":item.title,
            @"alternate":@(item.alternate),@"pair":currentKey(item)}];
    }
}
// Blood resolves stored and edited equivalents in one pass. Only commit
// to the live menu and user defaults once the whole plan is valid.
static NSString *applyBindings(NSDictionary *stored,NSDictionary *edit) {
    NSDictionary *request=@{@"items":menuKeys,@"stored":stored,@"edit":edit?:@{}};
    NSData *payload=[NSJSONSerialization dataWithJSONObject:request options:0 error:nil];
    NSDictionary *plan=bloodJSON(fullbleed_shortcuts(payload.bytes,payload.length));
    if ([plan[@"error"] length]) return plan[@"error"];
    if (!plan || [plan[@"rows"] count]!=commands.count) return @"Couldn’t load shortcuts.";
    shortcutRows=plan[@"rows"];
    customKeys=[NSMutableDictionary dictionary];
    for (NSUInteger i=0;i<commands.count;i++) {
        NSDictionary *row=shortcutRows[i];
        NSString *key=row[@"id"];
        if (!factoryKeys[key]) factoryKeys[key]=currentKey(commands[i]);
        NSArray *pair=@[row[@"key"],row[@"flags"]];
        if ([row[@"custom"] boolValue]) customKeys[key]=pair;
        if (!edit || [key isEqual:edit[@"id"]]) assignKey(commands[i],pair);
    }
    if (edit) [shortcutStore setObject:customKeys forKey:shortcutKey];
    enqueue(@{@"op":@"startKeys",@"keys":plan[@"keys"]});
    return nil;
}
static NSString *shortcutRecording,*shortcutError;
static id shortcutMonitor,shortcutResign;

static void shortcutSnapshot(NSString *issue,BOOL confirm) {
    shortcutError=issue;
    NSDictionary *snapshot=@{@"rows":shortcutRows?:@[],@"recording":shortcutRecording?:@"",@"error":issue?:@"",@"confirm":@(confirm)};
    NSData *bytes=[NSJSONSerialization dataWithJSONObject:snapshot options:0 error:nil];
    enqueue(@{@"op":@"shortcutUpdate",@"text":[[NSString alloc] initWithData:bytes encoding:NSUTF8StringEncoding]});
}
static void publishShortcuts(NSString *issue) { shortcutSnapshot(issue,NO); }
static void loadBindings(void) {
    NSDictionary *stored=[shortcutStore dictionaryForKey:shortcutKey]?:@{};
    if (![NSJSONSerialization isValidJSONObject:stored]) stored=@{};
    publishShortcuts(applyBindings(stored,nil));
}
static void installShortcuts(void) {
    commands=[NSMutableArray array];
    menuKeys=[NSMutableArray array];
    factoryKeys=[NSMutableDictionary dictionary];
    collectCommands(NSApp.mainMenu);
    shortcutStore=testing?[[NSUserDefaults alloc] initWithSuiteName:@"app.fullbleed.tests.shortcuts"]:defaults;
    if (testing) [shortcutStore removeObjectForKey:shortcutKey];
    loadBindings();
}

// NSMenu consumes key equivalents before a window receives them. Intercept
// them only while recording, and never let the monitor follow focus.
static void shortcutStop(void) {
    if (!shortcutRecording) return;
    if (shortcutMonitor) [NSEvent removeMonitor:shortcutMonitor];
    if (shortcutResign) [NSNotificationCenter.defaultCenter removeObserver:shortcutResign];
    shortcutMonitor=nil;shortcutResign=nil;shortcutRecording=nil;
    publishShortcuts(nil);
}
static void shortcutCapture(NSEvent *event) {
    if (!shortcutRecording || event.isARepeat) return;
    if (event.keyCode==53) {shortcutStop();return;}
    BOOL clear=event.keyCode==51 || event.keyCode==117;
    NSString *key=clear?@"":([event charactersByApplyingModifiers:0]?:event.charactersIgnoringModifiers);
    if (!clear && !key.length) return;
    NSString *issue=applyBindings(customKeys,@{@"id":shortcutRecording,@"pair":binding(key,event.modifierFlags)});
    if (issue) publishShortcuts(issue);
    else shortcutStop();
}
static void shortcutCommand(NSWindow *win,NSString *op,NSUInteger index) {
    shortcutStop();
    if ([op isEqual:@"shortcutRestore"]) {shortcutSnapshot(nil,YES);return;}
    if ([op isEqual:@"shortcutCancel"]) {publishShortcuts(nil);return;}
    if ([op isEqual:@"shortcutConfirm"]) {
        [shortcutStore removeObjectForKey:shortcutKey];loadBindings();return;
    }
    if (index>=shortcutRows.count) return;
    NSString *key=shortcutRows[index][@"id"];
    if ([op isEqual:@"shortcutReset"]) {
        publishShortcuts(applyBindings(customKeys,@{@"id":key,@"pair":factoryKeys[key]}));
    } else if ([op isEqual:@"shortcutRecord"] && win) {
        shortcutRecording=key;
        shortcutResign=[NSNotificationCenter.defaultCenter addObserverForName:NSWindowDidResignKeyNotification object:win
            queue:nil usingBlock:^(NSNotification *note){shortcutStop();}];
        shortcutMonitor=[NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskKeyDown|NSEventMaskLeftMouseDown handler:^NSEvent *(NSEvent *event){
            if (event.type==NSEventTypeLeftMouseDown || event.window!=win) {shortcutStop();return event;}
            shortcutCapture(event);return nil;
        }];
        publishShortcuts(nil);
    }
}

#ifdef FULLBLEED_UI_TESTS
static void testBindings(NSString *op) {
    NSUInteger index=[[shortcutRows valueForKey:@"id"] indexOfObject:@"read"];
    if (index==NSNotFound) {fprintf(stderr,"TEST FAIL Shortcut list missing Preview\n");return;}
    NSWindow *win=NSApp.keyWindow?:window;
    shortcutCommand(win,@"shortcutRecord",index);
    if ([op isEqual:@"checkBindings"]) {
        for (NSString *key in @[@"s",@"j"]) {
            NSEvent *event=[NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint modifierFlags:NSEventModifierFlagCommand
                timestamp:0 windowNumber:win.windowNumber context:nil characters:key charactersIgnoringModifiers:key
                isARepeat:NO keyCode:[key isEqual:@"s"]?1:38];
            [NSApp sendEvent:event];
            if ([key isEqual:@"s"] && (![shortcutError containsString:@"Save"] || customKeys.count))
                fprintf(stderr,"TEST FAIL Conflict detection\n");
        }
        loadBindings();
        if (![customKeys[@"read"] isEqual:binding(@"j",NSEventModifierFlagCommand)] ||
            ![currentKey(commands[index]) isEqual:customKeys[@"read"]])
            fprintf(stderr,"TEST FAIL Shortcut restore from defaults\n");
    } else {
        shortcutCapture([NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint modifierFlags:0 timestamp:0
            windowNumber:win.windowNumber context:nil characters:@"\x7f" charactersIgnoringModifiers:@"\x7f" isARepeat:NO keyCode:51]);
        if (commands[index].keyEquivalent.length) fprintf(stderr,"TEST FAIL Clear shortcut\n");
        shortcutCommand(win,@"shortcutReset",index);
        if (![currentKey(commands[index]) isEqual:factoryKeys[@"read"]] || customKeys.count)
            fprintf(stderr,"TEST FAIL Restore default shortcut\n");
    }
    shortcutStop();
}
#endif
