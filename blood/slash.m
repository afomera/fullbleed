// TextKit can deliver several keystrokes before the next Blood scene frame.
static NSString *quick;
void fullbleed_slash_present(STR(snapshot)){
    quick=snapshotLen?READ(snapshot):nil;
    enqueue(quick?json(data(quick)):@{@"op":@"popover"});
}
static void dismissQuick(void){if(quick)fullbleed_slash_present(NULL,0);}
extern bool fullbleed_slash_event(bool,Key,double,double);
static BOOL quickKey(NSEvent *event){return quick && fullbleed_slash_event(false,event.keyCode,0,0);}
static void updateQuick(void){
    extern bool fullbleed_slash_open(bool);
    if(!fullbleed_slash_open([preferences[@"slash"] boolValue]))dismissQuick();
}
