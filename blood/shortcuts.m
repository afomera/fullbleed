// FullBleed uses AppKit's menu dispatch. Keep a snapshot of the shipped
// equivalents before applying any user overrides, including unassigned commands.
static NSString *const shortcutKey=@"CommandShortcuts";
static NSMutableArray<NSMenuItem *> *commands;
static NSArray *menuKeys;
static id shortcutMonitor,shortcutResign;
#ifdef FULLBLEED_UI_TESTS
static NSArray *shortcutRows;
static NSString *shortcutError;
#endif
static NSUserDefaults *shortcutStore;
extern NSArray *fullbleed_install_menus(id,id);
extern NSDictionary *fullbleed_shortcuts(id,id,id,id);
static void shortcutCommand(NSWindow *win,NSString *op,NSUInteger index);
static void shortcutStop(void) {
    if (shortcutMonitor) shortcutCommand(nil,@"shortcutCancel",0);
}

// AppKit must intercept key equivalents before NSMenu dispatch. Blood owns
// the recorder state, validation, and the decision to commit a new binding.
static void shortcutDispatch(NSWindow *win,NSDictionary *event) {
    NSDictionary *plan=fullbleed_shortcuts(menuKeys,commands,shortcutStore,event);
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
    if ([plan[@"apply"] boolValue])enqueue(@{@"op":@"startKeys",@"keys":plan[@"keys"]});
    enqueue(@{@"op":@"shortcutUpdate",@"text":fullbleed_json_text(plan)});
}
static void shortcutCommand(NSWindow *win,NSString *op,NSUInteger index) {
    if (win) shortcutStop();
    shortcutDispatch(win,@{@"op":op,@"index":@(index)});
}
static void loadBindings(void) {shortcutCommand(nil,@"load",0);}
static void installShortcuts(void) {
    commands=[NSMutableArray array];
    menuKeys=fullbleed_install_menus(bridge,commands);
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
