// The menu state keeps a strong reference to its revision while the
// window and text views stay owned by pkg/ui and the editor.
typedef struct {
    __unsafe_unretained id source,page,sourceScroll,pageScroll,panel,target,window,revision,quick,mode,floating,background,input;
    bool testing;
} EditorControls;
static NSDictionary *picker;
static NSWindow *languagePanel;
static id pickerObserver;
EditorControls fullbleed_control_context(void){
    return (EditorControls){sourceText,pageText,sourceScroll,pageScroll,languagePanel,picker,window,revision,
        quick,mode,floating,NSBackgroundColorAttributeName,@protocol(NSTextInputClient),testing};
}
void fullbleed_picker_target(id choice){picker=choice;}
extern void fullbleed_picker_close(void);
void fullbleed_watch_picker(Key host){
    if(pickerObserver)[NSNotificationCenter.defaultCenter removeObserver:pickerObserver];
    languagePanel=host?(__bridge NSWindow *)blood_mac_nswindow(host):nil;
    pickerObserver=host?[NSNotificationCenter.defaultCenter addObserverForName:NSWindowDidResignKeyNotification object:languagePanel queue:nil usingBlock:^(NSNotification *n){fullbleed_picker_close();}]:nil;
}
