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
// TextKit notifications invalidate the current layout. Blood owns the page
// and batches reflow requests until the input queue drains.
static bool pageReady,needsLayout,revealAfterLayout;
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
static NSColor *ink(NSString *key){return fullbleed_rgb(palette[key]?:@"#888888");}
NSColor *fullbleed_ink(NSString *name){return ink(name);}
static BOOL visual(void){return [mode isEqual:@"visual"];}
void fullbleed_redraw(bool reveal){
    needsLayout=YES;
    revealAfterLayout|=reveal;
}
bool fullbleed_needs_layout(void){return needsLayout && pageReady;}
extern void updatePickerAnchor(void);
static NSString *copied;
extern void focusEditor(void);
static NSPanel *imagePanel;
void fullbleed_keep_panel(NSPanel *panel){imagePanel=panel;}
static NSCache *syntaxCache;
extern Key fullbleed_line_at(const Key *,size_t,Key);
Key fullbleed_find_line(NSData *lines,Key pos){return fullbleed_line_at(lines.bytes,lines.length/sizeof(Key),pos);}
Key fullbleed_start_line(NSData *lines,Key i){return i<lines.length/sizeof(Key)?((const Key *)lines.bytes)[i]:0;}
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

- (void)drawViewBackgroundInRect:(NSRect)rect {
    [super drawViewBackgroundInRect:rect];
    extern void fullbleed_background(NativeText *,const NSRect *,bool,NSData *,bool,NSDictionary *,NSString *,bool,double);
    fullbleed_background(self,&rect,self.source,self.starts,visual(),preferences,copied,[palette[@"dark"] boolValue],zoom);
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
    if(self.source || !fullbleed_pointer(self,event,false,!visual() && pageReady))[super mouseDown:event];
}
@end

void fullbleed_copied(NativeText *view,NSString *text){
    copied=text;
    [view setNeedsDisplay:YES];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,NSEC_PER_SEC),dispatch_get_main_queue(),^{copied=nil;[view setNeedsDisplay:YES];});
}

_Static_assert(sizeof(NSRange)==2*sizeof(Key),"TextKit requires 64-bit ranges");
#define DISPLAY_SPANS ranges.bytes,ranges.length/sizeof(Key),fences.bytes,fences.length/sizeof(Key)
static NSRange mapped(NSRange r,BOOL toSource){
    extern void fullbleed_map_range(const Key *,size_t,const Key *,size_t,Key *,size_t,bool);
    fullbleed_map_range(DISPLAY_SPANS,(Key *)&r,2,toSource);
    return r;
}
#include "panes.m"
#include "textkit.m"
#include "editing.m"

#include "scroller.m"
extern NSScrollView *fullbleed_make_editor(id,bool);
static void startEditor(void){
    syntaxCache=[NSCache new];syntaxCache.totalCostLimit=8*1024*1024;syntaxCache.countLimit=256;
    undoManagers=[NSMutableDictionary dictionary];editorDelegate=[EditorDelegate new];
    sourceScroll=fullbleed_make_editor(editorDelegate,true);
    pageScroll=fullbleed_make_editor(editorDelegate,false);
    sourceText=sourceScroll.documentView;
    pageText=pageScroll.documentView;
    [NSNotificationCenter.defaultCenter addObserver:editorDelegate selector:@selector(scrolled:) name:NSViewBoundsDidChangeNotification object:sourceScroll.contentView];
    [NSNotificationCenter.defaultCenter addObserver:editorDelegate selector:@selector(scrolled:) name:NSViewBoundsDidChangeNotification object:pageScroll.contentView];
    [NSNotificationCenter.defaultCenter addObserver:editorDelegate selector:@selector(resized:) name:NSWindowDidResizeNotification object:nil];
}
typedef struct {
    __unsafe_unretained id source,preview,editor,reader,window,history,undoManagers,syntaxCache,imagePanel,preferences,revision;
    Key tab;
    double zoom;
    bool visual,start,ready,reveal;
    Key header,diagram;
} EditorSurfaces;
EditorSurfaces fullbleed_views(void){
    return (EditorSurfaces){sourceText,pageText,sourceScroll,pageScroll,window,history,undoManagers,syntaxCache,imagePanel,preferences,revision,
        generation.unsignedLongLongValue,zoom,visual(),[mode isEqual:@"start"],pageReady,revealAfterLayout,
        visualDraft[HeaderOffset],visualDraft[DiagramOffset]};
}
void fullbleed_editor_place(NSString *side){
    setPane(side);
    placePanes();
    updating=NO;
    fullbleed_redraw(false);
}
static void configureEditor(NSDictionary *cmd){
    dismissQuick();
    fullbleed_picker_close();
    BOOL entering=![mode isEqual:@"split"] && [cmd[@"mode"] isEqual:@"split"];
    updating=YES;
    palette=cmd[@"theme"];mode=cmd[@"mode"];zoom=[preferences[@"zoom"] doubleValue]/100;
    ratio=[preferences[@"ratio"] doubleValue];stacked=[preferences[@"vertical"] boolValue];reverse=[preferences[@"reverse"] boolValue];
    if(!visual())resetDraft();
    extern void fullbleed_configure_views(NSDictionary *,NSString *,bool,bool);
    fullbleed_configure_views(preferences,cmd[@"detached"],entering,visual());
    focusEditor();
}
void fullbleed_begin_tab(NSNumber *tab,NSString *path,NSUndoManager *manager){
    resetDraft();
    dismissQuick();
    generation=tab;
    pathForImages=path;
    history=manager;
    pageReady=needsLayout=revealAfterLayout=false;
    updating=YES;
}
void fullbleed_did_render(void){
    pageReady=true;
    needsLayout=revealAfterLayout=updating=false;
    updatePickerAnchor();
    if(visual() && visualDraft[CompletionPending]){visualDraft[CompletionPending]=0;updateQuick();}
}
void fullbleed_clear_generation(void){generation=nil;}
void fullbleed_editor_saved(Key tab,STR(path)){
    if([generation isEqual:@(tab)]){pathForImages=READ(path);fullbleed_redraw(false);}
}
void fullbleed_write_html(NSURL *url){
    NSError *err=nil;
    NSData *html=[pageText.attributedString dataFromRange:NSMakeRange(0,pageText.string.length)
        documentAttributes:@{NSDocumentTypeDocumentAttribute:NSHTMLTextDocumentType} error:&err];
    if(![html writeToURL:url options:NSDataWritingAtomic error:&err])fullbleed_report_error(err.localizedDescription?:@"Export failed");
}
