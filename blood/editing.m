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
    if(openingFence!=NSNotFound && [sourceText.string lineRangeForRange:range].location!=openingFence)
        openingFence=NSNotFound;
    updating=YES;
    [sourceText.textStorage replaceCharactersInRange:range withString:replacement];
    sourceText.selectedRange=safeRange(selected,sourceText.string.length);
    if(openingFence!=NSNotFound){
        NSRange line=[sourceText.string lineRangeForRange:sourceText.selectedRange];
        NSString *header=[sourceText.string substringWithRange:line];
        if(line.location!=openingFence || ![[header stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet] hasPrefix:@"```"])openingFence=NSNotFound;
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
    diagramDraft=NSNotFound;
    if([plan[@"text"] length])applyChange(plan);
    else {
        selectSource(NSMakeRange([plan[@"caret"] unsignedIntegerValue],0),YES);
        drawPage();
        [pageText scrollRangeToVisible:pageText.selectedRange];
    }
}
extern Key fullbleed_visual_input(STR(row),STR(input),Key,Key,bool,const Key *,size_t);
extern bool fullbleed_in_draft(const Key *,size_t,Key,Key);
static BOOL visualInput(NSRange raw,NSString *input){
    if(raw.length || !input.length || input.length>3)return NO;
    if(![input isEqual:@"\n"] && [input characterAtIndex:0]!='`')return NO;
    NSString *s=sourceText.string;
    NSRange line=[s lineRangeForRange:raw];
    NSString *row=[s substringWithRange:line];
    NSDictionary *plan=bloodJSON(fullbleed_visual_input(FB_TEXT(row),FB_TEXT(input),line.location,raw.location,
        line.location==openingFence,fences.bytes,fences.length/sizeof(Key)));
    if(!plan)return NO;
    NSString *op=plan[@"op"];
    NSDictionary *change=plan[@"change"];
    if([op isEqual:@"enter"] || [op isEqual:@"diagram"]){
        if([op isEqual:@"diagram"])diagramDraft=openingFence;
        openingFence=NSNotFound;
        selectSource(NSMakeRange([change[@"caret"] unsignedIntegerValue],0),NO);
        drawPage();
        [pageText scrollRangeToVisible:pageText.selectedRange];
    }else{
        if([op isEqual:@"open"])openingFence=line.location;
        else quickPending=YES;
        applyChange(change);
    }
    return YES;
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
            if(openingFence!=NSNotFound && [sourceText.string lineRangeForRange:raw].location!=openingFence){
                openingFence=NSNotFound;drawPage();
            }
            if(diagramDraft!=NSNotFound && !fullbleed_in_draft(fences.bytes,fences.length/sizeof(Key),diagramDraft,raw.location)){
                diagramDraft=NSNotFound;drawPage();
            }
        }
    } else if([lastSource isEqual:sourceText.string]) notifyEditor(NO);
}
- (BOOL)textView:(NSTextView *)v shouldChangeTextInRange:(NSRange)r replacementString:(NSString *)text {
    if(updating || v==sourceText || !text)return YES;
    if(visual()){
        // Multiple keystrokes may arrive in one Blood event batch, before
        // the new display list. The source caret already includes prior input.
        if(!page && (r.length || !text.length || r.location!=v.selectedRange.location))return NO;
        NSRange raw=page?mapped(r,YES):sourceText.selectedRange;
        if(r.length==v.string.length && r.length) raw=NSMakeRange(0,sourceText.string.length);
        if(visualInput(raw,text))return NO;
        quickPending=YES;
        insertAt(raw,text);
    }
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
    NSRange r=[action[@"range"] rangeValue];
    if([kind isEqual:@"image"] && webPicture(arg)){
        requestPicture(arg);drawPage();
    }else if([kind isEqual:@"details"]){
        enqueue(@{@"op":@"disclosure",@"line":@(r.location),@"generation":generation});
    }else if([kind isEqual:@"task"]){
        if(NSMaxRange(r)<=sourceText.string.length && r.length>=5)
            edit(NSMakeRange(r.location+3,1),[arg isEqual:@"yes"]?@" ":@"x",sourceText.selectedRange);
    } else if([kind isEqual:@"language"])chooseLanguage(r.location);
    else if([kind isEqual:@"link"]){
        if([arg hasPrefix:@"#"])enqueue(@{@"op":@"anchor",@"text":[arg substringFromIndex:1],@"generation":generation});
        else external([NSURL URLWithString:arg]);
    } else {
        selectSource(NSMakeRange(r.location,0),YES);
        enqueue(@{@"op":@"write"});
    }
}

#include "picker.m"

static void command(NSString *op){
    NSRange r=sourceText.selectedRange;
    if([op isEqual:@"undo"]){[history undo];return;}
    if([op isEqual:@"redo"]){[history redo];return;}
    if([op isEqual:@"find"]){showFind();return;}
    if([op isEqual:@"fence"]){chooseLanguage(r.location);return;}
    formatSelection(r,op,@"",NO,0,0);
}
