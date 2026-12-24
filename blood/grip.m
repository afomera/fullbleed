// Keep the divider itself available for precise resizing. Its center grip
// rearranges the panes, with the proposed Preview frame shown during a drag.
static NSString *dockTarget(NSPoint p){
    if(!NSPointInRect(p,slot))return @"detachRead";
    CGFloat x=(p.x-NSMinX(slot))/slot.size.width,y=(p.y-NSMinY(slot))/slot.size.height;
    if(MIN(x,1-x)<MIN(y,1-y))return x<.5?@"left":@"right";
    return y<.5?@"bottom":@"top";
}
@interface PaneGrip:NSView
@property NSView *highlight;
@property NSTextField *label;
@property NSString *target;
@property NSPoint start;
@end
static PaneGrip *grip;
@implementation PaneGrip
- (void)resetCursorRects {[self addCursorRect:self.bounds cursor:NSCursor.openHandCursor];}
- (void)drawRect:(NSRect)dirty{
    NSBezierPath *shape=[NSBezierPath bezierPathWithRoundedRect:NSInsetRect(self.bounds,1,1) xRadius:8 yRadius:8];
    [ink(@"panel") setFill];[shape fill];[ink(@"line") setStroke];[shape stroke];
    [ink(@"muted") setFill];
    for(int i=-1;i<=1;i++)for(int j=-1;j<=1;j+=2){
        CGFloat dx=stacked?i*5:j*2.5,dy=stacked?j*2.5:i*5;
        [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(NSMidX(self.bounds)+dx-1.25,NSMidY(self.bounds)+dy-1.25,2.5,2.5)] fill];
    }
}
- (void)mouseDown:(NSEvent *)event{self.start=event.locationInWindow;}
- (void)mouseDragged:(NSEvent *)event{
    NSPoint p=event.locationInWindow;
    if(!self.target && hypot(p.x-self.start.x,p.y-self.start.y)<4)return;
    [NSCursor.closedHandCursor set];
    NSString *side=dockTarget([window.contentView convertPoint:p fromView:nil]);
    if([side isEqual:self.target])return;
    self.target=side;
    if(!self.highlight){
        self.highlight=[NSView new];self.highlight.wantsLayer=YES;
        self.highlight.layer.cornerRadius=12;self.highlight.layer.borderWidth=2;
        self.highlight.layer.borderColor=ink(@"accent").CGColor;
        self.highlight.layer.backgroundColor=[ink(@"accent") colorWithAlphaComponent:.16].CGColor;
        self.label=[NSTextField labelWithString:@""];
        self.label.font=[NSFont systemFontOfSize:15 weight:NSFontWeightSemibold];
        self.label.drawsBackground=YES;self.label.backgroundColor=ink(@"panel");self.label.textColor=ink(@"ink");
        self.label.alignment=NSTextAlignmentCenter;self.label.wantsLayer=YES;self.label.layer.cornerRadius=8;
        self.label.layer.masksToBounds=YES;
        [self.highlight addSubview:self.label];[window.contentView addSubview:self.highlight];
    }
    NSRect dest=slot,rest;
    BOOL out=[side isEqual:@"detachRead"],vertical=[side isEqual:@"top"]||[side isEqual:@"bottom"];
    NSRectEdge edge=[side isEqual:@"top"]?NSMaxYEdge:[side isEqual:@"bottom"]?NSMinYEdge:[side isEqual:@"right"]?NSMaxXEdge:NSMinXEdge;
    if(!out)NSDivideRect(slot,&dest,&rest,round((vertical?slot.size.height:slot.size.width)*(100-ratio)/100),edge);
    self.highlight.frame=NSInsetRect(dest,8,8);
    self.label.stringValue=out?@"Pop Out Preview":@"Preview";
    CGFloat w=MIN(154,self.highlight.bounds.size.width);
    self.label.frame=NSMakeRect(NSMidX(self.highlight.bounds)-w/2,NSMidY(self.highlight.bounds)-14,w,28);
}
- (void)pick:(NSMenuItem *)item {enqueue(@{@"op":item.representedObject});}
- (void)mouseUp:(NSEvent *)event{
    [self.highlight removeFromSuperview];self.highlight=nil;self.label=nil;
    if(self.target){
        enqueue(@{@"op":self.target});self.target=nil;
        [NSCursor.arrowCursor set];return;
    }
    NSMenu *menu=[NSMenu new];
    for(NSArray *pair in @[@[@"Preview on Left",@"left"],@[@"Preview on Right",@"right"],@[@"Preview Above",@"top"],@[@"Preview Below",@"bottom"],@[],@[@"Swap Panes",@"swap"],@[@"Balance Panes",@"balance"],@[@"Pop Out Preview",@"detachRead"],@[@"Pop Out Source",@"detachWrite"]]){
        if(!pair.count){[menu addItem:NSMenuItem.separatorItem];continue;}
        NSMenuItem *item=[menu addItemWithTitle:pair[0] action:@selector(pick:) keyEquivalent:@""];
        item.target=self;item.representedObject=pair[1];
        if([pair[1] isEqual:stacked?(reverse?@"top":@"bottom"):(reverse?@"left":@"right")])item.state=NSControlStateValueOn;
    }
    [menu popUpMenuPositioningItem:nil atLocation:NSMakePoint(NSMaxX(self.bounds),NSMaxY(self.bounds)) inView:self];
}
@end
