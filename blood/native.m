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
static NSDictionary *palette;
static NSData *page;
static NSString *revision, *pathForImages, *lastSource;
static NSNumber *generation;
static BOOL updating,syncing;
static NSMutableDictionary *undoManagers;
static NSUndoManager *history;
static NSMutableData *ranges,*fences;
static CGFloat zoom=1;
// A freshly paired fence keeps its info string editable until Return.
enum { HeaderOffset, DiagramOffset, CompletionPending, DraftCount };
static Key visualDraft[DraftCount]={NSNotFound,NSNotFound,0};
static void resetDraft(void){
    visualDraft[HeaderOffset]=visualDraft[DiagramOffset]=NSNotFound;
    visualDraft[CompletionPending]=0;
}
static NSColor *ink(NSString *key){return rgb(palette[key]?:@"#888888");}
static NSImage *symbol(NSString *name,NSString *label){
    return [[NSImage imageWithSystemSymbolName:name accessibilityDescription:label]
        imageWithSymbolConfiguration:[NSImageSymbolConfiguration configurationWithPaletteColors:@[ink(@"muted")]]];
}
static NSImage *calloutSymbol(NSString *name,NSString *kind,NSString *tone){
    return [[NSImage imageWithSystemSymbolName:name accessibilityDescription:kind.capitalizedString]
        imageWithSymbolConfiguration:[NSImageSymbolConfiguration configurationWithPaletteColors:@[ink(tone)]]];
}
static NSFont *mono(CGFloat size){return [NSFont monospacedSystemFontOfSize:size*zoom weight:NSFontWeightRegular];}
static BOOL visual(void){return [mode isEqual:@"visual"];}
static void drawPage(void);
static void chooseLanguage(NSUInteger);
static void updatePickerAnchor(void);
static void edit(NSRange,NSString *,NSRange);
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
        panel.releasedWhenClosed=NO;
        panel.minSize=NSMakeSize(300,240);[panel center];
    }
    panel.title=title;
    NSScrollView *scroll=[[NSScrollView alloc] initWithFrame:panel.contentView.bounds];
    scroll.backgroundColor=ink(@"code");
    scroll.hasVerticalScroller=YES;scroll.hasHorizontalScroller=YES;scroll.autohidesScrollers=YES;
    extern void fullbleed_picture_zoom(double *,size_t,double,double,double,double);
    double fit[5];
    fullbleed_picture_zoom(fit,5,im.size.width,im.size.height,scroll.contentSize.width,scroll.contentSize.height);
    scroll.allowsMagnification=YES;scroll.minMagnification=fit[2];scroll.maxMagnification=fit[3];
    NSImageView *image=[[NSImageView alloc] initWithFrame:NSMakeRect(0,0,fit[0],fit[1])];
    image.image=im;image.imageScaling=NSImageScaleProportionallyUpOrDown;
    scroll.documentView=image;
    panel.contentView=scroll;panel.appearance=window.appearance;
    scroll.magnification=fit[4];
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
- (NSRect)cardBounds:(NSDictionary *)card {
    extern NSRect fullbleed_card_bounds(NativeText *,NSDictionary *,double);
    return fullbleed_card_bounds(self,card,zoom);
}
- (NSRect)badgeRect:(NSDictionary *)card box:(NSRect)box{
    extern NSRect fullbleed_badge_box(NativeText *,NSDictionary *,const NSRect *,double);
    return fullbleed_badge_box(self,card,&box,zoom);
}
Key fullbleed_start_line(NSData *lines,Key index){return startOfLine(lines,index);}
Key fullbleed_find_line(NSData *lines,Key pos){return findLine(lines,pos);}
NSColor *fullbleed_ink(NSString *name){return ink(name);}
NSImage *fullbleed_symbol(NSString *name,NSString *title){return symbol(name,title);}
NSFont *fullbleed_mono(double size){return mono(size);}
NSDictionary *fullbleed_label(double size,bool fixed,NSColor *color,double kern){
    NSFont *font=fixed?[NSFont monospacedSystemFontOfSize:size weight:NSFontWeightRegular]:[NSFont systemFontOfSize:size weight:NSFontWeightMedium];
    return @{NSFontAttributeName:font,NSForegroundColorAttributeName:color,NSKernAttributeName:@(kern)};
}
- (void)drawViewBackgroundInRect:(NSRect)rect {
    [super drawViewBackgroundInRect:rect];
    extern void fullbleed_background(NativeText *,const NSRect *,bool,NSData *,bool,NSDictionary *,NSString *,bool,double);
    fullbleed_background(self,&rect,self.source,self.starts,visual(),preferences,copied,[palette[@"dark"] boolValue],zoom);
}
NSDictionary *fullbleed_card_action(NSDictionary *card,NSString *kind){return @{@"kind":kind,@"card":card};}
NSDictionary *fullbleed_glyph_action(NativeText *view,Key i){
    NSDictionary *action=[view.textStorage attribute:@"FBAction" atIndex:i effectiveRange:NULL];
    NSTextAttachment *attachment=[view.textStorage attribute:NSAttachmentAttributeName atIndex:i effectiveRange:NULL];
    if(attachment.image && [action[@"zoom"] length])
        return @{@"kind":@"enlarge",@"image":attachment.image,@"title":action[@"zoom"]};
    return action;
}
- (NSDictionary *)actionAt:(NSPoint)pt {
    extern NSDictionary *fullbleed_hit(NativeText *,double,double,double,bool);
    return self.source?nil:fullbleed_hit(self,pt.x,pt.y,zoom,visual());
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
_Static_assert(sizeof(TextSpan)==4*sizeof(Key),"TextKit requires 64-bit ranges");
#define DISPLAY_SPANS ranges.bytes,ranges.length/sizeof(Key),fences.bytes,fences.length/sizeof(Key)
static NSRange mapped(NSRange r,BOOL toSource){
    extern void fullbleed_map_range(const Key *,size_t,const Key *,size_t,Key *,size_t,bool);
    Key range[]={r.location,r.length};
    fullbleed_map_range(DISPLAY_SPANS,range,2,toSource);
    return NSMakeRange(range[0],range[1]);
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
    undoManagers=[NSMutableDictionary dictionary];editorDelegate=[EditorDelegate new];
    sourceScroll=makeEditor(YES);pageScroll=makeEditor(NO);
    [NSNotificationCenter.defaultCenter addObserver:editorDelegate selector:@selector(resized:) name:NSWindowDidResizeNotification object:nil];
}
static void focusEditor(void){
    if([mode isEqual:@"start"]){[window makeFirstResponder:nil];return;}
    NativeText *focus=sourceScroll.hidden?pageText:sourceText;
    [focus.window makeFirstResponder:focus];
}
static void configureEditor(NSDictionary *cmd){
    dismissQuick();closePicker();
    NSScrollView *visiblePane=sourceScroll.hidden?pageScroll:sourceScroll;
    BOOL enteringSplit=![mode isEqual:@"split"] && [cmd[@"mode"] isEqual:@"split"];
    BOOL alignTop=enteringSplit && [preferences[@"sync"] boolValue] && visiblePane.contentView.bounds.origin.y==0;
    updating=YES;
    figurePalette=nil;palette=cmd[@"theme"];mode=cmd[@"mode"];zoom=[preferences[@"zoom"] doubleValue]/100;
    ratio=[preferences[@"ratio"] doubleValue];stacked=[preferences[@"vertical"] boolValue];reverse=[preferences[@"reverse"] boolValue];
    sourceScroll.backgroundColor=sourceText.backgroundColor=ink(@"editor");
    pageScroll.backgroundColor=pageText.backgroundColor=ink(@"paper");
    for(NativeText *v in @[sourceText,pageText]){
        v.insertionPointColor=ink(@"accent");
        v.selectedTextAttributes=@{NSBackgroundColorAttributeName:ink(@"selected"),NSForegroundColorAttributeName:ink(@"ink")};
        v.textColor=ink(@"ink");
    }
    if(!page)setEditorInsets(nil);
    if(!visual())resetDraft();
    pageText.editable=visual();pageText.selectable=YES;
    BOOL wrap=[preferences[@"wrap"] boolValue];
    sourceScroll.hasHorizontalScroller=!wrap;sourceText.horizontallyResizable=!wrap;
    sourceText.textContainer.containerSize=NSMakeSize(wrap?MAX(1,sourceScroll.contentSize.width-2*gutterWidth()):CGFLOAT_MAX,CGFLOAT_MAX);
    sourceText.textContainer.widthTracksTextView=wrap;
    sourceText.autoresizingMask=wrap?NSViewWidthSizable:NSViewNotSizable;
    [sourceText setFrameSize:NSMakeSize(sourceScroll.contentSize.width,sourceText.frame.size.height)];
    setPane(cmd[@"detached"]);placePanes();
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
Key fullbleed_editor_position(Key *selection,size_t n,double *offsets,size_t count){
    if(!generation || n!=2 || count!=4)return 0;
    NSRange r=sourceText.selectedRange;
    NSPoint a=sourceScroll.contentView.bounds.origin,b=pageScroll.contentView.bounds.origin;
    selection[0]=r.location;selection[1]=r.length;
    offsets[0]=a.x;offsets[1]=a.y;offsets[2]=b.x;offsets[3]=b.y;
    return generation.unsignedLongLongValue;
}
void fullbleed_scroll_editor(double x,double y,double px,double py){
    updating=YES;
    [window.contentView layoutSubtreeIfNeeded];
    [sourceText.layoutManager ensureLayoutForTextContainer:sourceText.textContainer];
    [pageText.layoutManager ensureLayoutForTextContainer:pageText.textContainer];
    [sourceScroll.contentView scrollToPoint:NSMakePoint(x,y)];
    [pageScroll.contentView scrollToPoint:NSMakePoint(px,py)];
    updating=NO;
}
void fullbleed_load_editor(Key tab,STR(body),STR(path),Key start,Key length){
    resetDraft();
    dismissQuick();closePicker();
    generation=@(tab);pathForImages=READ(path);page=nil;
    history=undoManagers[generation];
    if(!history){
        history=[NSUndoManager new];history.groupsByEvent=NO;history.levelsOfUndo=250;
        undoManagers[generation]=history;
    }
    updating=YES;
    sourceText.string=READ(body);
    indexLines(NO);revision=NSUUID.UUID.UUIDString;
    sourceText.selectedRange=safeRange(NSMakeRange(start,length),lastSource.length);
    updating=NO;
    focusEditor();
}
bool fullbleed_editor_page(Key tab,STR(payload)){
    if(![generation isEqual:@(tab)])return false;
    page=[NSData dataWithBytes:payload length:payloadLen];
    drawPage();
    if(visual() && visualDraft[CompletionPending]){visualDraft[CompletionPending]=0;updateQuick();}
    return visual();
}
void fullbleed_editor_reveal(void){[pageText scrollRangeToVisible:pageText.selectedRange];}
void fullbleed_editor_forget(Key tab){
    [undoManagers removeObjectForKey:@(tab)];
    if([generation isEqual:@(tab)])generation=nil;
}
void fullbleed_editor_saved(Key tab,STR(path)){
    if([generation isEqual:@(tab)]){pathForImages=READ(path);drawPage();}
}
void fullbleed_editor_jump(Key line){
    NSUInteger index=MIN(lineCount(sourceText.starts),MAX(1,line))-1;
    NSRange r=NSMakeRange(startOfLine(sourceText.starts,index),0);
    selectSource(r,YES);
    [pageText scrollRangeToVisible:safeRange(mapped(r,NO),pageText.string.length)];
}
void fullbleed_print_page(void){[pageText print:nil];}
void fullbleed_export_page(STR(name)){
    NSSavePanel *panel=[NSSavePanel savePanel];
    panel.nameFieldStringValue=READ(name);
    if(panel.runModal!=NSModalResponseOK)return;
    NSError *err=nil;
    NSData *html=[pageText.attributedString dataFromRange:NSMakeRange(0,pageText.string.length)
        documentAttributes:@{NSDocumentTypeDocumentAttribute:NSHTMLTextDocumentType} error:&err];
    if(![html writeToURL:panel.URL options:NSDataWritingAtomic error:&err])error(err.localizedDescription?:@"Export failed");
}
