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
extern Key fullbleed_settings_mcp(STR(path),Key access);
static BOOL settingsCommand(NSString *op,NSDictionary *cmd){
#ifdef FULLBLEED_UI_TESTS
    if([op isEqual:@"settingsSnapshot"]){settingsSnapshot=cmd;return YES;}
    if([op isEqual:@"languageSnapshot"]){languageSnapshot=cmd;return YES;}
    if([op isEqual:@"findSnapshot"]){findSnapshot=cmd;return YES;}
#endif
    NSUInteger index=[cmd[@"index"] unsignedIntegerValue];
    if([op hasPrefix:@"shortcut"])shortcutCommand(settingsWindow,op,index);
    else if([op isEqual:@"default"]){
        UTType *type=markdownType();
        if(!testing && type)[NSWorkspace.sharedWorkspace setDefaultApplicationAtURL:NSBundle.mainBundle.bundleURL toOpenContentType:type
            completionHandler:^(NSError *err){
                dispatch_async(dispatch_get_main_queue(),^{
                    settingsAccess();
                    if(err && err.code!=NSUserCancelledError)error(err.localizedDescription);
                });
            }];
    }else if([op isEqual:@"access"]){
        if(index>2 || !setAgentAccess(index))error(@"Couldn’t start local access. Check whether another copy of FullBleed is running.");
        else if(!testing)[defaults setInteger:agentAccess forKey:@"AgentAccess"];
        settingsAccess();
    }else if([op isEqual:@"copyTool"]){
        NSString *path=[resources URLByAppendingPathComponent:@"fullbleed"].path;
        NSString *value=path;
        if(index){
            NSDictionary *config=bloodJSON(fullbleed_settings_mcp(FB_TEXT(path),agentAccess));
            if(!config)return YES;
            value=[[NSString alloc] initWithData:[NSJSONSerialization dataWithJSONObject:config options:NSJSONWritingPrettyPrinted error:nil] encoding:NSUTF8StringEncoding];
        }
        [NSPasteboard.generalPasteboard clearContents];
        [NSPasteboard.generalPasteboard setString:value forType:NSPasteboardTypeString];
        enqueue(@{@"op":@"settingsMessage",@"text":@"Copied"});
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,NSEC_PER_SEC),dispatch_get_main_queue(),^{enqueue(@{@"op":@"settingsMessage"});});
    }else if([op isEqual:@"browseThemes"])external([NSURL URLWithString:@"https://fullbleed.app/themes/"]);
    else if([op isEqual:@"themesFolder"])[NSWorkspace.sharedWorkspace openURL:themeFolder];
    else if([op isEqual:@"reloadThemes"])enqueue(@{@"op":@"theme",@"text":appearance,@"themes":themes(),@"dark":@(dark())});
    else if([op isEqual:@"useTheme"])enqueue(@{@"op":@"theme",@"text":cmd[@"text"],@"themes":themes(),@"dark":@(dark())});
    else return NO;
    return YES;
}
