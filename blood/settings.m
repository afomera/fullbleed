// The window, forms and their input belong to pkg/ui. This bridge handles
// Launch Services, the pasteboard, AppKit menu routing and frame autosave.
static UTType *markdownType(void) {
    UTType *type=[UTType typeWithFilenameExtension:@"md"];
    if (!type.isDynamic && [type.identifier isEqual:@"net.daringfireball.markdown"]) return type;
    return [UTType typeWithIdentifier:@"net.daringfireball.markdown"];
}
void fullbleed_settings_access(void){
    UTType *type=markdownType();
    NSURL *app=type?[NSWorkspace.sharedWorkspace URLForApplicationToOpenContentType:type]:nil;
    BOOL ours=[app.URLByResolvingSymlinksInPath isEqual:NSBundle.mainBundle.bundleURL.URLByResolvingSymlinksInPath];
    enqueue(@{@"op":@"settingsAccess",@"line":@(agentAccess),@"column":@(ours?2:type?1:0)});
}
#ifdef FULLBLEED_UI_TESTS
static Key settingsTestHost;
static NSDictionary *settingsSnapshot,*findSnapshot,*languageSnapshot;
#endif
NSWindow *fullbleed_settings_host(Key host){
    if(!host){shortcutStop();settingsWindow=nil;return nil;}
    settingsWindow=(__bridge NSWindow *)blood_mac_nswindow(host);
#ifdef FULLBLEED_UI_TESTS
    settingsTestHost=host;
    if(testing)fprintf(stderr,"SETTINGS %ld\n",(long)settingsWindow.windowNumber);
#endif
    return settingsWindow;
}
#ifdef FULLBLEED_UI_TESTS
void fullbleed_snapshot(STR(payload)){
    NSDictionary *cmd=fullbleed_json_value(payload,payloadLen);
    NSString *op=cmd[@"op"];
    if([op isEqual:@"settingsSnapshot"])settingsSnapshot=cmd;
    if([op isEqual:@"languageSnapshot"])languageSnapshot=cmd;
    if([op isEqual:@"findSnapshot"])findSnapshot=cmd;
}
#endif
void fullbleed_shortcut(STR(op),Key index){shortcutCommand(settingsWindow,READ(op),index);}
void fullbleed_make_default(void){
    UTType *type=markdownType();
    if(!testing && type)[NSWorkspace.sharedWorkspace setDefaultApplicationAtURL:NSBundle.mainBundle.bundleURL toOpenContentType:type
        completionHandler:^(NSError *err){
            dispatch_async(dispatch_get_main_queue(),^{
                fullbleed_settings_access();
                if(err && err.code!=NSUserCancelledError)fullbleed_report_error(err.localizedDescription);
            });
        }];
}
bool fullbleed_access(Key level){
    BOOL ok=fullbleed_set_agent_access(level);
    if(ok && !testing)[defaults setInteger:agentAccess forKey:@"AgentAccess"];
    fullbleed_settings_access();
    return ok;
}
NSURL *fullbleed_resources(void){return resources;}
void fullbleed_tool_copied(void){
    enqueue(@{@"op":@"settingsMessage",@"text":@"Copied"});
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,NSEC_PER_SEC),dispatch_get_main_queue(),^{enqueue(@{@"op":@"settingsMessage"});});
}
void fullbleed_load_theme(STR(name)){
    enqueue(@{@"op":@"theme",@"text":nameLen?READ(name):appearance,@"themes":fullbleed_local_themes(),@"dark":@(dark())});
}
