// AppKit intercepts keyboard events before NSMenu's key-equivalent dispatch.
static NSDictionary *shortcutState;
extern NSDictionary *fullbleed_install_shortcuts(id,id,bool);
extern bool fullbleed_shortcut_command(id,id,id,Key,id);
static void installShortcuts(void){shortcutState=fullbleed_install_shortcuts(bridge,defaults,testing);}
static void shortcutCommand(NSWindow *win,NSString *op,NSUInteger index){
    fullbleed_shortcut_command(shortcutState,win,op,index,nil);
}
static void shortcutStop(void){if(shortcutState[@"hooks"])shortcutCommand(nil,@"shortcutCancel",0);}
NSDictionary *fullbleed_shortcut_monitor(NSWindow *win,Key index){
    id observer=[NSNotificationCenter.defaultCenter addObserverForName:NSWindowDidResignKeyNotification
        object:win queue:nil usingBlock:^(NSNotification *note){shortcutStop();}];
    id monitor=[NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskKeyDown|NSEventMaskLeftMouseDown
        handler:^NSEvent *(NSEvent *key){return fullbleed_shortcut_command(shortcutState,win,@"capture",index,key)?nil:key;}];
    return @{@"observer":observer,@"monitor":monitor};
}
#ifdef FULLBLEED_UI_TESTS
#define shortcutRows ((NSArray *)shortcutState[@"rows"])
extern void fullbleed_test_bindings(id,id,id);
static void testBindings(NSString *op){fullbleed_test_bindings(shortcutState,NSApp.keyWindow?:window,op);}
#endif
