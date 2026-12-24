// Blood owns the Find UI, matches, navigation and edits. This adapter supplies
// the system regex engine and the live TextKit selection and highlights.
static BOOL finding;
static NSString *findRevision;
void fullbleed_find_visibility(bool open){
    finding=open;
    findRevision=nil;
    placePanes();
}
Key fullbleed_find_seed(NSString *seed){
    buffer=data(seed);
    return buffer.length;
}
void fullbleed_find_snapshot(bool valid){findRevision=valid?revision:nil;}
bool fullbleed_find_current(void){return [findRevision isEqual:revision] && !sourceText.hasMarkedText;}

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
    extern void fullbleed_find_highlight(id,id,const Key *,size_t,Key,Key,bool,bool,const Key *,size_t,const Key *,size_t);
    selectSource(NSMakeRange(words[index*stride],words[index*stride+1]),!sourceScroll.hidden);
    updating=YES;
    fullbleed_find_highlight(page&&!pageScroll.hidden?pageText:nil,ink(@"gold"),words,len,stride,index,marks,preview,DISPLAY_SPANS);
    updating=NO;
}
