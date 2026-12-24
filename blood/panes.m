static CGFloat leftInset,rightInset,topInset=55,bottomInset,ratio=50;
static BOOL stacked,reverse;
static NSView *lineDivider;
extern void fullbleed_panes(double *,size_t,double,double,double,double,double,double,bool,bool,double,bool,bool);
extern double fullbleed_drag_ratio(double,double,double,double,bool,bool);
extern double fullbleed_scroll_target(double,double,double,double,double);
extern double fullbleed_resize_sidebar(double,double,double);
static NSRect paneRect(const double *frames,int index){
    const double *r=frames+index*4;
    return NSMakeRect(r[0],r[1],r[2],r[3]);
}
#include "sidebar.m"
#include "grip.m"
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

@interface SplitHandle:NSView
@end
@implementation SplitHandle
- (void)resetCursorRects {[self addCursorRect:self.bounds cursor:stacked?NSCursor.resizeUpDownCursor:NSCursor.resizeLeftRightCursor];}
- (void)drawRect:(NSRect)dirty {
    [ink(@"line") setFill];
    NSRectFill(stacked?NSMakeRect(0,4,self.bounds.size.width,1):NSMakeRect(4,0,1,self.bounds.size.height));
}
- (void)mouseDown:(NSEvent *)event {
    if(event.clickCount==2){ratio=50;placePanes();enqueue(@{@"op":@"ratio",@"line":@50});}
}
- (void)mouseDragged:(NSEvent *)event {
    NSPoint p=[window.contentView convertPoint:event.locationInWindow fromView:nil];
    ratio=fullbleed_drag_ratio(p.x-slot.origin.x,p.y-slot.origin.y,slot.size.width,slot.size.height,stacked,reverse);
    placePanes();
}
- (void)mouseUp:(NSEvent *)event{enqueue(@{@"op":@"ratio",@"line":@(ratio)});}
@end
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
        sidebarEdge.hidden=outlineEdge.hidden=lineDivider.hidden=grip.hidden=YES;
        return;
    }
    NSSize size=window.contentView.bounds.size;
    BOOL outSource=[detached isEqual:@"write"],outRead=[detached isEqual:@"read"];
    BOOL split=[mode isEqual:@"split"] && !floating;
    double frames[32]={0};
    fullbleed_panes(frames,32,size.width,size.height,leftInset,rightInset,topInset,bottomInset,searchBar.superview!=nil,split,ratio,stacked,reverse);
    slot=paneRect(frames,0);
    if(searchBar.superview)searchBar.frame=paneRect(frames,5);
    attachScroll(sourceScroll,outSource?floating:window,outSource?floating.contentView.bounds:paneRect(frames,1),[mode isEqual:@"write"]||[mode isEqual:@"split"]);
    attachScroll(pageScroll,outRead?floating:window,outRead?floating.contentView.bounds:paneRect(frames,2),![mode isEqual:@"write"]);
    for(SidebarEdge *edge in @[sidebarEdge,outlineEdge]){
        CGFloat width=edge.right?rightInset:leftInset;
        edge.hidden=width<=0;
        if(width<=0)continue;
        edge.frame=paneRect(frames,edge.right?7:6);
        if(!edge.superview)[window.contentView addSubview:edge];
    }
    lineDivider.hidden=!split;
    grip.hidden=!split;
    if(split){
        lineDivider.frame=paneRect(frames,3);
        grip.frame=paneRect(frames,4);
        if(!grip.highlight && window.contentView.subviews.lastObject!=grip){
            [window.contentView addSubview:lineDivider positioned:NSWindowAbove relativeTo:nil];
            [window.contentView addSubview:grip positioned:NSWindowAbove relativeTo:nil];
        }
    }
}
static void setPane(NSString *side){
    if([side isEqual:detached])return;
    detached=side;
    if(!side.length){
        NSWindow *old=floating;floating=nil;
        placePanes();
        [old orderOut:nil];[old close];
    } else if(!floating) {
        NSRect frame=NSMakeRect(NSMinX(window.frame)+70,NSMinY(window.frame)+35,620,680);
        floating=[[NSWindow alloc] initWithContentRect:frame styleMask:NSWindowStyleMaskTitled|NSWindowStyleMaskClosable|NSWindowStyleMaskMiniaturizable|NSWindowStyleMaskResizable backing:NSBackingStoreBuffered defer:NO];
        floating.releasedWhenClosed=NO;
        paneDelegate=[PaneDelegate new];floating.delegate=paneDelegate;
        floating.contentMinSize=NSMakeSize(320,280);
        floating.appearance=window.appearance;
        if(testing)[floating setFrameOrigin:NSMakePoint(-5300,-3200)];
        else [floating setFrameAutosaveName:@"FullBleedPane"];
        placePanes();
        [floating makeKeyAndOrderFront:nil];
        if(testing)fprintf(stderr,"PANE %ld\n",(long)floating.windowNumber);
    }
}
