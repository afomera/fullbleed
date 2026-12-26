// AppKit draws the runs supplied by Blood. Both native text views share one
// Markdown buffer, tab generation, selection mapping and undo history.
@interface NativeText : NSTextView
@property BOOL source, resizing;
@property NSDragOperation fileOperation;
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
static NSData *ranges,*fences;
static Key visualDraft[3];
void fullbleed_set_draft(Key header,Key diagram,bool pending){
    visualDraft[0]=header;visualDraft[1]=diagram;visualDraft[2]=pending;
}
static NSColor *ink(NSString *key){return fullbleed_rgb(palette[key]?:@"#888888");}
NSColor *fullbleed_ink(NSString *name){return ink(name);}
static BOOL visual(void){return [mode isEqual:@"visual"];}
void fullbleed_layout_state(bool ready,bool dirty,bool reveal){
    pageReady=ready;needsLayout=dirty;revealAfterLayout=reveal;
}
void fullbleed_syncing(bool value){syncing=value;}
extern void fullbleed_redraw(bool);
static NSString *copied;
extern void fullbleed_text_layer(id);
static NSPanel *imagePanel;
extern void fullbleed_copy_picture(NSImage *,NSPasteboard *);
@interface PicturePanel : NSPanel @end
@implementation PicturePanel
- (void)copy:(id)sender {
    NSImageView *view=[(NSScrollView *)self.contentView documentView];
    if(view.image)fullbleed_copy_picture(view.image,NSPasteboard.generalPasteboard);
}
@end
void fullbleed_keep_panel(NSPanel *panel){imagePanel=panel;}
static NSCache *syntaxCache;
extern Key fullbleed_line_at(const Key *,size_t,Key);
Key fullbleed_find_line(NSData *lines,Key pos){return fullbleed_line_at(lines.bytes,lines.length/sizeof(Key),pos);}
Key fullbleed_start_line(NSData *lines,Key i){return i<lines.length/sizeof(Key)?((const Key *)lines.bytes)[i]:0;}
_Static_assert(sizeof(NSRange)==2*sizeof(Key),"TextKit requires 64-bit ranges");
#define DISPLAY_SPANS ranges.bytes,ranges.length/sizeof(Key),fences.bytes,fences.length/sizeof(Key)
#include "slash.m"
#include "panes.m"
extern void fullbleed_track_view(id,bool);
extern bool fullbleed_pointer(id,id,bool,bool);
extern bool fullbleed_cell_return(id);
extern bool fullbleed_source_return(id,bool,const Key *,size_t);
extern bool fullbleed_rich_type(NSPasteboard *);
extern bool fullbleed_rich_paste(id,NSPasteboard *,const Key *,size_t,const Key *,size_t);
@implementation NativeText
- (BOOL)validateUserInterfaceItem:(id<NSValidatedUserInterfaceItem>)item {
    if(item.action==@selector(paste:) && self.editable && fullbleed_rich_type(NSPasteboard.generalPasteboard))return YES;
    return [super validateUserInterfaceItem:item];
}
- (void)paste:(id)sender {
    if(self.editable && self.selectedRanges.count==1 && fullbleed_rich_paste(self,NSPasteboard.generalPasteboard,DISPLAY_SPANS))return;
    [super paste:sender];
}
- (void)pasteAsPlainText:(id)sender {[super paste:sender];}
- (BOOL)wantsUpdateLayer {return YES;}
- (void)updateLayer {fullbleed_text_layer(self);}
// NSTextView accepts file URLs as text. Route file drags to Open and keep
// AppKit's normal insertion and move behavior for text selections.
- (NSArray *)acceptableDragTypes {
    return [[super acceptableDragTypes] arrayByAddingObject:NSPasteboardTypeFileURL];
}
- (NSDragOperation)draggingEntered:(id<NSDraggingInfo>)drag {
    if(!fileDrag(drag))return [super draggingEntered:drag];
    self.fileOperation=[bridge draggingEntered:drag];
    return self.fileOperation;
}
- (NSDragOperation)draggingUpdated:(id<NSDraggingInfo>)drag {
    return fileDrag(drag)?self.fileOperation & drag.draggingSourceOperationMask:[super draggingUpdated:drag];
}
- (BOOL)prepareForDragOperation:(id<NSDraggingInfo>)drag {
    return fileDrag(drag)?self.fileOperation!=NSDragOperationNone:[super prepareForDragOperation:drag];
}
- (BOOL)performDragOperation:(id<NSDraggingInfo>)drag {
    return fileDrag(drag)?[bridge performDragOperation:drag]:[super performDragOperation:drag];
}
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
- (BOOL)shouldDrawInsertionPoint {
    NSUInteger i=self.selectedRange.location;
    if(!self.source && i<self.textStorage.length && [self.textStorage attribute:@"FBReadOnly" atIndex:i effectiveRange:nil])return NO;
    return [super shouldDrawInsertionPoint];
}
- (void)keyDown:(NSEvent *)event{
    if(quickKey(event))return;
    if((event.keyCode==36 || event.keyCode==76) && (event.modifierFlags & (NSEventModifierFlagOption|NSEventModifierFlagCommand|NSEventModifierFlagControl|NSEventModifierFlagShift))==NSEventModifierFlagOption &&
       self.editable && !updating && generation && self.selectedRanges.count==1 && (self.source || visual()) &&
       fullbleed_cell_return(self))return;
    [super keyDown:event];
}
- (void)insertNewline:(id)sender {
    if(self.source && self.editable && !updating && generation && self.selectedRanges.count==1 &&
       fullbleed_source_return(self,pageReady,fences.bytes,fences.length/sizeof(Key)))return;
    [super insertNewline:sender];
}

- (void)drawViewBackgroundInRect:(NSRect)rect {
    [super drawViewBackgroundInRect:rect];
    extern void fullbleed_background(NativeText *,const NSRect *,bool,NSData *,bool,NSDictionary *,NSString *,bool,double);
    fullbleed_background(self,&rect,self.source,self.starts,visual(),preferences,copied,[palette[@"dark"] boolValue],geometry.zoom);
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

#include "textkit.m"
#include "editing.m"

#include "scroller.m"
extern void startEditor(void);
void fullbleed_attach_editor(id delegate,id cache,id managers,NSScrollView *source,NSScrollView *page){
    editorDelegate=delegate;syntaxCache=cache;undoManagers=managers;
    sourceScroll=source;pageScroll=page;
    sourceText=source.documentView;pageText=page.documentView;
}
typedef struct {
    __unsafe_unretained id source,preview,editor,reader,window,history,undoManagers,syntaxCache,imagePanel,preferences;
    __unsafe_unretained id revision,path;
    Key tab;
    double zoom;
    bool visual,start,ready,reveal;
    Key header,diagram;
    bool pending,dirty,updating,syncing;
} EditorSurfaces;
EditorSurfaces fullbleed_views(void){
    return (EditorSurfaces){sourceText,pageText,sourceScroll,pageScroll,window,history,undoManagers,syntaxCache,imagePanel,preferences,
        revision,pathForImages,generation.unsignedLongLongValue,geometry.zoom,
        visual(),[mode isEqual:@"start"],pageReady,revealAfterLayout,
        visualDraft[0],visualDraft[1],visualDraft[2],needsLayout,updating,syncing};
}
void fullbleed_keep_style(id name,id prefs,id theme,id view){
    appearance=name;preferences=prefs;palette=theme;mode=view;
}
void fullbleed_begin_tab(NSNumber *tab,NSString *path,NSUndoManager *manager){
    generation=tab;pathForImages=path;history=manager;
}
void fullbleed_clear_generation(void){generation=nil;}
void fullbleed_document_path(NSString *path){pathForImages=path;}
NSDictionary *fullbleed_html_attributes(void){return @{NSDocumentTypeDocumentAttribute:NSHTMLTextDocumentType};}
