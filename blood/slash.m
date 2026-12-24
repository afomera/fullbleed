// Keep typing in the document. Escape or an unmatched query leaves the text
// untouched, so a line starting with a path is still normal Markdown.
static NSArray *quickItems(void){
    return @[
        @[@"Table…",@"tablecells",@"table"],
        @[@"Note",@"note.text",@"callout:NOTE"],@[@"Tip",@"lightbulb",@"callout:TIP"],
        @[@"Important",@"exclamationmark.circle",@"callout:IMPORTANT"],
        @[@"Warning",@"exclamationmark.triangle",@"callout:WARNING"],@[@"Caution",@"octagon",@"callout:CAUTION"],
        @[@"Code block…",@"curlybraces.square",@"fence"],@[@"Mermaid diagram",@"point.3.connected.trianglepath.dotted",@"diagram"],
        @[@"Task list",@"checklist",@"task"],@[@"Bullet list",@"list.bullet",@"list"],@[@"Numbered list",@"list.number",@"number"],
        @[@"Heading",@"textformat.size",@"heading"],@[@"Quote",@"text.quote",@"quote"],
        @[@"Math",@"function",@"math"],@[@"Image",@"photo",@"image"],@[@"Link",@"link",@"link"]
    ];
}
static NSString *tableMarkup(NSInteger cols,NSInteger rows){
    NSMutableString *md=[NSMutableString string];
    for(NSInteger y=0;y<rows+2;y++){
        [md appendString:y?@"\n|":@"|"];
        for(NSInteger x=1;x<=cols;x++){
            if(!y)[md appendFormat:@" Column %ld |",(long)x];
            else [md appendString:y==1?@" --- |":@"   |"];
        }
    }
    return md.copy;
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
static void acceptQuick(void){
    if(!quick || ![quick.version isEqual:revision]){dismissQuick();return;}
    NSString *op=quick.items[quick.index][2];
    NSRange range=quick.query;
    if([op isEqual:@"table"] && !quick.cols){
        quick.cols=quick.rows=3;
        [quick place];return;
    }
    NSString *table=quick.cols?tableMarkup(quick.cols,quick.rows):nil;
    dismissQuick();
    if(table){
        edit(range,table,NSMakeRange(range.location+2,8));
    }else if([op isEqual:@"fence"]){
        chooseLanguage(range.location);
        setQuickFence(range);
    }else{
        sourceText.selectedRange=range;
        if([@[@"task",@"list",@"number",@"heading",@"quote"] containsObject:op]){
            insertAt(range,@{@"task":@"- [ ] ",@"list":@"- ",@"number":@"1. ",@"heading":@"## ",@"quote":@"> "}[op]);
        }else{
            // Select only the command text, never use it as template contents.
            NSString *snippet=@{@"diagram":@"```mermaid\nflowchart LR\n    A(Start) --> B(Finish)\n```",
                @"link":@"[title](https://)",@"image":@"![description](image.png)",@"math":@"$x^2$"}[op];
            if([op hasPrefix:@"callout:"])snippet=[NSString stringWithFormat:@"> [!%@]\n> ",[op substringFromIndex:8]];
            if(snippet)insertAt(range,snippet);
        }
    }
}
@implementation SlashMenu
- (BOOL)isFlipped{return YES;}
- (void)place{
    CGFloat h=self.cols?220:12+29*MIN(7,self.items.count);
    CGFloat y=NSMinY(self.anchor)-h-5;
    if(y<0)y=NSMaxY(self.anchor)+5;
    NSSize size=self.superview.bounds.size;
    self.frame=NSMakeRect(MAX(0,MIN(self.anchor.origin.x,size.width-230)),MAX(0,MIN(y,size.height-h)),230,h);
    [self setNeedsDisplay:YES];
}
- (void)updateTrackingAreas{
    [super updateTrackingAreas];
    if(self.tracking)[self removeTrackingArea:self.tracking];
    self.tracking=[[NSTrackingArea alloc] initWithRect:NSZeroRect options:NSTrackingMouseMoved|NSTrackingActiveInKeyWindow|NSTrackingInVisibleRect owner:self userInfo:nil];
    [self addTrackingArea:self.tracking];
}
- (BOOL)pointGrid:(NSEvent *)event{
    NSPoint p=[self convertPoint:event.locationInWindow fromView:nil];
    if(!NSPointInRect(p,NSMakeRect(15,34,200,160)))return NO;
    self.cols=1+floor((p.x-15)/20);self.rows=1+floor((p.y-34)/20);
    [self setNeedsDisplay:YES];return YES;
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
    NSBezierPath *box=[NSBezierPath bezierPathWithRoundedRect:NSInsetRect(self.bounds,1,1) xRadius:10 yRadius:10];
    [ink(@"panel") setFill];[box fill];[ink(@"line") setStroke];[box stroke];
    if(self.cols){
        NSString *title=[NSString stringWithFormat:@"%ld columns × %ld rows",(long)self.cols,(long)self.rows];
        [title drawAtPoint:NSMakePoint(15,10) withAttributes:@{NSForegroundColorAttributeName:ink(@"ink"),NSFontAttributeName:[NSFont systemFontOfSize:13 weight:NSFontWeightSemibold]}];
        for(int y=0;y<8;y++)for(int x=0;x<10;x++){
            BOOL active=x<self.cols && y<self.rows;
            NSBezierPath *cell=[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(16+20*x,35+20*y,16,16) xRadius:3 yRadius:3];
            [ink(active?@"selected":@"hover") setFill];[cell fill];
            [ink(active?@"accent":@"line") setStroke];[cell stroke];
        }
        [@"Plus a header  ·  Esc to go back" drawAtPoint:NSMakePoint(15,196) withAttributes:@{NSForegroundColorAttributeName:ink(@"muted"),NSFontAttributeName:[NSFont systemFontOfSize:11]}];
        return;
    }
    NSInteger first=MAX(0,self.index-6);
    for(NSInteger i=first;i<MIN(self.items.count,first+7);i++){
        CGFloat y=6+29*(i-first);
        if(i==self.index){
            [ink(@"selected") setFill];
            [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(6,y,218,29) xRadius:6 yRadius:6] fill];
        }
        NSArray *item=self.items[i];
        [symbol(item[1],item[0]) drawInRect:NSMakeRect(15,y+7,15,15) fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1 respectFlipped:YES hints:nil];
        [item[0] drawAtPoint:NSMakePoint(41,y+6) withAttributes:@{NSForegroundColorAttributeName:ink(@"ink"),NSFontAttributeName:[NSFont systemFontOfSize:13]}];
    }
}
- (void)mouseDown:(NSEvent *)event{
    if(self.cols){self.dragging=[self pointGrid:event];return;}
    CGFloat y=[self convertPoint:event.locationInWindow fromView:nil].y-6;
    NSInteger i=MAX(0,self.index-6)+(NSInteger)(y/29);
    if(y>=0 && i<self.items.count){self.index=i;acceptQuick();}
}
@end
static void updateQuick(void){
    NSRange cursor=sourceText.selectedRange;
    if(![preferences[@"slash"] boolValue] || (sourceScroll.hidden && !visual()) || cursor.length || !cursor.location || sourceText.hasMarkedText){dismissQuick();return;}
    NSString *s=sourceText.string;
    NSUInteger first=[s lineRangeForRange:cursor].location;
    while(first<cursor.location && ([s characterAtIndex:first]==' '||[s characterAtIndex:first]=='\t'))first++;
    if(first>=cursor.location || cursor.location-first>24 || [s characterAtIndex:first]!='/' ||
       (!quick && cursor.location-first!=1)){dismissQuick();return;}
    if(!quick){
        for(NSDictionary *card in pageText.cards){
            NSRange body=[card[@"source"] rangeValue];
            if(card[@"source"] && first>=body.location && first<=NSMaxRange(body)+1)return;
        }
    }
    NSRange range=NSMakeRange(first,cursor.location-first);
    NSString *query=[[s substringWithRange:range] substringFromIndex:1];
    NSMutableArray *matches=[NSMutableArray array];
    for(NSArray *item in quickItems())if(!query.length || [item[0] localizedCaseInsensitiveContainsString:query] || [item[2] localizedCaseInsensitiveContainsString:query])[matches addObject:item];
    if(!matches.count){dismissQuick();return;}
    NativeText *editor=visual()?pageText:sourceText;
    NSWindow *host=editor.window;
    NSRect anchor=[host.contentView convertRect:[host convertRectFromScreen:[editor firstRectForCharacterRange:editor.selectedRange actualRange:NULL]] fromView:nil];
    if(!quick){quick=[SlashMenu new];[host.contentView addSubview:quick];}
    quick.items=matches;quick.index=0;quick.query=range;quick.version=revision;
    quick.anchor=anchor;quick.cols=quick.rows=0;[quick place];
}
static BOOL quickKey(NSEvent *event){
    if(!quick)return NO;
    if(quick.cols){
        switch(event.keyCode){
            case 53:quick.cols=quick.rows=0;[quick place];return YES;
            case 123:quick.cols=MAX(1,quick.cols-1);break;
            case 124:quick.cols=MIN(24,quick.cols+1);break;
            case 125:quick.rows=MIN(100,quick.rows+1);break;
            case 126:quick.rows=MAX(1,quick.rows-1);break;
            case 36:case 76:case 48:acceptQuick();return YES;
            default:return NO;
        }
        [quick setNeedsDisplay:YES];return YES;
    }
    switch(event.keyCode){
        case 53:dismissQuick();return YES;
        case 36:case 76:case 48:acceptQuick();return YES;
        case 125:case 126:
            quick.index=(quick.index+quick.items.count+(event.keyCode==125?1:-1))%quick.items.count;
            [quick setNeedsDisplay:YES];return YES;
        case 123:case 124:dismissQuick();break;
    }
    return NO;
}
