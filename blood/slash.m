// Keep typing in the document. Escape or an unmatched query leaves the text
// untouched, so a line starting with a path is still normal Markdown.
extern Key fullbleed_quick_items(STR(line),bool,Key *,size_t);
extern void fullbleed_overlay_frame(double *,size_t,STR(kind),Key);
extern Key fullbleed_quick_step(STR(line),bool,Key,double,double,Key,Key,Key);
static NSRect overlayFrame(NSRect anchor,NSRect bounds,NSString *kind,NSUInteger count){
    double f[]={NSMinX(anchor),NSMinY(anchor),NSWidth(anchor),NSHeight(anchor),
                NSMinX(bounds),NSMinY(bounds),NSWidth(bounds),NSHeight(bounds)};
    fullbleed_overlay_frame(f,8,FB_TEXT(kind),count);
    return NSMakeRect(f[0],f[1],f[2],f[3]);
}
@interface SlashMenu:NSObject
@property NSArray *items;
@property NSInteger index,cols,rows;
@property (weak) NSWindow *host;
@property NSRect anchor;
- (void)place;
@property NSRange query;
@property NSString *version;
@end
static SlashMenu *quick;
static BOOL quickPending;
static void dismissQuick(void){if(quick)enqueue(@{@"op":@"popover"});quick=nil;}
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

@implementation SlashMenu
- (void)place{
    NSRect b=self.host.contentView.bounds;
    NSRect rect=overlayFrame(self.anchor,b,self.cols?@"grid":@"slash",self.items.count);
    NSString *query=[sourceText.string substringWithRange:self.query];
    enqueue(@{@"op":@"popover",@"popup":@{@"kind":@"slash",@"x":@(rect.origin.x),@"y":@(NSHeight(b)-NSMaxY(rect)),
        @"query":[query substringFromIndex:1],@"index":@(self.index),@"cols":@(self.cols),@"rows":@(self.rows),@"detached":(self.host==floating ? @YES : @NO)}});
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
    if(!quick)quick=[SlashMenu new];
    quick.host=host;
    quick.items=matches;quick.index=0;quick.query=range;quick.version=revision;
    quick.anchor=anchor;quick.cols=quick.rows=0;[quick place];
}
