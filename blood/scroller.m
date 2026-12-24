// Keep AppKit's native geometry, thumb hit testing and accessibility actions.
// Overlay scrollbars already have adaptive sizing and animation on macOS.
@interface EditorScroller:NSScroller
@property BOOL hovering;
@property NSTrackingArea *tracking;
@end
@implementation EditorScroller
+ (BOOL)isCompatibleWithOverlayScrollers{return YES;}
- (void)updateTrackingAreas {
    [super updateTrackingAreas];
    if(self.tracking)[self removeTrackingArea:self.tracking];
    self.tracking=[[NSTrackingArea alloc] initWithRect:NSZeroRect options:NSTrackingMouseEnteredAndExited|NSTrackingActiveInActiveApp|NSTrackingInVisibleRect owner:self userInfo:nil];
    [self addTrackingArea:self.tracking];
}
- (void)mouseEntered:(NSEvent *)event {[super mouseEntered:event];self.hovering=YES;self.needsDisplay=YES;}
- (void)mouseExited:(NSEvent *)event {[super mouseExited:event];self.hovering=NO;self.needsDisplay=YES;}
- (void)drawRect:(NSRect)rect {
    if(self.scrollerStyle==NSScrollerStyleOverlay || NSWorkspace.sharedWorkspace.accessibilityDisplayShouldIncreaseContrast){
        [super drawRect:rect];return;
    }
    [(self.enclosingScrollView.backgroundColor?:NSColor.windowBackgroundColor) setFill];
    NSRectFill(self.bounds);
    if(!self.enabled)return;
    NSRect thumb=[self rectForPart:NSScrollerKnob];
    if(NSIsEmptyRect(thumb))return;
    BOOL active=self.hovering || self.hitPart==NSScrollerKnob;
    CGFloat width=MIN(NSWidth(thumb),active?8:5);
    thumb.origin.x=round(NSMidX(thumb)-width/2);
    thumb.size.width=width;
    [[ink(@"muted") colorWithAlphaComponent:active?.85:.55] setFill];
    [[NSBezierPath bezierPathWithRoundedRect:thumb xRadius:width/2 yRadius:width/2] fill];
}
@end
