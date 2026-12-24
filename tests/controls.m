extern bool fullbleed_dark(void);
static NSData *data(NSString *s) {return [s dataUsingEncoding:NSUTF8StringEncoding];}
static id json(NSData *bytes) {
    return bytes ? [NSJSONSerialization JSONObjectWithData:bytes options:0 error:nil] : nil;
}
// Snapshots and keyboard probes are linked only into the UI test application.
static Key settingsTestHost;
static NSDictionary *settingsSnapshot,*findSnapshot,*languageSnapshot;
void fullbleed_snapshot(const char *payload,size_t payloadLen){
    NSDictionary *cmd=json([NSData dataWithBytes:payload length:payloadLen]);
    NSString *op=cmd[@"op"];
    if([op isEqual:@"settingsHost"]){
        settingsTestHost=[cmd[@"host"] unsignedLongLongValue];
        fprintf(stderr,"SETTINGS %ld\n",(long)settingsWindow.windowNumber);
    }
    if([op isEqual:@"settingsSnapshot"])settingsSnapshot=cmd;
    if([op isEqual:@"languageSnapshot"])languageSnapshot=cmd;
    if([op isEqual:@"findSnapshot"])findSnapshot=cmd;
}
// Inspect the same retained handles used by the main-loop callbacks.
#define shortcutState sessionState[@"shortcuts"]
#define artwork sessionState[@"artwork"]
#define folderState sessionState[@"folders"]
#define locations() ((NSArray *)folderState[@"plan"][@"roots"])
#define quick sessionState[@"quick"]
#define picker sessionState[@"picker"]
#define languagePanel ((NSWindow *)sessionState[@"languagePanel"])
extern bool fullbleed_slash_event(bool,Key,double,double);
#define shortcutRows ((NSArray *)shortcutState[@"rows"])
extern void fullbleed_test_bindings(id,id,id);
static void testBindings(NSString *op){fullbleed_test_bindings(shortcutState,NSApp.keyWindow?:window,op);}
extern void fullbleed_picker_choose(Key);
#define chooseLanguage fullbleed_picker_choose
#define closePicker fullbleed_picker_close
