// The Blood window owns the field, list, input and selection. Keep only the
// TextKit anchor and document version here, so scrolling can re-pin the panel.
static struct {
    NSUInteger position,queryLength;
    NSString *version;
    NativeText *anchor;
    NSNumber *block;
    BOOL placing;
} picker;
static NSWindow *languagePanel;
static id pickerObserver;
static void closePicker(void){
    if(!picker.anchor)return;
    picker.anchor=nil;
    [languagePanel.parentWindow removeChildWindow:languagePanel];
    [languagePanel orderOut:nil];
    enqueue(@{@"op":@"pickerClose"});
}
Key fullbleed_picker_catalog(void){
    buffer=[NSJSONSerialization dataWithJSONObject:languageCatalog() options:0 error:nil];
    return buffer.length;
}
Key fullbleed_picker_icon(Key host,STR(alias)){return uploadImage(host,badge(READ(alias)),36);}
void fullbleed_picker_apply(STR(language)){
    NativeText *editor=picker.anchor;
    if(!editor)return;
    closePicker();
    [editor.window makeKeyWindow];[editor.window makeFirstResponder:editor];
    if(!languageLen || ![revision isEqual:picker.version])return;
    extern Key fullbleed_language_edit(STR(body),STR(language),Key,Key,Key,Key);
    NSRange r=sourceText.selectedRange;
    applyChange(bloodJSON(fullbleed_language_edit(FB_TEXT(sourceText.string),language,languageLen,picker.position,picker.queryLength,r.location,r.length)));
}
static NSRect floatingFrame(NSRect anchor,NSRect screen){
    return overlayFrame(anchor,screen,@"language",0);
}
static void updatePickerAnchor(void){
    NativeText *host=picker.anchor;
    if(!host || !languagePanel.parentWindow || picker.placing)return;
    NSWindow *owner=host.window;
    if(!owner || host.isHiddenOrHasHiddenAncestor || owner!=languagePanel.parentWindow || ![picker.version isEqual:revision]){
        closePicker();return;
    }
    picker.placing=YES;
    NSRect screenAnchor=NSZeroRect;
    if(picker.block){
        for(NSDictionary *card in host.cards){
            if(![card[@"fence"] isEqual:picker.block])continue;
            NSRect rect=[host badgeRect:card box:[host cardBounds:card]];
            if(NSIntersectsRect(host.visibleRect,rect))
                screenAnchor=[owner convertRectToScreen:[host convertRect:rect toView:nil]];
            break;
        }
    }else{
        screenAnchor=[host firstRectForCharacterRange:NSMakeRange(host.selectedRange.location,0) actualRange:NULL];
        screenAnchor.size.width=MAX(1,screenAnchor.size.width);
    }
    if(!NSIsEmptyRect(screenAnchor)){
        NSRect screen=testing?owner.frame:(owner.screen?:NSScreen.mainScreen).visibleFrame;
        [languagePanel setFrame:floatingFrame(screenAnchor,NSInsetRect(screen,8,8)) display:YES];
    }else closePicker();
    picker.placing=NO;
}
static void chooseLanguage(NSUInteger pos){
    if(picker.anchor)closePicker();
    picker.version=revision;picker.position=pos;picker.queryLength=0;
    picker.block=nil;
    NativeText *host=sourceScroll.hidden?pageText:sourceText;
    if(!pageScroll.hidden){
        for(NSDictionary *card in pageText.cards){
            if(!card[@"fence"] || [card[@"fence"] unsignedIntegerValue]!=pos)continue;
            NSRect badge=[pageText badgeRect:card box:[pageText cardBounds:card]];
            if(NSIntersectsRect(pageText.visibleRect,badge)){
                picker.block=card[@"fence"];host=pageText;
            }
            break;
        }
    }
    picker.anchor=host;
    enqueue(@{@"op":@"pickerOpen"});
}
void fullbleed_picker_host(Key host){
    if(pickerObserver)[NSNotificationCenter.defaultCenter removeObserver:pickerObserver];
    pickerObserver=nil;
    if(!host){closePicker();languagePanel=nil;return;}
    if(!picker.anchor)return;
    languagePanel=(__bridge NSWindow *)blood_mac_nswindow(host);
    languagePanel.level=picker.anchor.window.level;
    languagePanel.appearance=picker.anchor.window.appearance;
    languagePanel.hasShadow=YES;
    languagePanel.contentView.wantsLayer=YES;
    languagePanel.contentView.layer.cornerRadius=13;
    languagePanel.contentView.layer.masksToBounds=YES;
    [picker.anchor.window addChildWindow:languagePanel ordered:NSWindowAbove];
    updatePickerAnchor();
    if(!picker.anchor)return;
    pickerObserver=[NSNotificationCenter.defaultCenter addObserverForName:NSWindowDidResignKeyNotification object:languagePanel queue:nil usingBlock:^(NSNotification *n){closePicker();}];
    [languagePanel makeKeyAndOrderFront:nil];
}
static void setQuickFence(NSRange range){picker.queryLength=range.length;}
