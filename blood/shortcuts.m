// AppKit intercepts keyboard events before NSMenu's key-equivalent dispatch.
static NSDictionary *shortcutState;
extern NSDictionary *fullbleed_install_shortcuts(id,id,bool);
extern bool fullbleed_shortcut_command(id,id,id,Key,id);
static void installShortcuts(void){shortcutState=fullbleed_install_shortcuts(bridge,defaults,testing);}
static void shortcutStop(void){if(shortcutState[@"hooks"])fullbleed_shortcut_command(shortcutState,nil,@"shortcutCancel",0,nil);}
void fullbleed_shortcut(STR(op),Key index){fullbleed_shortcut_command(shortcutState,settingsWindow,READ(op),index,nil);}
NSDictionary *fullbleed_shortcut_monitor(NSWindow *win,Key index){
    id observer=[NSNotificationCenter.defaultCenter addObserverForName:NSWindowDidResignKeyNotification
        object:win queue:nil usingBlock:^(NSNotification *note){shortcutStop();}];
    id monitor=[NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskKeyDown|NSEventMaskLeftMouseDown
        handler:^NSEvent *(NSEvent *key){return fullbleed_shortcut_command(shortcutState,win,@"capture",index,key)?nil:key;}];
    return @{@"observer":observer,@"monitor":monitor};
}
