static CGFloat leftInset,rightInset,topInset=55,bottomInset,ratio=50;
static BOOL stacked,reverse;
extern void fullbleed_panes(double *,size_t,double,double,double,double,double,double,bool,bool,double,bool,bool);
extern double fullbleed_scroll_target(double,double,double,double,double);
static NSRect paneRect(const double *frames,int index){
    const double *r=frames+index*4;
    return NSMakeRect(r[0],r[1],r[2],r[3]);
}
#include "sidebar.m"
// The system menu stays native for keyboard navigation and VoiceOver.
extern Key fullbleed_pane_menu(bool,bool);
static void paneMenu(void){
    NSMenu *menu=[NSMenu new];
    NSArray *rows=bloodJSON(fullbleed_pane_menu(stacked,reverse));
    for(NSUInteger i=1;i<rows.count;i++){
        NSArray *pair=rows[i];
        if(!pair.count){[menu addItem:NSMenuItem.separatorItem];continue;}
        NSMenuItem *item=[menu addItemWithTitle:pair[0] action:@selector(invoke:) keyEquivalent:@""];
        item.target=bridge;item.representedObject=pair[1];
        if([pair[1] isEqual:rows[0][0]])item.state=NSControlStateValueOn;
    }
    [menu popUpMenuPositioningItem:nil atLocation:window.mouseLocationOutsideOfEventStream inView:window.contentView];
}
static void placePanes(void);
#include "find.m"
static void scrollSync(NSScrollView *from){
    if(syncing || updating || ![mode isEqual:@"split"] || ![preferences[@"sync"] boolValue])return;
    NSScrollView *to=from==sourceScroll?pageScroll:sourceScroll;
    CGFloat a=from.documentView.frame.size.height-from.contentSize.height;
    CGFloat b=to.documentView.frame.size.height-to.contentSize.height;
    NSPoint target=to.contentView.bounds.origin;
    CGFloat y=fullbleed_scroll_target(a,b,from.contentView.bounds.origin.y,target.y,to.window.backingScaleFactor);
    if(target.y==y)return;
    target.y=y;
    syncing=YES;
    [to.contentView scrollToPoint:target];
    [to reflectScrolledClipView:to.contentView];
    syncing=NO;
}
@interface PaneDelegate:NSObject<NSWindowDelegate>
@end
@implementation PaneDelegate
- (BOOL)windowShouldClose:(NSWindow *)sender {enqueue(@{@"op":@"dock"});return NO;}
@end
static PaneDelegate *paneDelegate;

static void attachScroll(NSScrollView *scroll,NSWindow *parent,NSRect rect,BOOL visible){
    if(scroll.superview!=parent.contentView){
        [scroll removeFromSuperview];
        [parent.contentView addSubview:scroll];
    }
    scroll.hidden=!visible;
    if(!visible)return;
    if(!NSEqualRects(scroll.frame,rect)){
        BOOL atTop=scroll.contentView.bounds.origin.y==0;
        scroll.frame=rect;
        NativeText *text=(NativeText *)scroll.documentView;
        if(text.textContainer.widthTracksTextView) [text setFrameSize:NSMakeSize(scroll.contentSize.width,MAX(scroll.contentSize.height,text.frame.size.height))];
        text.minSize=NSMakeSize(0,scroll.contentSize.height);
        [text sizeToFit];
        if(atTop)[scroll.contentView scrollToPoint:NSZeroPoint];
    }
}
static void placePanes(void){
    if(!sourceScroll)return;
    if([mode isEqual:@"start"]){
        sourceScroll.hidden=pageScroll.hidden=YES;
        return;
    }
    NSSize size=window.contentView.bounds.size;
    BOOL outSource=[detached isEqual:@"write"],outRead=[detached isEqual:@"read"];
    if((outSource||outRead) && !floating)return;
    BOOL split=[mode isEqual:@"split"] && !floating;
    double frames[32]={0};
    fullbleed_panes(frames,32,size.width,size.height,leftInset,rightInset,topInset,bottomInset,finding,split,ratio,stacked,reverse);
    slot=paneRect(frames,0);
    attachScroll(sourceScroll,outSource?floating:window,outSource?floating.contentView.bounds:paneRect(frames,1),[mode isEqual:@"write"]||[mode isEqual:@"split"]);
    attachScroll(pageScroll,outRead?floating:window,outRead?floating.contentView.bounds:paneRect(frames,2),![mode isEqual:@"write"]);
}
static void setPane(NSString *side){
    if([side isEqual:detached])return;
    detached=side;
    if(!side.length){
        NSWindow *old=floating;floating=nil;
        placePanes();
        [old orderOut:nil];
    }
}
// pkg/ui owns the window lifetime. AppKit attaches the live TextKit view.
void fullbleed_pane_host(Key host){
    floating=(__bridge NSWindow *)blood_mac_nswindow(host);
    paneDelegate=[PaneDelegate new];floating.delegate=paneDelegate;
    floating.appearance=window.appearance;
    if(testing)[floating setFrameOrigin:NSMakePoint(-5300,-3200)];
    else {
        [floating setFrameOrigin:NSMakePoint(NSMinX(window.frame)+70,NSMinY(window.frame)+35)];
        [floating setFrameAutosaveName:@"FullBleedPane"];
    }
    placePanes();
    if(testing)fprintf(stderr,"PANE %ld\n",(long)floating.windowNumber);
}
