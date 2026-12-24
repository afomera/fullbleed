@interface EditorScroller:NSScroller
@property BOOL hovering;
@property NSTrackingArea *actionTracking;
@end
@implementation EditorScroller
+ (BOOL)isCompatibleWithOverlayScrollers{return YES;}
- (void)updateTrackingAreas {
    [super updateTrackingAreas];
    fullbleed_track_view(self,true);
}
- (void)mouseEntered:(NSEvent *)event {[super mouseEntered:event];self.hovering=YES;self.needsDisplay=YES;}
- (void)mouseExited:(NSEvent *)event {[super mouseExited:event];self.hovering=NO;self.needsDisplay=YES;}
- (void)drawRect:(NSRect)rect {
    extern bool fullbleed_scroller(id,id);
    if(!fullbleed_scroller(self,ink(@"muted")))[super drawRect:rect];
}
@end
