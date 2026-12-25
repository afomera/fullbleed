extern void fullbleed_editor_event(NSString *,NSRange,id,NSRange,NSTextView *,NSTextView *,NSUndoManager *,
    NSString *,NSNumber *,bool,bool,bool,Key *,size_t,const Key *,size_t,const Key *,size_t);
void editorEvent(NSString *op,NSRange r,id value,NSRange after){
    if(updating || !generation)return;
    fullbleed_editor_event(op,r,value,after,sourceText,pageText,history,lastSource,generation,
        !sourceScroll.hidden,visual(),pageReady,visualDraft,3,DISPLAY_SPANS);
}
static const NSRange caret={0,0};
void fullbleed_register_edit(NSRange r,NSString *old,NSRange selection){
    [history registerUndoWithTarget:sourceText handler:^(NativeText *target){editorEvent(@"edit",r,old,selection);}];
}
void fullbleed_updating(bool value){updating=value;}
void fullbleed_commit_source(NSString *text){
    lastSource=text;
    revision=NSUUID.UUID.UUIDString;
    pageReady=false;
}
extern void fullbleed_scrolled(id),fullbleed_resized(id,id);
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
- (void)scrolled:(NSNotification *)n {fullbleed_scrolled(n.object);}
// The first show can resize inside pkg/ui's allocation budget. Blood lays
// out the final frame once set_visible returns, before enabling live resize.
- (void)resized:(NSNotification *)n {if(sessionState[@"shown"])fullbleed_resized(self,n.object);}
- (void)reflow {fullbleed_redraw(false);}
@end

#include "picker.m"
