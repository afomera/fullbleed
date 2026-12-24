static CGFloat leftInset,rightInset,topInset=55,bottomInset,ratio=50;
static BOOL stacked,reverse;
static NSView *lineDivider;
#include "sidebar.m"
#include "grip.m"
static void placePanes(void);
#include "find.m"
static void scrollSync(NSScrollView *from){
    if(syncing || updating || ![mode isEqual:@"split"] || ![preferences[@"sync"] boolValue])return;
    NSScrollView *to=from==sourceScroll?pageScroll:sourceScroll;
    CGFloat a=from.documentView.frame.size.height-from.contentSize.height;
    CGFloat b=to.documentView.frame.size.height-to.contentSize.height;
    if(a<=0||b<=0)return;
    CGFloat scale=MAX(1,to.window.backingScaleFactor);
    CGFloat y=round(MAX(0,MIN(1,from.contentView.bounds.origin.y/a))*b*scale)/scale;
    NSPoint target=to.contentView.bounds.origin;
    if(fabs(target.y-y)<.5/scale)return;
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
    CGFloat r=stacked?(NSMaxY(slot)-p.y)/slot.size.height:(p.x-slot.origin.x)/slot.size.width;
    ratio=round(MAX(20,MIN(80,100*(reverse?1-r:r))));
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
    slot=NSMakeRect(leftInset,bottomInset,MAX(1,size.width-leftInset-rightInset),MAX(1,size.height-topInset-bottomInset));
    if(searchBar.superview){
        slot.size.height=MAX(1,slot.size.height-74);
        searchBar.frame=NSMakeRect(leftInset,NSMaxY(slot),slot.size.width,74);
    }
    BOOL outSource=[detached isEqual:@"write"],outRead=[detached isEqual:@"read"];
    BOOL split=[mode isEqual:@"split"] && !floating;
    NSRect a=slot,b=slot;
    if(split){
        CGFloat extent=round((stacked?slot.size.height:slot.size.width)*ratio/100);
        NSDivideRect(slot,&a,&b,extent,stacked?(reverse?NSMinYEdge:NSMaxYEdge):(reverse?NSMaxXEdge:NSMinXEdge));
        CGFloat x=reverse?NSMinX(a):NSMaxX(a),y=reverse?NSMaxY(a):NSMinY(a);
        lineDivider.frame=stacked?NSMakeRect(slot.origin.x,y-4,slot.size.width,9):NSMakeRect(x-4,slot.origin.y,9,slot.size.height);
    }
    attachScroll(sourceScroll,outSource?floating:window,outSource?floating.contentView.bounds:a,[mode isEqual:@"write"]||[mode isEqual:@"split"]);
    attachScroll(pageScroll,outRead?floating:window,outRead?floating.contentView.bounds:b,![mode isEqual:@"write"]);
    for(SidebarEdge *edge in @[sidebarEdge,outlineEdge]){
        CGFloat width=edge.right?rightInset:leftInset;
        edge.hidden=width<=0;
        if(width<=0)continue;
        edge.frame=NSMakeRect((edge.right?size.width-width:width)-5,0,10,MAX(1,size.height-55));
        if(!edge.superview)[window.contentView addSubview:edge];
    }
    lineDivider.hidden=!split;
    grip.hidden=!split;
    if(split){
        NSRect d=lineDivider.frame;
        CGFloat w=stacked?40:19,h=stacked?19:40;
        grip.frame=NSMakeRect(round(NSMidX(d)-w/2),round(NSMidY(d)-h/2),w,h);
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
