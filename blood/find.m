// Blood owns the Find UI, matches, navigation and edits. This adapter supplies
// the system regex engine and the live TextKit selection and highlights.
static BOOL finding;
static NSString *findRevision;
static void clearMarks(void) {
    for(NativeText *v in @[sourceText,pageText])
        [v.layoutManager removeTemporaryAttribute:NSBackgroundColorAttributeName forCharacterRange:NSMakeRange(0,v.string.length)];
}
Key fullbleed_find_focus(bool open) {
    finding=open;
    placePanes();
    if(!open){
        clearMarks();findRevision=nil;
        NativeText *focus=sourceScroll.hidden?pageText:sourceText;
        [focus.window makeFirstResponder:focus];
        return 0;
    }
    // Hand input back to Blood's field, including when Find was invoked
    // via a shortcut while a detached editor window was key.
    if(!testing)[window makeKeyWindow];
    for(NSView *view in window.contentView.subviews){
        if([view conformsToProtocol:@protocol(NSTextInputClient)] && [window makeFirstResponder:view])break;
    }
    NSRange r=sourceText.selectedRange;
    if(!r.length || r.length>=256)return 0;
    buffer=data([sourceText.string substringWithRange:r]);
    return buffer.length;
}

Key fullbleed_find_begin(STR(body)) {
    clearMarks();
    findRevision=nil;
    if(sourceText.hasMarkedText || ![sourceText.string isEqual:READ(body)])return UINT64_MAX;
    findRevision=revision;
    return sourceText.selectedRange.location;
}
bool fullbleed_find_current(void){return [findRevision isEqual:revision] && !sourceText.hasMarkedText;}
void fullbleed_find_apply(STR(plan)){
    if(fullbleed_find_current() && ![mode isEqual:@"read"])applyChange(json(data(READ(plan))));
}

// Return stride in words. Zero signals invalid regex and UINT64_MAX a
// cancelled search. Each row starts with the match followed by its captures.
Key fullbleed_find_pattern(STR(query),bool exact,bool regex) {
    NSRegularExpressionOptions options=NSRegularExpressionAnchorsMatchLines;
    if(!exact)options|=NSRegularExpressionCaseInsensitive;
    if(!regex)options|=NSRegularExpressionIgnoreMetacharacters;
    CFTimeInterval limit=CACurrentMediaTime()+.15;
    NSRegularExpression *pattern=[NSRegularExpression regularExpressionWithPattern:READ(query) options:options error:nil];
    if(!pattern)return 0;
    NSString *body=sourceText.string;
    NSMutableData *rows=[NSMutableData data];
    __block Key n=0;
    [pattern enumerateMatchesInString:body options:NSMatchingReportProgress range:NSMakeRange(0,body.length) usingBlock:^(NSTextCheckingResult *m,NSMatchingFlags flags,BOOL *stop){
        if(CACurrentMediaTime()>limit || (m && ++n>100000)){*stop=YES;return;}
        for(NSUInteger i=0;i<m.numberOfRanges;i++){
            NSRange r=[m rangeAtIndex:i];
            [rows appendBytes:&r length:sizeof r];
        }
    }];
    if(n>100000 || CACurrentMediaTime()>limit)return UINT64_MAX;
    buffer=rows;
    return 2*(pattern.numberOfCaptureGroups+1);
}
Key fullbleed_find_size(void){return buffer.length/sizeof(Key);}
void fullbleed_find_read(Key *dst,size_t len){
    if(len && len==fullbleed_find_size())memcpy(dst,buffer.bytes,buffer.length);
    buffer=nil;
}

void fullbleed_find_show(const Key *words,size_t len,Key stride,Key index,bool marks,bool preview){
    if(!fullbleed_find_current() || stride<2 || index>=len/stride)return;
    const NSRange *rows=(const NSRange *)words;
    if(marks){
        NSColor *tint=[ink(@"gold") colorWithAlphaComponent:.26];
        for(NSUInteger i=0;i<len/stride;i++){
            NSRange r=rows[i*stride/2];
            if(!r.length)continue;
            [sourceText.layoutManager addTemporaryAttribute:NSBackgroundColorAttributeName value:tint forCharacterRange:r];
            if(preview && page && !pageScroll.hidden){
                NSRange shown=safeRange(mapped(r,NO),pageText.string.length);
                if(shown.length)[pageText.layoutManager addTemporaryAttribute:NSBackgroundColorAttributeName value:tint forCharacterRange:shown];
            }
        }
    }
    NSRange r=rows[index*stride/2];
    selectSource(r,!sourceScroll.hidden);
    if(!pageScroll.hidden && page){
        NSRange shown=safeRange(mapped(r,NO),pageText.string.length);
        if(shown.length){
            updating=YES;pageText.selectedRange=shown;updating=NO;
            [pageText scrollRangeToVisible:shown];
        }
    }
}
