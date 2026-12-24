id fullbleed_input_protocol(void){return @protocol(NSTextInputClient);}
extern void fullbleed_picker_close(void);
id fullbleed_watch_picker(NSWindow *panel){
    return [NSNotificationCenter.defaultCenter addObserverForName:NSWindowDidResignKeyNotification object:panel queue:nil usingBlock:^(NSNotification *n){
        fullbleed_picker_close();
    }];
}
