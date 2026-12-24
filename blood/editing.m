extern void fullbleed_editor_event(NSString *,NSRange,id,NSRange,NSTextView *,NSTextView *,NSUndoManager *,
    NSString *,NSNumber *,bool,bool,bool,Key *,size_t,const Key *,size_t,const Key *,size_t);
void editorEvent(NSString *op,NSRange r,id value,NSRange after){
    if(updating || !generation)return;
    fullbleed_editor_event(op,r,value,after,sourceText,pageText,history,lastSource,generation,
        !sourceScroll.hidden,visual(),page!=nil,visualDraft,DraftCount,DISPLAY_SPANS);
}
static const NSRange caret={0,0};
void fullbleed_register_edit(NSRange r,NSString *old,NSRange selection){
    [history registerUndoWithTarget:sourceText handler:^(NativeText *target){editorEvent(@"edit",r,old,selection);}];
}
void fullbleed_updating(bool value){updating=value;}
void fullbleed_commit_source(NSString *text){
    lastSource=text;
    revision=NSUUID.UUID.UUIDString;
    page=nil;
}
void fullbleed_redraw(void){drawPage();}
void fullbleed_open_link(NSString *url){external([NSURL URLWithString:url]);}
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
