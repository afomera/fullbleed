// Only the observer and revision require independent strong references.
// The document owns the two text views, and pkg/ui owns the panel.
typedef struct {
    __unsafe_unretained id source,page,sourceScroll,pageScroll,panel,anchor,window,revision,quick,mode,floating,background,input;
    NSRange query;
    bool block,current,testing;
} EditorControls;
static EditorControls picker;
static NSWindow *languagePanel;
static NSString *pickerVersion;
static id pickerObserver;
EditorControls fullbleed_control_context(void){
    return (EditorControls){sourceText,pageText,sourceScroll,pageScroll,languagePanel,picker.anchor,window,revision,
        quick,mode,floating,NSBackgroundColorAttributeName,@protocol(NSTextInputClient),
        picker.query,picker.block,[revision isEqual:pickerVersion],testing};
}
void fullbleed_picker_target(id anchor,Key pos,Key length,bool block){
    picker.anchor=anchor;
    picker.query=NSMakeRange(pos,length);
    picker.block=block;
    pickerVersion=anchor?revision:nil;
    enqueue(@{@"op":anchor?@"pickerOpen":@"pickerClose"});
}
extern void fullbleed_picker_close(void),fullbleed_picker_update(void),fullbleed_picker_choose(Key);
static void closePicker(void){fullbleed_picker_close();}
static void chooseLanguage(NSUInteger pos){fullbleed_picker_choose(pos);}
static void updatePickerAnchor(void){
    static BOOL placing;
    if(!picker.anchor || placing)return;
    placing=YES;
    fullbleed_picker_update();
    placing=NO;
}
void fullbleed_watch_picker(Key host){
    if(pickerObserver)[NSNotificationCenter.defaultCenter removeObserver:pickerObserver];
    languagePanel=host?(__bridge NSWindow *)blood_mac_nswindow(host):nil;
    pickerObserver=host?[NSNotificationCenter.defaultCenter addObserverForName:NSWindowDidResignKeyNotification object:languagePanel queue:nil usingBlock:^(NSNotification *n){closePicker();}]:nil;
}
Key fullbleed_picker_catalog(void){
    buffer=[NSJSONSerialization dataWithJSONObject:languageCatalog() options:0 error:nil];
    return buffer.length;
}
Key fullbleed_picker_icon(Key host,STR(alias)){extern Key fullbleed_upload_badge(Key,id);return fullbleed_upload_badge(host,badge(READ(alias)));}
void fullbleed_picker_change(STR(plan)){applyChange(json(data(READ(plan))));}
