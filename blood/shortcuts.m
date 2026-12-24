// FullBleed uses AppKit's menu dispatch. Keep a snapshot of the shipped
// equivalents before applying any user overrides, including unassigned commands.
static NSString *const shortcutKey=@"CommandShortcuts";
static NSMutableArray<NSMenuItem *> *commands;
static NSMutableArray *menuKeys;
static id shortcutMonitor,shortcutResign;
#ifdef FULLBLEED_UI_TESTS
static NSArray *shortcutRows;
static NSString *shortcutError;
#endif
static NSUserDefaults *shortcutStore;
extern Key fullbleed_shortcuts(STR(input));

static void collectCommands(NSMenu *menu) {
    for (NSMenuItem *item in menu.itemArray) {
        if (item.submenu) {collectCommands(item.submenu);continue;}
        BOOL editable=item.action==@selector(invoke:) && item.representedObject;
        if (editable) [commands addObject:item];
        else if (!item.keyEquivalent.length) continue;
        [menuKeys addObject:@{@"op":editable?item.representedObject:@"",@"group":menu.title,@"name":item.title,
            @"alternate":@(item.alternate),@"pair":@[item.keyEquivalent,@(item.keyEquivalentModifierMask)]}];
    }
}
static void shortcutCommand(NSWindow *win,NSString *op,NSUInteger index);
static void shortcutStop(void) {
    if (shortcutMonitor) shortcutCommand(nil,@"shortcutCancel",0);
}

// AppKit must intercept key equivalents before NSMenu dispatch. Blood owns
// the recorder state, validation, and the decision to commit a new binding.
static void shortcutDispatch(NSWindow *win,NSDictionary *event) {
    NSDictionary *stored=[shortcutStore dictionaryForKey:shortcutKey]?:@{};
    if (![NSJSONSerialization isValidJSONObject:stored]) stored=@{};
    NSDictionary *request=@{@"items":menuKeys,@"stored":stored,@"event":event};
    NSData *payload=[NSJSONSerialization dataWithJSONObject:request options:0 error:nil];
    NSDictionary *plan=bloodJSON(fullbleed_shortcuts(payload.bytes,payload.length));
    if (!plan || [plan[@"rows"] count]!=commands.count) {
        plan=@{@"rows":@[],@"error":@"Couldn’t load shortcuts."};
    }
#ifdef FULLBLEED_UI_TESTS
    shortcutRows=plan[@"rows"];shortcutError=plan[@"error"];
#endif
    if (shortcutMonitor && ![plan[@"recording"] length]) {
        [NSEvent removeMonitor:shortcutMonitor];
        [NSNotificationCenter.defaultCenter removeObserver:shortcutResign];
        shortcutMonitor=nil;shortcutResign=nil;
    } else if (!shortcutMonitor && win && [plan[@"recording"] length]) {
        NSNumber *index=event[@"index"];
        shortcutResign=[NSNotificationCenter.defaultCenter addObserverForName:NSWindowDidResignKeyNotification object:win
            queue:nil usingBlock:^(NSNotification *note){shortcutStop();}];
        shortcutMonitor=[NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskKeyDown|NSEventMaskLeftMouseDown handler:^NSEvent *(NSEvent *key){
            if (key.type==NSEventTypeLeftMouseDown || key.window!=win) {shortcutStop();return key;}
            shortcutDispatch(win,@{@"op":@"capture",@"index":index,@"flags":@(key.modifierFlags),
                @"code":@(key.keyCode),@"repeated":@(key.isARepeat),
                @"key":[key charactersByApplyingModifiers:0]?:key.charactersIgnoringModifiers?:@""});
            return nil;
        }];
    }
    if ([plan[@"apply"] boolValue]) {
        NSMutableDictionary *custom=[NSMutableDictionary dictionary];
        for (NSUInteger i=0;i<commands.count;i++) {
            NSDictionary *row=plan[@"rows"][i];
            NSUInteger flags=[row[@"flags"] unsignedIntegerValue];
            commands[i].keyEquivalent=(flags&NSEventModifierFlagShift)?[row[@"key"] uppercaseString]:row[@"key"];
            commands[i].keyEquivalentModifierMask=flags;
            if ([row[@"custom"] boolValue]) custom[row[@"id"]]=@[row[@"key"],row[@"flags"]];
        }
        if ([plan[@"save"] boolValue]) {
            if (custom.count) [shortcutStore setObject:custom forKey:shortcutKey];
            else [shortcutStore removeObjectForKey:shortcutKey];
        }
        enqueue(@{@"op":@"startKeys",@"keys":plan[@"keys"]});
    }
    NSData *bytes=[NSJSONSerialization dataWithJSONObject:plan options:0 error:nil];
    enqueue(@{@"op":@"shortcutUpdate",@"text":[[NSString alloc] initWithData:bytes encoding:NSUTF8StringEncoding]});
}
static void shortcutCommand(NSWindow *win,NSString *op,NSUInteger index) {
    if (win) shortcutStop();
    shortcutDispatch(win,@{@"op":op,@"index":@(index)});
}
static void loadBindings(void) {shortcutCommand(nil,@"load",0);}
static void installShortcuts(void) {
    commands=[NSMutableArray array];
    menuKeys=[NSMutableArray array];
    collectCommands(NSApp.mainMenu);
    shortcutStore=testing?[[NSUserDefaults alloc] initWithSuiteName:@"app.fullbleed.tests.shortcuts"]:defaults;
    if (testing) [shortcutStore removeObjectForKey:shortcutKey];
    loadBindings();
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
            if ([key isEqual:@"s"] && (![shortcutError containsString:@"Save"] || [shortcutStore dictionaryForKey:shortcutKey].count))
                fprintf(stderr,"TEST FAIL Conflict detection\n");
        }
        loadBindings();
        if (![[shortcutStore dictionaryForKey:shortcutKey][@"read"] isEqual:@[@"j",@(NSEventModifierFlagCommand)]] ||
            ![commands[index].keyEquivalent isEqual:@"j"] || commands[index].keyEquivalentModifierMask!=NSEventModifierFlagCommand)
            fprintf(stderr,"TEST FAIL Shortcut restore from defaults\n");
    } else {
        [NSApp sendEvent:[NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint modifierFlags:0 timestamp:0
            windowNumber:win.windowNumber context:nil characters:@"\x7f" charactersIgnoringModifiers:@"\x7f" isARepeat:NO keyCode:51]];
        if (commands[index].keyEquivalent.length) fprintf(stderr,"TEST FAIL Clear shortcut\n");
        shortcutCommand(win,@"shortcutReset",index);
        if (![commands[index].keyEquivalent isEqual:@"3"] || [shortcutStore dictionaryForKey:shortcutKey].count)
            fprintf(stderr,"TEST FAIL Restore default shortcut\n");
    }
    shortcutStop();
}
#endif
