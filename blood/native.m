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
NSImage *fullbleed_icon(NSString *name,NSString *label,NSString *tone){
    return [[NSImage imageWithSystemSymbolName:name accessibilityDescription:label]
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
    panel.appearance=window.appearance;
    NSScrollView *scroll=[[NSScrollView alloc] initWithFrame:panel.contentView.bounds];
    extern void fullbleed_zoom_view(NSPanel *,NSScrollView *,NSImage *,NSString *);
    fullbleed_zoom_view(panel,scroll,im,title);
}
extern NSData *fullbleed_index_lines(NSString *,NSString *,id);
extern Key fullbleed_line_at(const Key *,size_t,Key);
static NSUInteger lineCount(NSData *lines){return lines.length/sizeof(Key);}
static NSUInteger findLine(NSData *lines,NSUInteger pos){
    return lines.length?fullbleed_line_at(lines.bytes,lineCount(lines),pos):0;
}
static NSUInteger lineAt(NSUInteger pos){return findLine(sourceText.starts,pos);}
static NSUInteger startOfLine(NSData *lines,NSUInteger i){
    return i<lineCount(lines)?((const Key *)lines.bytes)[i]:0;
}
static void indexLines(BOOL undo){
    NSString *text=sourceText.string.copy;
    sourceText.starts=fullbleed_index_lines(text,undo?lastSource:nil,history);
    lastSource=text;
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
extern void fullbleed_track_view(id,bool);
extern bool fullbleed_pointer(id,id,bool,bool);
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
NSImage *fullbleed_symbol(NSString *name,NSString *title){return fullbleed_icon(name,title,@"muted");}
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
    if(!self.source)fullbleed_track_view(self,false);
}
- (void)cursorUpdate:(NSEvent *)event{
    if(self.source)[super cursorUpdate:event];
    else fullbleed_pointer(self,event,true,false);
}
- (void)mouseMoved:(NSEvent *)event{
    [super mouseMoved:event];
    if(!self.source)[self cursorUpdate:event];
}
- (void)mouseDown:(NSEvent *)event {
    dismissQuick();
    if(self.source || !fullbleed_pointer(self,event,false,!visual() && page))[super mouseDown:event];
}
@end

void fullbleed_pointer_write(NSRange r,bool preview){
    selectSource(preview?mapped(r,YES):r,YES);
    enqueue(@{@"op":@"write"});
}
void fullbleed_pointer_exit(NSDictionary *card){exitBlock(card);}
void fullbleed_pointer_image(NSImage *image,NSString *title){showImage(image,title);}
void fullbleed_pointer_hit(NSDictionary *action){hit(action);}
void fullbleed_copied(NativeText *view,NSString *text){
    copied=text;
    [view setNeedsDisplay:YES];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,NSEC_PER_SEC),dispatch_get_main_queue(),^{copied=nil;[view setNeedsDisplay:YES];});
}

// The Blood highlighter returns malloc-owned UTF-8 runs for TextKit.
extern uintptr_t fb_syntax(const char *,size_t,const char *,size_t);
static NSCache *syntaxCache;
static NSString *syntaxRuns(NSString *key,NSString *text){
    NSArray *idKey=@[key,text];
    NSString *found=[syntaxCache objectForKey:idKey];
    if(found)return found;
    char *raw=(char *)fb_syntax(FB_TEXT(key),FB_TEXT(text));
    if(!raw)return nil;
    NSString *value=[[NSString alloc] initWithBytesNoCopy:raw length:strlen(raw) encoding:NSUTF8StringEncoding freeWhenDone:YES];
    if(value)[syntaxCache setObject:value forKey:idKey cost:(text.length+value.length)*2];
    return value;
}

typedef struct {NSRange source,shown;} TextSpan;
_Static_assert(sizeof(TextSpan)==4*sizeof(Key),"TextKit requires 64-bit ranges");
#define DISPLAY_SPANS ranges.bytes,ranges.length/sizeof(Key),fences.bytes,fences.length/sizeof(Key)
static NSRange mapped(NSRange r,BOOL toSource){
    extern void fullbleed_map_range(const Key *,size_t,const Key *,size_t,Key *,size_t,bool);
    fullbleed_map_range(DISPLAY_SPANS,(Key *)&r,2,toSource);
    return r;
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
    NativeText *text=[[NativeText alloc] initWithFrame:scroll.bounds];
    EditorScroller *bar=[[EditorScroller alloc] initWithFrame:NSMakeRect(0,0,15,200)];
    extern void fullbleed_setup_text(NSScrollView *,NativeText *,EditorScroller *,EditorDelegate *,bool);
    fullbleed_setup_text(scroll,text,bar,editorDelegate,source);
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
typedef struct {void *source,*preview,*editor,*reader,*window;Key tab;} EditorViews;
EditorViews fullbleed_views(void){
    return (EditorViews){(__bridge void *)sourceText,(__bridge void *)pageText,
        (__bridge void *)sourceScroll,(__bridge void *)pageScroll,(__bridge void *)window,generation.unsignedLongLongValue};
}
void fullbleed_editor_place(NSString *side){
    setPane(side);
    placePanes();
    updating=NO;
    drawPage();
}
static void configureEditor(NSDictionary *cmd){
    dismissQuick();closePicker();
    BOOL entering=![mode isEqual:@"split"] && [cmd[@"mode"] isEqual:@"split"];
    updating=YES;
    figurePalette=nil;palette=cmd[@"theme"];mode=cmd[@"mode"];zoom=[preferences[@"zoom"] doubleValue]/100;
    ratio=[preferences[@"ratio"] doubleValue];stacked=[preferences[@"vertical"] boolValue];reverse=[preferences[@"reverse"] boolValue];
    if(!page)setEditorInsets(nil);
    if(!visual())resetDraft();
    extern void fullbleed_configure_views(NSDictionary *,NSString *,bool,bool,double);
    fullbleed_configure_views(preferences,cmd[@"detached"],entering,visual(),gutterWidth());
    focusEditor();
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
    if(![html writeToURL:panel.URL options:NSDataWritingAtomic error:&err])fullbleed_report_error(err.localizedDescription?:@"Export failed");
}
