// Snapshots and keyboard probes are linked only into the UI test application.
static Key settingsTestHost;
static NSDictionary *settingsSnapshot,*findSnapshot,*languageSnapshot;
void fullbleed_snapshot(STR(payload)){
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
#define shortcutRows ((NSArray *)shortcutState[@"rows"])
extern void fullbleed_test_bindings(id,id,id);
static void testBindings(NSString *op){fullbleed_test_bindings(shortcutState,NSApp.keyWindow?:window,op);}
extern void fullbleed_picker_choose(Key);
#define chooseLanguage fullbleed_picker_choose
#define closePicker fullbleed_picker_close
