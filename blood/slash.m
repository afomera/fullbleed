// Keep typing in the document. Escape or an unmatched query leaves the text
// untouched, so a line starting with a path is still normal Markdown.
extern Key fullbleed_quick_items(STR(line),bool,Key *,size_t);
extern void fullbleed_overlay_frame(double *,size_t,STR(kind),Key);
extern Key fullbleed_quick_step(STR(line),bool,Key,double,double,Key,Key,Key);
extern void fullbleed_quick_draw(Key,Key,Key,Key,Key);
static NSRect overlayFrame(NSRect anchor,NSRect bounds,NSString *kind,NSUInteger count){
    double f[]={NSMinX(anchor),NSMinY(anchor),NSWidth(anchor),NSHeight(anchor),
                NSMinX(bounds),NSMinY(bounds),NSWidth(bounds),NSHeight(bounds)};
    fullbleed_overlay_frame(f,8,FB_TEXT(kind),count);
    return NSMakeRect(f[0],f[1],f[2],f[3]);
}
@interface SlashMenu:NSView
@property NSArray *items;
@property NSInteger index,cols,rows;
@property BOOL dragging;
@property NSRect anchor;
@property NSTrackingArea *tracking;
- (void)place;
@property NSRange query;
@property NSString *version;
@end
static SlashMenu *quick;
static BOOL quickPending;
static void dismissQuick(void){[quick removeFromSuperview];quick=nil;}
static void setQuickFence(NSRange);
static BOOL quickEvent(BOOL pointer,NSUInteger key,NSPoint p){
    if(!quick)return NO;
    if(![quick.version isEqual:revision]){dismissQuick();return NO;}
    NSString *line=[sourceText.string substringWithRange:quick.query];
    NSDictionary *step=bloodJSON(fullbleed_quick_step(FB_TEXT(line),pointer,key,p.x,p.y,quick.index,quick.cols,quick.rows));
    NSString *op=step[@"op"];
    if(!op || [op isEqual:@"pass"])return NO;
    if([op isEqual:@"show"]){
        quick.index=[step[@"index"] integerValue];
        quick.cols=[step[@"cols"] integerValue];quick.rows=[step[@"rows"] integerValue];
        [quick place];return YES;
    }
    NSRange range=quick.query;
    NSInteger cols=quick.cols,rows=quick.rows;
    dismissQuick();
    if([op isEqual:@"leave"])return NO;
    if([op isEqual:@"dismiss"])return YES;
    if([op isEqual:@"fence"]){chooseLanguage(range.location);setQuickFence(range);}
    else formatSelection(range,op,@"",YES,cols,rows);
    return YES;
}
static void acceptQuick(void){quickEvent(NO,36,NSZeroPoint);}
static BOOL quickKey(NSEvent *event){return quickEvent(NO,event.keyCode,NSZeroPoint);}

void fullbleed_quick_box(Key x,Key y,Key w,Key h,Key radius,STR(fill),STR(stroke)){
    NSBezierPath *path=[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(x,y,w,h) xRadius:radius yRadius:radius];
    [ink(READ(fill)) setFill];[path fill];
    if(strokeLen){[ink(READ(stroke)) setStroke];[path stroke];}
}
void fullbleed_quick_label(Key x,Key y,Key size,bool bold,STR(color),STR(text)){
    NSFont *font=[NSFont systemFontOfSize:size weight:bold?NSFontWeightSemibold:NSFontWeightRegular];
    [READ(text) drawAtPoint:NSMakePoint(x,y) withAttributes:@{NSForegroundColorAttributeName:ink(READ(color)),NSFontAttributeName:font}];
}
void fullbleed_quick_item(Key view,Key index,Key y){
    NSArray *item=((__bridge SlashMenu *)(void *)view).items[index];
    [symbol(item[1],item[0]) drawInRect:NSMakeRect(15,y+7,15,15) fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1 respectFlipped:YES hints:nil];
    [item[0] drawAtPoint:NSMakePoint(41,y+6) withAttributes:@{NSForegroundColorAttributeName:ink(@"ink"),NSFontAttributeName:[NSFont systemFontOfSize:13]}];
}
@implementation SlashMenu
- (BOOL)isFlipped{return YES;}
- (void)place{
    self.frame=overlayFrame(self.anchor,self.superview.bounds,self.cols?@"grid":@"slash",self.items.count);
    [self setNeedsDisplay:YES];
}
- (void)updateTrackingAreas{
    [super updateTrackingAreas];
    if(self.tracking)[self removeTrackingArea:self.tracking];
    self.tracking=[[NSTrackingArea alloc] initWithRect:NSZeroRect options:NSTrackingMouseMoved|NSTrackingActiveInKeyWindow|NSTrackingInVisibleRect owner:self userInfo:nil];
    [self addTrackingArea:self.tracking];
}
- (BOOL)pointGrid:(NSEvent *)event{
    return quickEvent(YES,0,[self convertPoint:event.locationInWindow fromView:nil]);
}
- (void)mouseMoved:(NSEvent *)event{
    if(self.cols)[self pointGrid:event];
}
- (void)mouseDragged:(NSEvent *)event{if(self.dragging)[self pointGrid:event];}
- (void)mouseUp:(NSEvent *)event{
    if(self.dragging && [self pointGrid:event])acceptQuick();
    self.dragging=NO;
}
- (void)drawRect:(NSRect)dirty{
    fullbleed_quick_draw((Key)(__bridge void *)self,self.items.count,self.index,self.cols,self.rows);
}
- (void)mouseDown:(NSEvent *)event{
    BOOL grid=self.cols>0;
    self.dragging=[self pointGrid:event] && grid;
}
@end
static void updateQuick(void){
    NSRange cursor=sourceText.selectedRange;
    if(![preferences[@"slash"] boolValue] || (sourceScroll.hidden && !visual()) || cursor.length || !cursor.location || sourceText.hasMarkedText){dismissQuick();return;}
    NSString *s=sourceText.string;
    // Avoid extracting long lines on ordinary keystrokes.
    if(!quick && [s characterAtIndex:cursor.location-1]!='/')return;
    NSUInteger start=[s lineRangeForRange:cursor].location;
    NSString *line=[s substringWithRange:NSMakeRange(start,cursor.location-start)];
    Key length=0;
    NSArray *matches=bloodJSON(fullbleed_quick_items(FB_TEXT(line),quick!=nil,&length,1));
    if(!matches.count){dismissQuick();return;}
    NSRange range=NSMakeRange(cursor.location-length,length);
    if(!quick){
        for(NSDictionary *card in pageText.cards){
            NSRange body=[card[@"source"] rangeValue];
            if(card[@"source"] && range.location>=body.location && range.location<=NSMaxRange(body)+1)return;
        }
    }
    NativeText *editor=visual()?pageText:sourceText;
    NSWindow *host=editor.window;
    NSRect anchor=[host.contentView convertRect:[host convertRectFromScreen:[editor firstRectForCharacterRange:editor.selectedRange actualRange:NULL]] fromView:nil];
    if(!quick){quick=[SlashMenu new];[host.contentView addSubview:quick];}
    quick.items=matches;quick.index=0;quick.query=range;quick.version=revision;
    quick.anchor=anchor;quick.cols=quick.rows=0;[quick place];
}
