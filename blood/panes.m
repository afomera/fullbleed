// Blood computes pane geometry and reattaches views. Keep the latest snapshot
// for AppKit callbacks that can run synchronously inside a resize.
typedef struct {
    NSRect slot;
    double left,right,top,bottom,ratio,zoom;
    bool stacked,reverse;
} PaneGeometry;
static PaneGeometry geometry={.top=55,.ratio=50,.zoom=1};
PaneGeometry fullbleed_geometry(void){return geometry;}
void fullbleed_set_geometry(PaneGeometry frame){geometry=frame;}
void fullbleed_set_slot(NSRect frame){geometry.slot=frame;}
void fullbleed_set_pane(id side,id pane){detached=side;floating=pane;}
extern void placePanes(void),setPane(id);
#include "sidebar.m"
#include "find.m"
bool fullbleed_finding(void){return finding;}
void fullbleed_pane_host(Key host){
    extern void fullbleed_open_pane(id,id,bool);
    floating=(__bridge NSWindow *)blood_mac_nswindow(host);
    fullbleed_open_pane(floating,window,testing);
    if(testing)fprintf(stderr,"PANE %ld\n",(long)floating.windowNumber);
}
