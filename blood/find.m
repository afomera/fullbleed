// Keep Foundation's stop pointer inside its synchronous enumeration block.
// Blood owns the pattern, body, destination and search limits.
static BOOL finding;
void fullbleed_find_visibility(bool open){finding=open;placePanes();}
bool fullbleed_enumerate(NSRegularExpression *pattern,NSString *body,NSMutableData *rows,Key maximum,double deadline){
    __block Key n=0;
    [pattern enumerateMatchesInString:body options:NSMatchingReportProgress range:NSMakeRange(0,body.length) usingBlock:^(NSTextCheckingResult *m,NSMatchingFlags flags,BOOL *stop){
        if(CACurrentMediaTime()>deadline || (m && ++n>maximum)){*stop=YES;return;}
        for(NSUInteger i=0;i<m.numberOfRanges;i++){
            NSRange r=[m rangeAtIndex:i];
            [rows appendBytes:&r length:sizeof r];
        }
    }];
    return n<=maximum && CACurrentMediaTime()<=deadline;
}
void fullbleed_find_show(const Key *words,size_t len,Key stride,Key index,bool marks,bool preview){
    extern void fullbleed_find_highlight(id,id,const Key *,size_t,Key,Key,bool,bool,const Key *,size_t,const Key *,size_t);
    fullbleed_find_highlight(pageReady&&!pageScroll.hidden?pageText:nil,ink(@"gold"),words,len,stride,index,marks,preview,DISPLAY_SPANS);
}
