extern void fullbleed_editor_event(NSString *,NSRange,id,NSRange,NSTextView *,NSTextView *,NSUndoManager *,
    NSString *,NSNumber *,bool,bool,bool,Key *,size_t,const Key *,size_t,const Key *,size_t);
static void editorEvent(NSString *op,NSRange r,id value,NSRange after){
    if(updating || !generation)return;
    fullbleed_editor_event(op,r,value,after,sourceText,pageText,history,lastSource,generation,
        !sourceScroll.hidden,visual(),page!=nil,visualDraft,DraftCount,DISPLAY_SPANS);
}
static const NSRange caret={0,0};
static void selectSource(NSRange r,BOOL reveal){editorEvent(reveal?@"reveal":@"select",r,nil,caret);}
static void edit(NSRange r,NSString *text,NSRange selected){editorEvent(@"edit",r,text,selected);}
static void insertAt(NSRange r,NSString *text){edit(r,text,NSMakeRange(r.location+text.length,0));}
static void exitBlock(NSDictionary *card){
    editorEvent(@"exit",[card[@"source"] rangeValue],nil,NSMakeRange([card[@"fence"] unsignedIntegerValue],0));
}
static void hit(NSDictionary *action){editorEvent(@"hit",caret,action,caret);}
extern void fullbleed_remember_edit(NSUndoManager *,NSRange,NSString *,NSRange);
static void rememberEdit(NSRange r,NSString *old,NSRange selection){fullbleed_remember_edit(history,r,old,selection);}
void fullbleed_register_edit(NSRange r,NSString *old,NSRange selection){
    [history registerUndoWithTarget:sourceText handler:^(NativeText *target){edit(r,old,selection);}];
}
void fullbleed_updating(bool value){updating=value;}
NSString *fullbleed_reindex(bool undo){
    indexLines(undo);
    revision=NSUUID.UUID.UUIDString;
    page=nil;
    return lastSource;
}
void fullbleed_update_quick(void){updateQuick();}
void fullbleed_redraw(void){drawPage();}
void fullbleed_choose_language(Key start){chooseLanguage(start);}
void fullbleed_open_link(NSString *url){external([NSURL URLWithString:url]);}
void fullbleed_click_image(NSString *url){
    FBPictureSlot result={0};
    documentPicture(&result,url,@"",YES);
}
NSRange fullbleed_line_column(Key pos){
    Key line=lineAt(pos);
    return NSMakeRange(line,pos-startOfLine(sourceText.starts,line));
}
@interface EditorDelegate:NSObject<NSTextViewDelegate>
@end
static EditorDelegate *editorDelegate;
@implementation EditorDelegate
- (void)textViewDidChangeSelection:(NSNotification *)n {editorEvent(@"selection",caret,n.object,caret);}
- (BOOL)textView:(NSTextView *)v shouldChangeTextInRange:(NSRange)r replacementString:(NSString *)text {
    if(updating || v==sourceText || !text)return YES;
    if(visual())editorEvent(@"input",r,text,caret);
    return NO;
}
- (void)textDidChange:(NSNotification *)n {editorEvent(@"change",caret,n.object,caret);}
- (void)scrolled:(NSNotification *)n {
    if(!updating)updatePickerAnchor();
    scrollSync(n.object==sourceScroll.contentView?sourceScroll:pageScroll);
}
- (void)resized:(NSNotification *)n {
    if(n.object!=window && n.object!=floating)return;
    placePanes();
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(reflow) object:nil];
    [self performSelector:@selector(reflow) withObject:nil afterDelay:.09];
}
- (void)reflow {drawPage();}
@end

#include "picker.m"

void fullbleed_editor_history(bool redo){if(redo)[history redo];else [history undo];}
void fullbleed_editor_language(void){chooseLanguage(sourceText.selectedRange.location);}
void fullbleed_editor_format(STR(op)){formatSelection(sourceText.selectedRange,READ(op),@"",NO,0,0);}
