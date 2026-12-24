static void notifyEditor(BOOL change){
    if(updating || !generation)return;
    if(change){
        revision=NSUUID.UUID.UUIDString;
        page=nil;
    }
    NSUInteger pos=sourceText.selectedRange.location,line=lineAt(pos);
    [sourceText setNeedsDisplay:YES];
    NSMutableDictionary *event=[@{@"op":change?@"change":@"cursor",@"line":@(line+1),
        @"column":@(1+pos-startOfLine(sourceText.starts,line)),@"generation":generation} mutableCopy];
    if(change)event[@"text"]=lastSource;
    enqueue(event);
}
static void selectSource(NSRange range,BOOL reveal){
    updating=YES;
    NSRange r=safeRange(range,sourceText.string.length);
    sourceText.selectedRange=r;
    if(visual() && page)pageText.selectedRange=safeRange(mapped(r,NO),pageText.string.length);
    if(reveal) [sourceText scrollRangeToVisible:r];
    updating=NO;
    notifyEditor(NO);
}
static void rememberEdit(NSRange range,NSString *old,NSRange selection){
    BOOL group=!history.isUndoing && !history.isRedoing;
    if(group)[history beginUndoGrouping];
    [history registerUndoWithTarget:sourceText handler:^(NativeText *target){
        edit(range,old,selection);
    }];
    if(group)[history endUndoGrouping];
}
static void edit(NSRange range,NSString *replacement,NSRange selected){
    if(NSMaxRange(range)>sourceText.string.length)return;
    NSString *before=[sourceText.string substringWithRange:range];
    rememberEdit(NSMakeRange(range.location,replacement.length),before,sourceText.selectedRange);
    NSUInteger lineBefore=visualDraft[HeaderOffset]==NSNotFound?NSNotFound:[sourceText.string lineRangeForRange:range].location;
    updating=YES;
    [sourceText.textStorage replaceCharactersInRange:range withString:replacement];
    sourceText.selectedRange=safeRange(selected,sourceText.string.length);
    if(lineBefore!=NSNotFound){
        extern Key fullbleed_visual_header(Key,Key,Key,STR(line));
        NSRange line=[sourceText.string lineRangeForRange:sourceText.selectedRange];
        NSString *header=[sourceText.string substringWithRange:line];
        visualDraft[HeaderOffset]=fullbleed_visual_header(visualDraft[HeaderOffset],lineBefore,line.location,FB_TEXT(header));
    }
    updating=NO;
    indexLines(NO);
    notifyEditor(YES);
    if(sourceText.window.isKeyWindow && !sourceScroll.hidden)[sourceText scrollRangeToVisible:sourceText.selectedRange];
}
static void insertAt(NSRange r,NSString *text){
    edit(r,text,NSMakeRange(r.location+text.length,0));
}
extern Key fullbleed_exit_fence(STR(source),Key,Key);
static void exitBlock(NSDictionary *card){
    NSDictionary *plan=bloodJSON(fullbleed_exit_fence(FB_TEXT(sourceText.string),
        NSMaxRange([card[@"source"] rangeValue]),[card[@"fence"] unsignedIntegerValue]));
    if(!plan)return;
    visualDraft[DiagramOffset]=NSNotFound;
    if([plan[@"text"] length])applyChange(plan);
    else {
        selectSource(NSMakeRange([plan[@"caret"] unsignedIntegerValue],0),YES);
        drawPage();
        [pageText scrollRangeToVisible:pageText.selectedRange];
    }
}
extern bool fullbleed_visual_input(STR(row),STR(input),Key,Key,Key *,size_t,const Key *,size_t);
extern bool fullbleed_visual_selection(Key *,size_t,const Key *,size_t,Key,Key);
extern bool fullbleed_visual_target(const Key *,size_t,const Key *,size_t,Key *,size_t,bool,bool,Key,Key,Key,Key,Key);
void fullbleed_visual_apply(Key start,Key length,STR(text),Key caret,bool moveOnly){
    if(!moveOnly){edit(NSMakeRange(start,length),READ(text),NSMakeRange(caret,0));return;}
    selectSource(NSMakeRange(caret,0),NO);
    drawPage();
    [pageText scrollRangeToVisible:pageText.selectedRange];
}
static void visualInput(NSTextView *view,NSRange r,NSString *input){
    NSRange selection=sourceText.selectedRange;
    Key range[]={r.location,r.length};
    if(!fullbleed_visual_target(DISPLAY_SPANS,range,2,page!=nil,input.length>0,
        view.selectedRange.location,view.string.length,selection.location,selection.length,sourceText.string.length))return;
    NSRange raw=NSMakeRange(range[0],range[1]);
    // Avoid copying a whole line for ordinary typing or paste.
    if(!raw.length && input.length && input.length<=3 && ([input isEqual:@"\n"] || [input characterAtIndex:0]=='`')){
        NSRange line=[sourceText.string lineRangeForRange:raw];
        NSString *row=[sourceText.string substringWithRange:line];
        if(fullbleed_visual_input(FB_TEXT(row),FB_TEXT(input),line.location,raw.location,
            visualDraft,DraftCount,fences.bytes,fences.length/sizeof(Key)))return;
    }
    visualDraft[CompletionPending]=1;
    insertAt(raw,input);
}
@interface EditorDelegate:NSObject<NSTextViewDelegate>
@end
static EditorDelegate *editorDelegate;
@implementation EditorDelegate
- (void)textViewDidChangeSelection:(NSNotification *)n {
    if(updating || !generation)return;
    if(n.object==pageText){
        if(visual() && page){
            NSRange raw=mapped(pageText.selectedRange,YES);
            selectSource(raw,NO);
            if((visualDraft[HeaderOffset]!=NSNotFound || visualDraft[DiagramOffset]!=NSNotFound) &&
                fullbleed_visual_selection(visualDraft,DraftCount,fences.bytes,fences.length/sizeof(Key),
                    [sourceText.string lineRangeForRange:raw].location,raw.location))drawPage();
        }
    } else if([lastSource isEqual:sourceText.string]) notifyEditor(NO);
}
- (BOOL)textView:(NSTextView *)v shouldChangeTextInRange:(NSRange)r replacementString:(NSString *)text {
    if(updating || v==sourceText || !text)return YES;
    if(visual())visualInput(v,r,text);
    return NO;
}
- (void)textDidChange:(NSNotification *)n {
    if(updating || !generation || n.object!=sourceText || sourceText.hasMarkedText)return;
    if([lastSource isEqual:sourceText.string])return;
    indexLines(YES);
    notifyEditor(YES);
    updateQuick();
}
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

static void hit(NSDictionary *action){
    NSString *kind=action[@"kind"],*arg=action[@"arg"];
    NSUInteger start=[action[@"start"] unsignedIntegerValue];
    if([kind isEqual:@"image"]){
        FBPictureSlot result={0};documentPicture(&result,arg,@"",YES);drawPage();
    }else if([kind isEqual:@"details"]){
        enqueue(@{@"op":@"disclosure",@"line":@(start),@"generation":generation});
    }else if([kind isEqual:@"task"]){
        if(page && start<sourceText.string.length)edit(NSMakeRange(start,1),arg,sourceText.selectedRange);
    }else if([kind isEqual:@"language"])chooseLanguage(start);
    else if([kind isEqual:@"anchor"])enqueue(@{@"op":@"anchor",@"text":arg,@"generation":generation});
    else if([kind isEqual:@"link"])external([NSURL URLWithString:arg]);
    else {
        selectSource(NSMakeRange(start,0),YES);
        enqueue(@{@"op":@"write"});
    }
}

#include "picker.m"

void fullbleed_editor_history(bool redo){if(redo)[history redo];else [history undo];}
void fullbleed_editor_language(void){chooseLanguage(sourceText.selectedRange.location);}
void fullbleed_editor_format(STR(op)){formatSelection(sourceText.selectedRange,READ(op),@"",NO,0,0);}
