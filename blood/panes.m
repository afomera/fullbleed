static CGFloat leftInset,rightInset,topInset=55,bottomInset,ratio=50;
static BOOL stacked,reverse;
#include "sidebar.m"
static void placePanes(void);
#include "find.m"

static void scrollSync(NSScrollView *from){
    if(!sourceScroll || !pageScroll || syncing || updating || ![mode isEqual:@"split"] || ![preferences[@"sync"] boolValue])return;
    extern void fullbleed_synchronize(id,id);
    syncing=YES;
    fullbleed_synchronize(from,from==sourceScroll?pageScroll:sourceScroll);
    syncing=NO;
}
static void placePanes(void){
    if(!sourceScroll || !pageScroll)return;
    extern NSRect fullbleed_layout(id,id,id,id,id,id,double,double,double,double,bool,double,bool,bool);
    slot=fullbleed_layout(window,floating,sourceScroll,pageScroll,mode,detached,
        leftInset,rightInset,topInset,bottomInset,finding,ratio,stacked,reverse);
}
static void setPane(NSString *side){
    if([side isEqual:detached])return;
    detached=side;
    if(!side.length){
        NSWindow *old=floating;
        floating=nil;
        placePanes();
        [old orderOut:nil];
    }
}
void fullbleed_pane_host(Key host){
    extern void fullbleed_open_pane(id,id,bool);
    floating=(__bridge NSWindow *)blood_mac_nswindow(host);
    fullbleed_open_pane(floating,window,testing);
    placePanes();
    if(testing)fprintf(stderr,"PANE %ld\n",(long)floating.windowNumber);
}
