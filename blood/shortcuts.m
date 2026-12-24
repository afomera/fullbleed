extern void shortcutStop(void);
extern bool fullbleed_capture_shortcut(NSWindow *,Key,NSEvent *);
NSDictionary *fullbleed_shortcut_monitor(NSWindow *win,Key index){
    id observer=[NSNotificationCenter.defaultCenter addObserverForName:NSWindowDidResignKeyNotification
        object:win queue:nil usingBlock:^(NSNotification *note){shortcutStop();}];
    id monitor=[NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskKeyDown|NSEventMaskLeftMouseDown
        handler:^NSEvent *(NSEvent *key){return fullbleed_capture_shortcut(win,index,key)?nil:key;}];
    return @{@"observer":observer,@"monitor":monitor};
}
