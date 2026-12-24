NSWindow *fullbleed_settings_host(Key host){
    if(!host){shortcutStop();settingsWindow=nil;return nil;}
    settingsWindow=(__bridge NSWindow *)blood_mac_nswindow(host);
    return settingsWindow;
}
void fullbleed_make_default(UTType *type,NSURL *app){
    [NSWorkspace.sharedWorkspace setDefaultApplicationAtURL:app toOpenContentType:type completionHandler:^(NSError *err){
        dispatch_async(dispatch_get_main_queue(),^{
            extern void fullbleed_settings_access(void);
            fullbleed_settings_access();
            if(err && err.code!=NSUserCancelledError)fullbleed_report_error(err.localizedDescription);
        });
    }];
}
NSURL *fullbleed_resources(void){return resources;}
void fullbleed_load_theme(STR(name)){
    enqueue(@{@"op":@"theme",@"text":nameLen?READ(name):appearance,@"themes":fullbleed_local_themes(),@"dark":@(fullbleed_dark())});
}
