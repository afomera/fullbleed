static void notifyEditor(BOOL change){
    if(updating || !generation)return;
    if(change){
        revision=NSUUID.UUID.UUIDString;
        lastSource=sourceText.string.copy;
        indexLines();
        page=nil;
    }
    NSUInteger pos=sourceText.selectedRange.location,line=lineAt(pos);
    [sourceText setNeedsDisplay:YES];
    NSMutableDictionary *event=[@{@"op":change?@"change":@"cursor",@"line":@(line+1),
        @"column":@(1+pos-sourceText.starts[line].unsignedIntegerValue),@"generation":generation} mutableCopy];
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
    notifyEditor(YES);
    if(sourceText.window.isKeyWindow && !sourceScroll.hidden)[sourceText scrollRangeToVisible:sourceText.selectedRange];
}
static void insertAt(NSRange r,NSString *text){
    edit(r,text,NSMakeRange(r.location+text.length,0));
}
static void exitBlock(NSDictionary *card){
    NSString *source=sourceText.string;
    NSUInteger end=NSMaxRange([card[@"source"] rangeValue]);
    if(end>source.length)return;
    if(end<source.length && [source characterAtIndex:end]=='\n')end++;
    NSRange closing=[source lineRangeForRange:NSMakeRange(end,0)];
    NSString *line=[[source substringWithRange:closing] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if(![line hasPrefix:@"```"] && ![line hasPrefix:@"~~~"]){
        insertAt(NSMakeRange(end,0),@"\n```\n\n");return;
    }
    end=NSMaxRange(closing);
    diagramDraft=NSNotFound;
    if((end<source.length && [source characterAtIndex:end]=='\n') || (end==source.length && [source hasSuffix:@"\n"])){
        selectSource(NSMakeRange(end,0),YES);
        drawPage();
        [pageText scrollRangeToVisible:pageText.selectedRange];
    }else insertAt(NSMakeRange(end,0),[source hasSuffix:@"\n"]||end<source.length?@"\n":@"\n\n");
}
// Pair only a newly typed fence at the start of a line. Pasting Markdown
// and editing Source must always preserve the literal input.
static BOOL beginFence(NSRange raw,NSString *input){
    if(raw.length || !input.length || input.length>3 || ![@"```" hasSuffix:input])return NO;
    NSString *s=sourceText.string;
    NSUInteger start=[s lineRangeForRange:raw].location;
    NSString *prefix=[s substringWithRange:NSMakeRange(start,raw.location-start)];
    NSString *ticks=[prefix stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    if(![[ticks stringByAppendingString:input] isEqual:@"```"] || (ticks.length && ![prefix hasSuffix:ticks]))return NO;
    for(NSDictionary *card in pageText.cards){
        if(!card[@"source"])continue;
        NSRange body=[card[@"source"] rangeValue];
        if(start>=[card[@"fence"] unsignedIntegerValue] && start<=NSMaxRange(body))return NO;
    }
    NSString *indent=[prefix substringToIndex:prefix.length-ticks.length];
    NSString *pair=[NSString stringWithFormat:@"%@\n\n%@```\n",input,indent];
    if(raw.location<s.length && [s characterAtIndex:raw.location]!='\n')pair=[pair stringByAppendingString:@"\n"];
    openingFence=start;
    edit(raw,pair,NSMakeRange(raw.location+input.length,0));
    return YES;
}
static BOOL finishFence(NSRange raw,NSString *input){
    if(openingFence==NSNotFound)return NO;
    NSString *s=sourceText.string;
    NSRange line=[s lineRangeForRange:raw];
    if(line.location!=openingFence || raw.length || ![input isEqual:@"\n"])return NO;
    NSString *header=[[s substringWithRange:line] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if([header hasPrefix:@"```"] && [[[header substringFromIndex:3] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet] isEqual:@"mermaid"])
        diagramDraft=openingFence;
    openingFence=NSNotFound;
    selectSource(NSMakeRange(NSMaxRange(line),0),NO);
    drawPage();
    [pageText scrollRangeToVisible:pageText.selectedRange];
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
            if(diagramDraft!=NSNotFound){
                for(NSDictionary *card in pageText.cards){
                    if(![card[@"fence"] isEqual:@(diagramDraft)])continue;
                    NSRange body=[card[@"source"] rangeValue];
                    if(raw.location<body.location || raw.location>NSMaxRange(body)){
                        diagramDraft=NSNotFound;drawPage();
                    }
                    break;
                }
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
        if(finishFence(raw,text) || beginFence(raw,text))return NO;
        if([text isEqual:@"\n"] && !raw.length){
            NSString *s=sourceText.string;
            NSRange line=[s lineRangeForRange:raw];
            NSRange before=NSMakeRange(line.location,raw.location-line.location);
            NSString *row=[s substringWithRange:before];
            BOOL code=NO;
            for(NSDictionary *card in pageText.cards){
                if(!card[@"source"])continue;
                NSRange body=[card[@"source"] rangeValue];
                if(raw.location>=body.location && raw.location<=NSMaxRange(body))code=YES;
            }
            if(!code){
                for(NSString *prefix in @[@"- [ ] ",@"- [x] ",@"- [X] ",@"- ",@"* ",@"> "]){
                    if(![row hasPrefix:prefix])continue;
                    if(row.length==prefix.length){insertAt(before,@"");return NO;}
                    text=[@"\n" stringByAppendingString:prefix.length==6?@"- [ ] ":prefix];break;
                }
            }
        }
        quickPending=YES;
        insertAt(raw,text);
    }
    return NO;
}
- (void)textDidChange:(NSNotification *)n {
    if(updating || !generation || n.object!=sourceText || sourceText.hasMarkedText)return;
    NSString *after=sourceText.string,*before=lastSource;
    if([before isEqual:after])return;
    NSUInteger first=0,last=before.length,end=after.length;
    while(first<MIN(last,end) && [before characterAtIndex:first]==[after characterAtIndex:first])first++;
    while(last>first && end>first && [before characterAtIndex:last-1]==[after characterAtIndex:end-1]){last--;end--;}
    if(first && first<before.length && CFStringIsSurrogateLowCharacter([before characterAtIndex:first]))first--;
    if(last<before.length && CFStringIsSurrogateLowCharacter([before characterAtIndex:last])){last++;end++;}
    rememberEdit(NSMakeRange(first,end-first),[before substringWithRange:NSMakeRange(first,last-first)],NSMakeRange(last,0));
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

static NSDictionary *nativeAgent(NSDictionary *request,NSDictionary *tab){
    if(![tab[@"id"] isEqual:generation] || sourceText.hasMarkedText || pageText.hasMarkedText)
        return @{@"error":@"Editor changed or busy. Read again."};
    NSString *op=request[@"op"],*text=request[@"text"],*find=request[@"find"];
    NSMutableDictionary *result=tab.mutableCopy;
    result[@"revision"]=revision;
    if([op isEqual:@"read"]){
        NSRange sel=sourceText.selectedRange;
        result[@"text"]=sourceText.string.copy;
        result[@"selection"]=@{@"from":@(sel.location),@"to":@(NSMaxRange(sel)),@"text":[sourceText.string substringWithRange:sel]};
        return result;
    }
    if([op isEqual:@"new"]||[op isEqual:@"activate"])return result;
    if(![revision isEqual:request[@"revision"]])return @{@"error":@"Stale revision. Read the active document again."};
    if(![text isKindOfClass:NSString.class])return @{@"error":@"Expected Markdown text."};
    NSString *body=sourceText.string;
    NSRange r=NSMakeRange(body.length,0);
    if([op isEqual:@"replace"]){
        if(![find isKindOfClass:NSString.class] || !find.length)return @{@"error":@"Provide a passage to replace."};
        r=[body rangeOfString:find options:NSLiteralSearch];
        if(r.location==NSNotFound || [body rangeOfString:find options:NSLiteralSearch|NSBackwardsSearch].location!=r.location)
            return @{@"error":@"Passage must match exactly once."};
    } else if(![op isEqual:@"append"])return @{@"error":@"Unknown edit."};
    NSRange selection=sourceText.selectedRange;
    if(selection.location>=NSMaxRange(r) && r.length)selection.location=selection.location-r.length+text.length;
    else if(NSMaxRange(selection)>r.location)selection=NSMakeRange(r.location,0);
    edit(r,text,selection);
    return @{@"id":generation,@"revision":revision,@"length":@(sourceText.string.length)};
}

static void hit(NSDictionary *action){
    NSString *kind=action[@"kind"],*arg=action[@"arg"];
    NSRange r=[action[@"range"] rangeValue];
    if([kind isEqual:@"image"] && webPicture(arg)){
        requestPicture(arg);drawPage();
    }else if([kind isEqual:@"details"]){
        NSNumber *key=@(r.location);
        if([disclosures containsObject:key])[disclosures removeObject:key];else [disclosures addObject:key];
        drawPage();
    }else if([kind isEqual:@"task"]){
        if(NSMaxRange(r)<=sourceText.string.length && r.length>=5)
            edit(NSMakeRange(r.location+3,1),[arg isEqual:@"yes"]?@" ":@"x",sourceText.selectedRange);
    } else if([kind isEqual:@"language"])chooseLanguage(r.location);
    else if([kind isEqual:@"link"]){
        if([arg hasPrefix:@"#"]){
            for(NSDictionary *h in page[@"headings"]){
                NSString *slug=[h[@"title"] lowercaseString];
                if([[slug stringByReplacingOccurrencesOfString:@" " withString:@"-"] isEqual:[arg substringFromIndex:1]]){
                    enqueue(@{@"op":@"jump",@"line":h[@"line"]});break;
                }
            }
        }else external([NSURL URLWithString:arg]);
    } else {
        selectSource(NSMakeRange(r.location,0),YES);
        enqueue(@{@"op":@"write"});
    }
}

static void wrap(NSRange r,NSString *a,NSString *value,NSString *b){
    NSString *s=sourceText.string;
    if(r.location>=a.length && NSMaxRange(r)+b.length<=s.length &&
       [[s substringWithRange:NSMakeRange(r.location-a.length,a.length)] isEqual:a] &&
       [[s substringWithRange:NSMakeRange(NSMaxRange(r),b.length)] isEqual:b]){
        NSString *chosen=[s substringWithRange:r];
        edit(NSMakeRange(r.location-a.length,r.length+a.length+b.length),chosen,NSMakeRange(r.location-a.length,r.length));
    }else{
        NSString *text=[NSString stringWithFormat:@"%@%@%@",a,value,b];
        edit(r,text,NSMakeRange(r.location+a.length,value.length));
    }
}
static void block(NSString *prefix,NSString *value,NSString *suffix){
    NSRange r=sourceText.selectedRange;
    NSString *s=sourceText.string;
    if(r.location && [s characterAtIndex:r.location-1]!='\n')prefix=[@"\n\n" stringByAppendingString:prefix];
    suffix=[suffix stringByAppendingString:NSMaxRange(r)<s.length?@"\n\n":@"\n"];
    wrap(r,prefix,value,suffix);
}
#include "picker.m"

static void command(NSString *op){
    NSRange r=sourceText.selectedRange;
    NSString *s=sourceText.string,*chosen=[s substringWithRange:r];
    if([op isEqual:@"undo"]){[history undo];return;}
    if([op isEqual:@"redo"]){[history redo];return;}
    if([op isEqual:@"find"]){showFind();return;}
    if([op isEqual:@"fence"]){chooseLanguage(r.location);return;}
    if([op isEqual:@"diagram"]){block(@"```mermaid\n",@"flowchart LR\n    A(Start) --> B(Finish)",@"\n```");return;}
    if([op isEqual:@"table"]){block(@"",@"| Column | Value |\n| --- | --- |\n| Item | 1 |",@"");return;}
    if([op hasPrefix:@"callout:"]){
        block([NSString stringWithFormat:@"> [!%@]\n> ",[op substringFromIndex:8]],chosen.length?[chosen stringByReplacingOccurrencesOfString:@"\n" withString:@"\n> "]:@"Add your text here",@"");return;
    }
    NSArray *pair=@{@"bold":@[@"**",@"bold",@"**"],@"italic":@[@"*",@"italic",@"*"],@"strike":@[@"~~",@"removed",@"~~"],
        @"highlight":@[@"==",@"marked text",@"=="],@"link":@[@"[",@"title",@"](https://)"],@"image":@[@"![",@"description",@"](image.png)"],@"math":@[@"$",@"x^2",@"$"],@"code":@[@"`",@"code",@"`"]}[op];
    if(pair){wrap(r,pair[0],chosen.length?chosen:pair[1],pair[2]);return;}
    NSString *prefix=@{@"heading":@"## ",@"quote":@"> ",@"list":@"- ",@"number":@"1. ",@"task":@"- [ ] "}[op];
    if(!prefix)return;
    NSRange line=[s lineRangeForRange:r];
    if(line.length && [s characterAtIndex:NSMaxRange(line)-1]=='\n')line.length--;
    NSMutableArray *lines=[[[s substringWithRange:line] componentsSeparatedByString:@"\n"] mutableCopy];
    BOOL remove=YES;
    for(NSString *row in lines)if(![row hasPrefix:prefix])remove=NO;
    for(NSUInteger i=0;i<lines.count;i++){
        NSString *pre=[op isEqual:@"number"]?[NSString stringWithFormat:@"%lu. ",i+1]:prefix;
        lines[i]=remove?[lines[i] substringFromIndex:prefix.length]:[pre stringByAppendingString:lines[i]];
    }
    NSString *value=[lines componentsJoinedByString:@"\n"];
    edit(line,value,NSMakeRange(line.location+(remove?0:prefix.length),value.length-(remove?0:prefix.length)));
}
