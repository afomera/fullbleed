// AppKit draws the runs supplied by Blood. Both native text views share one
// Markdown buffer, tab generation, selection mapping and undo history.
@interface NativeText : NSTextView
@property BOOL source, resizing;
@property NSTrackingArea *actionTracking;
@property NSData *starts;
@property NSArray<NSDictionary *> *cards;
@end
static NativeText *sourceText,*pageText;
static NSScrollView *sourceScroll,*pageScroll;
static NSDictionary *palette,*page;
static NSString *revision, *pathForImages, *lastSource;
static NSNumber *generation;
static BOOL updating,syncing;
static NSMutableDictionary *sessions;
static NSUndoManager *history;
static NSMutableData *ranges,*fences;
static CGFloat zoom=1;
// A freshly paired fence keeps its info string editable until Return.
static NSUInteger openingFence=NSNotFound,diagramDraft=NSNotFound;
static NSColor *ink(NSString *key){return rgb(palette[key]?:@"#888888");}
static NSImage *symbol(NSString *name,NSString *label){
    return [[NSImage imageWithSystemSymbolName:name accessibilityDescription:label]
        imageWithSymbolConfiguration:[NSImageSymbolConfiguration configurationWithPaletteColors:@[ink(@"muted")]]];
}
static NSImage *calloutSymbol(NSString *kind,NSString *tone){
    NSString *name=@{@"NOTE":@"info.circle",@"TIP":@"lightbulb",@"IMPORTANT":@"exclamationmark.bubble",
                     @"WARNING":@"exclamationmark.triangle",@"CAUTION":@"exclamationmark.octagon"}[kind];
    return [[NSImage imageWithSystemSymbolName:name accessibilityDescription:kind.capitalizedString]
        imageWithSymbolConfiguration:[NSImageSymbolConfiguration configurationWithPaletteColors:@[ink(tone)]]];
}
static NSFont *mono(CGFloat size){return [NSFont monospacedSystemFontOfSize:size*zoom weight:NSFontWeightRegular];}
static BOOL visual(void){return [mode isEqual:@"visual"];}
static void drawPage(void);
static void command(NSString *);
static void chooseLanguage(NSUInteger);
static void updatePickerAnchor(void);
static void edit(NSRange,NSString *,NSRange);
static void notifyEditor(BOOL);
static void selectSource(NSRange,BOOL);
static void hit(NSDictionary *);
static NSRange mapped(NSRange,BOOL);
static void exitBlock(NSDictionary *);
static NSString *copied;
static void showImage(NSImage *im,NSString *title){
    static NSPanel *panel;
    if(!panel){
        panel=[[NSPanel alloc] initWithContentRect:NSMakeRect(0,0,840,540)
            styleMask:NSWindowStyleMaskTitled|NSWindowStyleMaskClosable|NSWindowStyleMaskResizable backing:NSBackingStoreBuffered defer:NO];
        panel.title=@"Mermaid";panel.releasedWhenClosed=NO;
        panel.minSize=NSMakeSize(300,240);[panel center];
    }
    panel.title=title;
    NSScrollView *scroll=[[NSScrollView alloc] initWithFrame:panel.contentView.bounds];
    scroll.backgroundColor=ink(@"code");
    scroll.hasVerticalScroller=YES;scroll.hasHorizontalScroller=YES;scroll.autohidesScrollers=YES;
    scroll.allowsMagnification=YES;scroll.minMagnification=.05;scroll.maxMagnification=8;
    NSImageView *image=[[NSImageView alloc] initWithFrame:NSMakeRect(0,0,MAX(im.size.width+40,scroll.contentSize.width),MAX(im.size.height+40,scroll.contentSize.height))];
    image.image=im;image.imageScaling=NSImageScaleProportionallyUpOrDown;
    scroll.documentView=image;
    panel.contentView=scroll;panel.appearance=window.appearance;
    scroll.magnification=MAX(.05,MIN(scroll.contentSize.width/image.frame.size.width,scroll.contentSize.height/image.frame.size.height));
    [panel makeKeyAndOrderFront:nil];
}
extern Key fullbleed_lines(const unichar *,size_t,Key *,size_t);
extern Key fullbleed_line_at(const Key *,size_t,Key);
extern void fullbleed_edit_bounds(const unichar *,size_t,const unichar *,size_t,Key *,size_t);
static void rememberEdit(NSRange,NSString *,NSRange);
static NSData *textUnits(NSString *s){
    NSMutableData *units=[NSMutableData dataWithLength:s.length*sizeof(unichar)];
    if(s.length)[s getCharacters:units.mutableBytes range:NSMakeRange(0,s.length)];
    return units;
}
static NSUInteger lineCount(NSData *lines){return lines.length/sizeof(Key);}
static NSUInteger findLine(NSData *lines,NSUInteger pos){
    return lines.length?fullbleed_line_at(lines.bytes,lineCount(lines),pos):0;
}
static NSUInteger lineAt(NSUInteger pos){return findLine(sourceText.starts,pos);}
static NSUInteger startOfLine(NSData *lines,NSUInteger i){
    return i<lineCount(lines)?((const Key *)lines.bytes)[i]:0;
}
static NSData *lineOffsets(NSData *units){
    NSUInteger length=units.length/sizeof(unichar);
    NSMutableData *lines=[NSMutableData dataWithLength:(1+length/32)*sizeof(Key)];
    if(!length)return lines;
    Key count=fullbleed_lines(units.bytes,length,lines.mutableBytes,lineCount(lines));
    BOOL retry=count>lineCount(lines);
    lines.length=count*sizeof(Key);
    if(retry)fullbleed_lines(units.bytes,length,lines.mutableBytes,count);
    return lines;
}
static void indexLines(BOOL undo){
    static NSData *previous;
    NSString *text=sourceText.string.copy;
    NSData *units=textUnits(text);
    if(undo){
        Key bounds[3]={0};
        fullbleed_edit_bounds(previous.bytes,lastSource.length,units.bytes,text.length,bounds,3);
        NSRange old=NSMakeRange(bounds[0],bounds[1]-bounds[0]);
        rememberEdit(NSMakeRange(bounds[0],bounds[2]-bounds[0]),[lastSource substringWithRange:old],NSMakeRange(bounds[1],0));
    }
    previous=units;
    lastSource=text;
    sourceText.starts=lineOffsets(units);
    [sourceText setNeedsDisplay:YES];
}
static CGFloat gutterWidth(void){
    if (![preferences[@"numbers"] boolValue]) return 20*zoom;
    return (34+7*MAX(2,[@(lineCount(sourceText.starts)) stringValue].length))*zoom;
}
static void insertAt(NSRange,NSString *);
extern Key fullbleed_format(STR(body),Key,Key,STR(op),STR(lang),bool,Key,Key);
static void applyChange(NSDictionary *plan){
    if(!plan)return;
    edit(NSMakeRange([plan[@"start"] unsignedIntegerValue],[plan[@"length"] unsignedIntegerValue]),plan[@"text"],
         NSMakeRange([plan[@"caret"] unsignedIntegerValue],[plan[@"selected"] unsignedIntegerValue]));
}
static void formatSelection(NSRange r,NSString *op,NSString *lang,BOOL slash,NSInteger cols,NSInteger rows){
    NSString *s=sourceText.string;
    applyChange(bloodJSON(fullbleed_format(FB_TEXT(s),r.location,r.length,FB_TEXT(op),FB_TEXT(lang),slash,cols,rows)));
}
#include "slash.m"
@implementation NativeText
// Tiling a scroll bar resizes its NSTextView. AppKit then tries to center
// the insertion point, consuming the top inset or jumping a restored tab.
- (void)setFrameSize:(NSSize)size{
    BOOL nested=self.resizing;
    self.resizing=YES;
    [super setFrameSize:size];
    self.resizing=nested;
}
- (BOOL)scrollRectToVisible:(NSRect)rect{
    if(self.resizing)return NO;
    return [super scrollRectToVisible:rect];
}
- (void)keyDown:(NSEvent *)event{
    if(quickKey(event))return;
    [super keyDown:event];
}

// TextKit geometry queries can lay out the entire range. Skip every block
// outside the dirty strip and only measure the endpoints of long fences.
- (NSRange)charactersInRect:(NSRect)rect{
    NSPoint origin=self.textContainerOrigin;
    NSRect local=NSOffsetRect(NSInsetRect(rect,0,-12*zoom),-origin.x,-origin.y);
    NSRange glyphs=[self.layoutManager glyphRangeForBoundingRect:local inTextContainer:self.textContainer];
    return [self.layoutManager characterRangeForGlyphRange:glyphs actualGlyphRange:NULL];
}
- (NSUInteger)firstCard:(NSUInteger)position{
    NSUInteger lo=0,hi=self.cards.count;
    while(lo<hi){
        NSUInteger mid=(lo+hi)/2;
        if(NSMaxRange([self.cards[mid][@"range"] rangeValue])<=position)lo=mid+1;
        else hi=mid;
    }
    return lo;
}
- (NSRect)cardBounds:(NSDictionary *)card {
    NSRange r=[card[@"range"] rangeValue];
    if(!r.length || NSMaxRange(r)>self.string.length)return NSZeroRect;
    NSLayoutManager *lm=self.layoutManager;
    NSUInteger first=[lm glyphIndexForCharacterAtIndex:r.location];
    NSUInteger last=[lm glyphIndexForCharacterAtIndex:NSMaxRange(r)-1];
    NSRect box=[lm boundingRectForGlyphRange:NSMakeRange(first,1) inTextContainer:self.textContainer];
    if(last!=first)box=NSUnionRect(box,[lm boundingRectForGlyphRange:NSMakeRange(last,1) inTextContainer:self.textContainer]);
    NSPoint origin=self.textContainerOrigin;
    CGFloat pad=card[@"alert"]?11*zoom:0;
    CGFloat top=card[@"copy"]?10*zoom:pad,bottom=card[@"copy"]?8*zoom:pad;
    return NSMakeRect(origin.x,origin.y+box.origin.y-top,MAX(1,self.bounds.size.width-origin.x*2),box.size.height+top+bottom);
}
- (NSRect)copyRect:(NSRect)box {
    return NSMakeRect(NSMaxX(box)-74*zoom,NSMinY(box)+7*zoom,69*zoom,24*zoom);
}
- (NSRect)badgeRect:(NSDictionary *)card box:(NSRect)box{
    NSRange r=[card[@"range"] rangeValue];
    NSRange chars=[self.string lineRangeForRange:NSMakeRange(r.location,0)];
    if(chars.length && [self.string characterAtIndex:NSMaxRange(chars)-1]=='\n')chars.length--;
    NSRange glyphs=[self.layoutManager glyphRangeForCharacterRange:chars actualCharacterRange:NULL];
    NSRect bounds=[self.layoutManager boundingRectForGlyphRange:glyphs inTextContainer:self.textContainer];
    return NSMakeRect(box.origin.x+9*zoom,box.origin.y+7*zoom,bounds.size.width+18*zoom,23*zoom);
}
- (void)drawCodeNumbers:(NSDictionary *)card box:(NSRect)box visible:(NSRange)visible{
    if(![preferences[@"code_numbers"] boolValue] || [card[@"diagram"] boolValue])return;
    NSRange body=[card[@"body"] rangeValue];
    if(NSMaxRange(body)>self.string.length)return;
    NSFont *font=mono(12);
    NSDictionary *label=@{NSFontAttributeName:font,NSForegroundColorAttributeName:ink(@"muted")};
    NSData *lines=card[@"lines"];
    CGFloat x=NSMinX(box)+(16+8*[@(lineCount(lines)) stringValue].length)*zoom;
    NSUInteger line=findLine(lines,MAX(visible.location,body.location)-body.location);
    for(;line<lineCount(lines);line++){
        NSUInteger i=body.location+startOfLine(lines,line);
        if(i>=MIN(NSMaxRange(body),NSMaxRange(visible)))break;
        NSUInteger g=[self.layoutManager glyphIndexForCharacterAtIndex:i];
        NSRect fragment=[self.layoutManager lineFragmentRectForGlyphAtIndex:g effectiveRange:NULL];
        CGFloat offset=[self.string characterAtIndex:i]=='\n'?[self.layoutManager defaultBaselineOffsetForFont:mono(14)]:[self.layoutManager locationForGlyphAtIndex:g].y;
        CGFloat y=self.textContainerOrigin.y+fragment.origin.y+offset-[self.layoutManager defaultBaselineOffsetForFont:font];
        NSString *num=[@(line+1) stringValue];
        [num drawAtPoint:NSMakePoint(x-[num sizeWithAttributes:label].width,y) withAttributes:label];
    }
}
- (void)drawViewBackgroundInRect:(NSRect)rect {
    [super drawViewBackgroundInRect:rect];
    if(!self.source){
        NSRange visible=[self charactersInRect:rect];
        for(NSUInteger idx=[self firstCard:visible.location];idx<self.cards.count;idx++){
            NSDictionary *card=self.cards[idx];
            if([card[@"range"] rangeValue].location>=NSMaxRange(visible))break;
            NSRect box=[self cardBounds:card];
            if(!NSIntersectsRect(box,rect))continue;
            if(card[@"alert"]){
                NSColor *tone=ink(card[@"tone"]);
                NSBezierPath *panel=[NSBezierPath bezierPathWithRoundedRect:NSInsetRect(box,.5,.5) xRadius:10*zoom yRadius:10*zoom];
                [[tone colorWithAlphaComponent:[palette[@"dark"] boolValue]?.08:.055] setFill];[panel fill];
                [[tone colorWithAlphaComponent:.20] setStroke];[panel stroke];
                NSRect icon=NSMakeRect(box.origin.x+14*zoom,box.origin.y+11*zoom,18*zoom,18*zoom);
                [(NSImage *)card[@"icon"] drawInRect:icon fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1 respectFlipped:YES hints:nil];
                continue;
            }
            if(!card[@"copy"]){
                [ink(card[@"tone"]) setFill];
                [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(box.origin.x,box.origin.y,3*zoom,box.size.height) xRadius:1.5 yRadius:1.5] fill];
                continue;
            }
            NSBezierPath *shape=[NSBezierPath bezierPathWithRoundedRect:box xRadius:12 yRadius:12];
            [ink(@"code") setFill];[shape fill];[ink(@"line") setStroke];[shape stroke];
            if([card[@"opening"] boolValue]){
                [ink(@"line") setFill];
                NSRectFill(NSMakeRect(box.origin.x,box.origin.y+37*zoom,box.size.width,1));
                [self drawCodeNumbers:card box:box visible:visible];
            }else if(card[@"copy"]){
                NSRect copy=[self copyRect:box];
                [NSGraphicsContext saveGraphicsState];[shape addClip];
                [[ink(@"ink") colorWithAlphaComponent:.028] setFill];
                NSRectFill(NSMakeRect(box.origin.x,box.origin.y,box.size.width,37*zoom));
                [NSGraphicsContext restoreGraphicsState];
                NSBezierPath *pill=[NSBezierPath bezierPathWithRoundedRect:[self badgeRect:card box:box] xRadius:7 yRadius:7];
                [ink(@"hover") setFill];[pill fill];[[ink(@"muted") colorWithAlphaComponent:.26] setStroke];[pill stroke];
                NSDictionary *label=@{NSForegroundColorAttributeName:ink(@"muted"),NSFontAttributeName:[NSFont systemFontOfSize:12*zoom weight:NSFontWeightMedium]};
                BOOL diagram=[card[@"diagram"] boolValue];
                CGFloat badgeEnd=NSMaxX([self badgeRect:card box:box]);
                if(copy.origin.x>badgeEnd+8*zoom){
                    NSImage *icon=symbol(@"doc.on.doc",@"Copy");
                    [icon drawInRect:NSMakeRect(copy.origin.x+2*zoom,copy.origin.y+4*zoom,14*zoom,14*zoom) fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1 respectFlipped:YES hints:nil];
                    [([copied isEqual:card[@"copy"]]?@"Copied":@"Copy") drawAtPoint:NSMakePoint(copy.origin.x+20*zoom,copy.origin.y+3*zoom) withAttributes:label];
                }
                if((diagram||visual()) && copy.origin.x>badgeEnd+48*zoom)
                    [(diagram?@"Edit":@"↩") drawAtPoint:NSMakePoint(copy.origin.x-33*zoom,copy.origin.y+3*zoom) withAttributes:label];
                [ink(@"line") setFill];
                NSRectFill(NSMakeRect(box.origin.x,box.origin.y+37*zoom,box.size.width,1));
                [self drawCodeNumbers:card box:box visible:visible];
            }
        }
        return;
    }
    if (!lineCount(self.starts)) return;
    NSLayoutManager *lm=self.layoutManager;
    NSPoint origin=self.textContainerOrigin;
    BOOL numbers=[preferences[@"numbers"] boolValue];
    BOOL highlight=[preferences[@"current"] boolValue];
    NSFont *font=mono(12);
    NSRect visible=self.visibleRect;
    NSRect bounds=NSOffsetRect(visible,-origin.x,-origin.y);
    NSRange glyphs=[lm glyphRangeForBoundingRect:bounds inTextContainer:self.textContainer];
    NSUInteger first=lineAt([lm characterRangeForGlyphRange:glyphs actualGlyphRange:NULL].location);
    NSUInteger current=lineAt(self.selectedRange.location);
    for(NSUInteger i=first;i<lineCount(self.starts);i++){
        NSUInteger pos=startOfLine(self.starts,i);
        NSRect line;
        CGFloat baseline;
        if(pos<self.string.length){
            NSUInteger glyph=[lm glyphIndexForCharacterAtIndex:pos];
            if (glyph>=NSMaxRange(glyphs) && i>first) break;
            line=[lm lineFragmentRectForGlyphAtIndex:glyph effectiveRange:NULL];
            CGFloat offset=[lm locationForGlyphAtIndex:glyph].y;
            if([self.string characterAtIndex:pos]=='\n')offset=[lm defaultBaselineOffsetForFont:mono(14)];
            baseline=NSMinY(line)+offset;
        }else{
            line=lm.extraLineFragmentRect;
            baseline=NSMinY(line)+[lm defaultBaselineOffsetForFont:mono(14)];
        }
        if (NSMinY(line)+origin.y>NSMaxY(visible)) break;
        if(highlight && i==current){
            [[ink(@"accent") colorWithAlphaComponent:.055] setFill];
            NSRectFill(NSMakeRect(visible.origin.x,origin.y+line.origin.y,visible.size.width,line.size.height));
        }
        if(numbers){
            NSString *number=[@(i+1) stringValue];
            NSDictionary *style=@{NSFontAttributeName:font,NSForegroundColorAttributeName:i==current?ink(@"accent"):ink(@"muted")};
            CGFloat x=origin.x-15*zoom-[number sizeWithAttributes:style].width;
            [number drawAtPoint:NSMakePoint(x,origin.y+baseline-[lm defaultBaselineOffsetForFont:font]) withAttributes:style];
        }
    }
}
- (NSDictionary *)actionAt:(NSPoint)pt {
    if(self.source || !self.string.length)return nil;
    NSRange near=[self charactersInRect:NSMakeRect(0,pt.y,self.bounds.size.width,1)];
    for(NSUInteger idx=[self firstCard:near.location];idx<self.cards.count;idx++){
        NSDictionary *card=self.cards[idx];
        if([card[@"range"] rangeValue].location>=NSMaxRange(near))break;
        if(!card[@"copy"] || [card[@"opening"] boolValue])continue;
        NSRect box=[self cardBounds:card];
        if(!NSPointInRect(pt,box))continue;
        NSRect copy=[self copyRect:box],badge=[self badgeRect:card box:box];
        if(NSPointInRect(pt,badge))return @{@"kind":@"picker",@"card":card};
        if(copy.origin.x>NSMaxX(badge)+8*zoom && NSPointInRect(pt,copy))return @{@"kind":@"copy",@"card":card};
        NSRect action=NSMakeRect(copy.origin.x-42*zoom,copy.origin.y,40*zoom,copy.size.height);
        if((visual() || [card[@"diagram"] boolValue]) && copy.origin.x>NSMaxX(badge)+48*zoom && NSPointInRect(pt,action))
            return @{@"kind":@"editBlock",@"card":card};
    }
    pt.x-=self.textContainerOrigin.x;pt.y-=self.textContainerOrigin.y;
    NSLayoutManager *lm=self.layoutManager;
    NSUInteger glyph=[lm glyphIndexForPoint:pt inTextContainer:self.textContainer];
    if(glyph>=lm.numberOfGlyphs)return nil;
    NSUInteger i=[lm characterIndexForGlyphAtIndex:glyph];
    if(i>=self.string.length)return nil;
    NSDictionary *action=[self.textStorage attribute:@"FBAction" atIndex:i effectiveRange:NULL];
    if(!action || !NSPointInRect(pt,[lm boundingRectForGlyphRange:NSMakeRange(glyph,1) inTextContainer:self.textContainer]))return nil;
    NSTextAttachment *attachment=[self.textStorage attribute:NSAttachmentAttributeName atIndex:i effectiveRange:NULL];
    if(attachment.image && [@[@"diagram",@"image"] containsObject:action[@"kind"]])
        return @{@"kind":@"enlarge",@"image":attachment.image,@"title":[action[@"kind"] isEqual:@"diagram"]?@"Mermaid":@"Image"};
    return action;
}
- (void)updateTrackingAreas{
    [super updateTrackingAreas];
    if(self.source)return;
    if(self.actionTracking)[self removeTrackingArea:self.actionTracking];
    self.actionTracking=[[NSTrackingArea alloc] initWithRect:NSZeroRect options:NSTrackingMouseMoved|NSTrackingCursorUpdate|NSTrackingActiveInActiveApp|NSTrackingInVisibleRect owner:self userInfo:nil];
    [self addTrackingArea:self.actionTracking];
}
- (void)cursorUpdate:(NSEvent *)event{
    if(self.source){[super cursorUpdate:event];return;}
    NSPoint pt=[self convertPoint:event.locationInWindow fromView:nil];
    [([self actionAt:pt]?NSCursor.pointingHandCursor:NSCursor.IBeamCursor) set];
}
- (void)mouseMoved:(NSEvent *)event{
    [super mouseMoved:event];
    if(!self.source)[self cursorUpdate:event];
}
- (void)mouseDown:(NSEvent *)event {
    dismissQuick();
    NSDictionary *action=[self actionAt:[self convertPoint:event.locationInWindow fromView:nil]];
    if(!action && !self.source && !visual() && event.clickCount==2 && page){
        NSUInteger pos=[self characterIndexForInsertionAtPoint:[self convertPoint:event.locationInWindow fromView:nil]];
        if(pos!=NSNotFound){
            selectSource(mapped(NSMakeRange(pos,0),YES),YES);
            enqueue(@{@"op":@"write"});
            return;
        }
    }
    if(!action){[super mouseDown:event];return;}
    NSDictionary *card=action[@"card"];NSString *kind=action[@"kind"];
    if([kind isEqual:@"picker"])chooseLanguage([card[@"fence"] unsignedIntegerValue]);
    else if([kind isEqual:@"copy"]){
        [NSPasteboard.generalPasteboard clearContents];
        [NSPasteboard.generalPasteboard setString:card[@"copy"] forType:NSPasteboardTypeString];
        copied=card[@"copy"];[self setNeedsDisplay:YES];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,NSEC_PER_SEC),dispatch_get_main_queue(),^{copied=nil;[self setNeedsDisplay:YES];});
    }else if([kind isEqual:@"editBlock"]){
        if([card[@"diagram"] boolValue]){
            selectSource([card[@"source"] rangeValue],YES);enqueue(@{@"op":@"write"});
        }else exitBlock(card);
    }else if([kind isEqual:@"enlarge"])showImage(action[@"image"],action[@"title"]);
    else hit(action);
}
@end

// The Blood highlighter returns malloc-owned UTF-8 runs for TextKit.
extern uintptr_t fb_syntax(const char *,size_t,const char *,size_t);
static NSCache *syntaxCache;
static NSString *syntaxRuns(NSString *key,NSString *text){
    NSArray *idKey=@[key,text];
    NSString *found=[syntaxCache objectForKey:idKey];
    if(found)return found;
    char *raw=(char *)fb_syntax(key.UTF8String,[key lengthOfBytesUsingEncoding:NSUTF8StringEncoding],
        text.UTF8String,[text lengthOfBytesUsingEncoding:NSUTF8StringEncoding]);
    if(!raw)return nil;
    NSString *value=[NSString stringWithUTF8String:raw];
    free(raw);
    if(value)[syntaxCache setObject:value forKey:idKey cost:(text.length+value.length)*2];
    return value;
}

typedef struct {NSRange source,shown;} TextSpan;
static NSUInteger translate(NSUInteger pos,BOOL toSource,BOOL trailing){
    _Static_assert(sizeof(TextSpan)==4*sizeof(Key),"TextKit requires 64-bit ranges");
    extern Key fullbleed_translate(const Key *,size_t,const Key *,size_t,Key,bool,bool);
    return ranges.length?fullbleed_translate(ranges.bytes,ranges.length/sizeof(Key),
        fences.bytes,fences.length/sizeof(Key),pos,toSource,trailing):0;
}
static NSRange mapped(NSRange r,BOOL toSource){
    NSUInteger a=translate(r.location,toSource,NO);
    NSUInteger b=r.length?translate(NSMaxRange(r),toSource,YES):a;
    return NSMakeRange(a,b>a?b-a:0);
}
static NSRange safeRange(NSRange range,NSUInteger length){
    NSUInteger a=MIN(range.location,length);
    return NSMakeRange(a,MIN(length-a,range.length));
}
#include "panes.m"
#include "textkit.m"
#include "editing.m"

#include "scroller.m"
static NSScrollView *makeEditor(BOOL source){
    NSScrollView *scroll=[[NSScrollView alloc] initWithFrame:NSMakeRect(0,0,600,700)];
    scroll.wantsLayer=YES;
    scroll.automaticallyAdjustsContentInsets=NO;
    scroll.verticalScroller=[[EditorScroller alloc] initWithFrame:NSMakeRect(0,0,15,200)];
    scroll.hasVerticalScroller=YES;scroll.autohidesScrollers=YES;
    scroll.borderType=NSNoBorder;scroll.drawsBackground=YES;
    NativeText *text=[[NativeText alloc] initWithFrame:NSMakeRect(0,0,scroll.contentSize.width,scroll.contentSize.height)];
    text.source=source;text.delegate=editorDelegate;
    text.verticallyResizable=YES;text.horizontallyResizable=NO;
    text.minSize=NSMakeSize(0,scroll.contentSize.height);text.maxSize=NSMakeSize(CGFLOAT_MAX,CGFLOAT_MAX);
    text.autoresizingMask=NSViewWidthSizable;
    text.textContainer.containerSize=NSMakeSize(scroll.contentSize.width,CGFLOAT_MAX);
    text.textContainer.widthTracksTextView=YES;
    text.textContainer.lineFragmentPadding=0;
    text.richText=NO;text.importsGraphics=NO;text.allowsUndo=NO;
    text.automaticQuoteSubstitutionEnabled=NO;text.automaticDashSubstitutionEnabled=NO;
    text.automaticTextReplacementEnabled=NO;text.automaticSpellingCorrectionEnabled=NO;
    text.automaticLinkDetectionEnabled=NO;text.usesFindBar=YES;
    text.usesFontPanel=NO;text.drawsBackground=YES;
    scroll.documentView=text;
    scroll.contentView.postsBoundsChangedNotifications=YES;
    [NSNotificationCenter.defaultCenter addObserver:editorDelegate selector:@selector(scrolled:) name:NSViewBoundsDidChangeNotification object:scroll.contentView];
    if(source)sourceText=text;else pageText=text;
    return scroll;
}
static void startEditor(void){
    syntaxCache=[NSCache new];syntaxCache.totalCostLimit=8*1024*1024;syntaxCache.countLimit=256;
    NSData *packed=[NSData dataWithContentsOfURL:[resources URLByAppendingPathComponent:@"Languages.xz"]];
    NSData *badges=[packed decompressedDataUsingAlgorithm:NSDataCompressionAlgorithmLZMA error:nil];
    icons=badges?[NSPropertyListSerialization propertyListWithData:badges options:0 format:nil error:nil]:nil;
    sessions=[NSMutableDictionary dictionary];editorDelegate=[EditorDelegate new];
    outlineEdge=[SidebarEdge new];outlineEdge.right=YES;
    outlineEdge.toolTip=@"Drag to resize the outline. Double-click to reset.";
    sidebarEdge=[SidebarEdge new];
    sidebarEdge.toolTip=@"Drag to resize the sidebar. Double-click to reset.";
    sourceScroll=makeEditor(YES);pageScroll=makeEditor(NO);lineDivider=[SplitHandle new];
    [window.contentView addSubview:lineDivider];
    grip=[PaneGrip new];grip.toolTip=@"Drag to move Preview to an edge or out of the window. Click for pane options.";
    grip.accessibilityLabel=@"Move Preview";
    [window.contentView addSubview:grip];
    [NSNotificationCenter.defaultCenter addObserver:editorDelegate selector:@selector(resized:) name:NSWindowDidResizeNotification object:nil];
}
static void focusEditor(void){
    if([mode isEqual:@"start"]){[window makeFirstResponder:nil];return;}
    NativeText *focus=sourceScroll.hidden?pageText:sourceText;
    [focus.window makeFirstResponder:focus];
}
static void configureEditor(NSDictionary *cmd){
    dismissQuick();closePicker();
    if(searchBar.superview)[searchBar dismiss:nil];
    NSScrollView *visiblePane=sourceScroll.hidden?pageScroll:sourceScroll;
    BOOL enteringSplit=![mode isEqual:@"split"] && [cmd[@"mode"] isEqual:@"split"];
    BOOL alignTop=enteringSplit && [preferences[@"sync"] boolValue] && visiblePane.contentView.bounds.origin.y==0;
    updating=YES;
    palette=cmd[@"theme"];mode=cmd[@"mode"];zoom=[preferences[@"zoom"] doubleValue]/100;
    ratio=[preferences[@"ratio"] doubleValue];stacked=[preferences[@"vertical"] boolValue];reverse=[preferences[@"reverse"] boolValue];
    sourceScroll.backgroundColor=sourceText.backgroundColor=ink(@"editor");
    pageScroll.backgroundColor=pageText.backgroundColor=ink(@"paper");
    for(NativeText *v in @[sourceText,pageText]){
        v.insertionPointColor=ink(@"accent");
        v.selectedTextAttributes=@{NSBackgroundColorAttributeName:ink(@"selected"),NSForegroundColorAttributeName:ink(@"ink")};
        v.textColor=ink(@"ink");
    }
    if(!page)setEditorInsets(nil);
    if(!visual())openingFence=diagramDraft=NSNotFound;
    pageText.editable=visual();pageText.selectable=YES;
    BOOL wrap=[preferences[@"wrap"] boolValue];
    sourceScroll.hasHorizontalScroller=!wrap;sourceText.horizontallyResizable=!wrap;
    sourceText.textContainer.containerSize=NSMakeSize(wrap?MAX(1,sourceScroll.contentSize.width-2*gutterWidth()):CGFLOAT_MAX,CGFLOAT_MAX);
    sourceText.textContainer.widthTracksTextView=wrap;
    sourceText.autoresizingMask=wrap?NSViewWidthSizable:NSViewNotSizable;
    [sourceText setFrameSize:NSMakeSize(sourceScroll.contentSize.width,sourceText.frame.size.height)];
    setPane(cmd[@"detached"]);placePanes();
    [grip setNeedsDisplay:YES];[lineDivider setNeedsDisplay:YES];[window invalidateCursorRectsForView:lineDivider];
    updating=NO;
    drawPage();
    // The previously hidden pane may still have a scroll offset from Visual
    // or Preview. Restore the full margin when entering Split from the top.
    if(alignTop){
        NSScrollView *other=visiblePane==pageScroll?sourceScroll:pageScroll;
        NSPoint origin=other.contentView.bounds.origin;
        if(origin.y!=0)[other.contentView scrollToPoint:NSMakePoint(origin.x,0)];
    }
    focusEditor();
}
static NSPoint restoreSource,restorePage;
static BOOL restoring;
static void loadEditor(NSDictionary *cmd){
    openingFence=diagramDraft=NSNotFound;
    dismissQuick();closePicker();
    if(searchBar.superview)[searchBar dismiss:nil];
    if(generation && ![generation isEqual:cmd[@"generation"]]){
        sessions[generation]=@{@"history":history,@"selection":[NSValue valueWithRange:sourceText.selectedRange],
           @"source":[NSValue valueWithPoint:sourceScroll.contentView.bounds.origin],@"page":[NSValue valueWithPoint:pageScroll.contentView.bounds.origin]};
    }
    generation=cmd[@"generation"];pathForImages=cmd[@"mode"];page=nil;
    NSDictionary *saved=sessions[generation];
    [sessions removeObjectForKey:generation];
    history=saved[@"history"]?:[NSUndoManager new];
    history.groupsByEvent=NO;history.levelsOfUndo=250;
    updating=YES;
    sourceText.string=cmd[@"text"];
    indexLines(NO);revision=NSUUID.UUID.UUIDString;
    sourceText.selectedRange=safeRange([saved[@"selection"] rangeValue],lastSource.length);
    restoreSource=[saved[@"source"] pointValue];restorePage=[saved[@"page"] pointValue];restoring=YES;
    updating=NO;
    focusEditor();
}
static void editorCommand(NSDictionary *cmd){
    NSString *op=cmd[@"op"];
    if([op isEqual:@"configure"]){configureEditor(cmd);return;}
    if([op isEqual:@"load"]){loadEditor(cmd);return;}
    if([op isEqual:@"page"]){
        page=cmd;drawPage();
        if(visual() && quickPending){quickPending=NO;updateQuick();}
        if(restoring){
            updating=YES;restoring=NO;
            [window.contentView layoutSubtreeIfNeeded];
            [sourceText.layoutManager ensureLayoutForTextContainer:sourceText.textContainer];
            [pageText.layoutManager ensureLayoutForTextContainer:pageText.textContainer];
            [sourceScroll.contentView scrollToPoint:restoreSource];[pageScroll.contentView scrollToPoint:restorePage];
            updating=NO;
        }else if(visual() && ![cmd[@"refresh"] boolValue])[pageText scrollRangeToVisible:pageText.selectedRange];
        return;
    }
    if([op isEqual:@"forget"]){
        [sessions removeObjectForKey:cmd[@"index"]];
        if([generation isEqual:cmd[@"index"]])generation=nil;
        return;
    }
    if([op isEqual:@"saved"]){pathForImages=cmd[@"text"];drawPage();return;}
    if([op isEqual:@"jump"]){
        NSUInteger index=MIN(lineCount(sourceText.starts),MAX(1,[cmd[@"index"] unsignedIntegerValue]))-1;
        NSRange r=NSMakeRange(startOfLine(sourceText.starts,index),0);
        selectSource(r,YES);
        [pageText scrollRangeToVisible:safeRange(mapped(r,NO),pageText.string.length)];return;
    }
    if([op isEqual:@"export"]){
        NSSavePanel *panel=[NSSavePanel savePanel];
        panel.nameFieldStringValue=[(document.length?document.lastPathComponent.stringByDeletingPathExtension:@"Preview") stringByAppendingString:@".html"];
        if(panel.runModal==NSModalResponseOK){
            NSError *err=nil;
            NSData *html=[pageText.attributedString dataFromRange:NSMakeRange(0,pageText.string.length) documentAttributes:@{NSDocumentTypeDocumentAttribute:NSHTMLTextDocumentType} error:&err];
            if(![html writeToURL:panel.URL options:NSDataWritingAtomic error:&err])error(err.localizedDescription?:@"Export failed");
        }
        return;
    }
    if([op isEqual:@"print"]){[pageText print:nil];return;}
    command(op);
}
