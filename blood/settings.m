// The window, forms and their input belong to pkg/ui. This bridge handles
// Launch Services, the pasteboard, AppKit menu routing and frame autosave.
static NSWindow *settingsWindow;
static UTType *markdownType(void) {
    UTType *type=[UTType typeWithFilenameExtension:@"md"];
    if (!type.isDynamic && [type.identifier isEqual:@"net.daringfireball.markdown"]) return type;
    return [UTType typeWithIdentifier:@"net.daringfireball.markdown"];
}
static void settingsAccess(void){
    UTType *type=markdownType();
    NSURL *app=type?[NSWorkspace.sharedWorkspace URLForApplicationToOpenContentType:type]:nil;
    BOOL ours=[app.URLByResolvingSymlinksInPath isEqual:NSBundle.mainBundle.bundleURL.URLByResolvingSymlinksInPath];
    enqueue(@{@"op":@"settingsAccess",@"line":@(agentAccess),@"column":@(ours?2:type?1:0)});
}
static void showSettings(void){
    settingsAccess();
    NSDictionary *catalog=galleryCatalog()?:@{};
    NSData *bytes=[NSJSONSerialization dataWithJSONObject:catalog options:0 error:nil];
    enqueue(@{@"op":@"settingsOpen",@"text":[[NSString alloc] initWithData:bytes encoding:NSUTF8StringEncoding]?:@"{}",
              @"themes":[catalog[@"palettes"] allValues]?:@[]});
}
static BOOL closeSettings(void){
    if(!settingsWindow.isKeyWindow)return NO;
    enqueue(@{@"op":@"settingsClose"});return YES;
}
static BOOL searchSettings(void){
    if(!settingsWindow.isKeyWindow)return NO;
    enqueue(@{@"op":@"settingsSearch"});return YES;
}
#ifdef FULLBLEED_UI_TESTS
static Key settingsTestHost;
static NSDictionary *settingsSnapshot,*findSnapshot,*languageSnapshot;
#endif
void fullbleed_settings_host(Key host){
    if(!host){shortcutStop();settingsWindow=nil;return;}
    NSWindow *w=(__bridge NSWindow *)blood_mac_nswindow(host);
    if(w!=settingsWindow){
        settingsWindow=w;
        if(testing)[w setFrameOrigin:NSMakePoint(-5000,-3000)];
        else [w setFrameAutosaveName:@"FullBleedSettingsWindow"];
    }
    [w makeKeyAndOrderFront:nil];
#ifdef FULLBLEED_UI_TESTS
    settingsTestHost=host;
    if(testing)fprintf(stderr,"SETTINGS %ld\n",(long)w.windowNumber);
#endif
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
void fullbleed_show_settings(void){showSettings();}
void fullbleed_shortcut(STR(op),Key index){shortcutCommand(settingsWindow,READ(op),index);}
void fullbleed_make_default(void){
    UTType *type=markdownType();
    if(!testing && type)[NSWorkspace.sharedWorkspace setDefaultApplicationAtURL:NSBundle.mainBundle.bundleURL toOpenContentType:type
        completionHandler:^(NSError *err){
            dispatch_async(dispatch_get_main_queue(),^{
                settingsAccess();
                if(err && err.code!=NSUserCancelledError)error(err.localizedDescription);
            });
        }];
}
bool fullbleed_access(Key level){
    BOOL ok=setAgentAccess(level);
    if(ok && !testing)[defaults setInteger:agentAccess forKey:@"AgentAccess"];
    settingsAccess();
    return ok;
}
Key fullbleed_tool_path(void){
    buffer=data([resources URLByAppendingPathComponent:@"fullbleed"].path);
    return buffer.length;
}
void fullbleed_copy_tool(STR(text)){
    [NSPasteboard.generalPasteboard clearContents];
    [NSPasteboard.generalPasteboard setString:READ(text) forType:NSPasteboardTypeString];
    enqueue(@{@"op":@"settingsMessage",@"text":@"Copied"});
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,NSEC_PER_SEC),dispatch_get_main_queue(),^{enqueue(@{@"op":@"settingsMessage"});});
}
void fullbleed_browse_themes(bool gallery){
    [NSWorkspace.sharedWorkspace openURL:gallery?[NSURL URLWithString:@"https://fullbleed.app/themes/"]:themeFolder];
}
void fullbleed_load_theme(STR(name)){
    enqueue(@{@"op":@"theme",@"text":nameLen?READ(name):appearance,@"themes":themes(),@"dark":@(dark())});
}
