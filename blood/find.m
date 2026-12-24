// Search the underlying Markdown in every view so replacements are exact and
// participate in the same document history as ordinary edits.
extern Key fullbleed_find_controls(void);
extern Key fullbleed_find_literal(STR(body),STR(query),bool,Key *,size_t);
extern Key fullbleed_find_state(const Key *,size_t,Key,Key,int64_t,bool);
extern Key fullbleed_find_replace(STR(body),STR(value),const Key *,size_t,Key,Key,bool,bool);

// Compact immutable snapshot. Each row stores whole-match and capture ranges.
// Foundation supplies ICU semantics and interruptible regex searches; Blood
// owns literal search, navigation, highlighting policy and replacements.
typedef struct {NSUInteger count,stride;} FindHits;
#define FIND_DATA _spans.bytes,_spans.length/sizeof(Key),_matches.stride

@interface FindBar : NSView<NSTextFieldDelegate>
@property NSTextField *query,*replacement,*status;
@property NSButton *regex,*matchCase,*previous,*next,*replace,*all,*done;
@property FindHits matches;
@property NSData *spans;
@property NSString *version;
@property NSInteger index;
- (void)refresh;
- (void)showMatch:(NSInteger)step;
@end
static FindBar *searchBar;
@implementation FindBar
- (instancetype)initWithFrame:(NSRect)frame {
    if(!(self=[super initWithFrame:frame]))return nil;
    self.wantsLayer=YES;
    for(NSDictionary *item in bloodJSON(fullbleed_find_controls())){
        NSString *key=item[@"id"],*label=item[@"label"],*action=item[@"action"];
        NSControl *control;
        if(action.length){
            SEL target=NSSelectorFromString(action);
            control=[item[@"check"] boolValue]?[NSButton checkboxWithTitle:label target:self action:target]:
                [NSButton buttonWithTitle:label target:self action:target];
            control.controlSize=NSControlSizeSmall;
            if([item[@"hint"] length])control.toolTip=item[@"hint"];
        }else if([key isEqual:@"status"]){
            control=[NSTextField labelWithString:@""];
            control.font=[NSFont systemFontOfSize:11];control.alignment=NSTextAlignmentRight;
        }else{
            NSTextField *field=[NSTextField new];field.placeholderString=label;
            field.bezelStyle=NSTextFieldRoundedBezel;field.delegate=self;field.usesSingleLineMode=YES;
            control=field;
        }
        CGFloat x=[item[@"x"] doubleValue],w=[item[@"w"] doubleValue];
        control.frame=NSMakeRect(x<0?NSWidth(frame)+x:x,[item[@"y"] doubleValue],x<0?w:NSWidth(frame)-w,[item[@"h"] doubleValue]);
        control.autoresizingMask=x<0?NSViewMinXMargin:NSViewWidthSizable;
        [self setValue:control forKey:key];[self addSubview:control];
    }
    _query.nextKeyView=_replacement;
    return self;
}
- (void)layout {
    [super layout];
    self.status.textColor=ink(@"muted");
    self.layer.backgroundColor=ink(@"panel").CGColor;
}
- (void)clearMarks {
    [sourceText.layoutManager removeTemporaryAttribute:NSBackgroundColorAttributeName forCharacterRange:NSMakeRange(0,sourceText.string.length)];
    [pageText.layoutManager removeTemporaryAttribute:NSBackgroundColorAttributeName forCharacterRange:NSMakeRange(0,pageText.string.length)];
}
- (void)dismiss:(id)sender {
    [self clearMarks];
    [self removeFromSuperview];placePanes();
    NativeText *focus=sourceScroll.hidden?pageText:sourceText;
    [focus.window makeFirstResponder:focus];
    self.spans=nil;self.matches=(FindHits){0};self.version=nil;
}
- (void)showMatch:(NSInteger)step {
    if(![self.version isEqual:revision]){[self refresh];return;}
    if(!self.matches.count)return;
    const NSRange *rows=self.spans.bytes;
    Key pos=step?self.index:sourceText.selectedRange.location;
    NSDictionary *state=bloodJSON(fullbleed_find_state(FIND_DATA,pos,step,[mode isEqual:@"read"]));
    self.index=[state[@"index"] integerValue];
    self.status.stringValue=state[@"status"];
    self.previous.enabled=self.next.enabled=YES;
    self.replace.enabled=self.all.enabled=[state[@"editable"] boolValue];
    if(!step && [state[@"source"] boolValue]){
        NSColor *tint=[ink(@"gold") colorWithAlphaComponent:.26];
        BOOL preview=page && !pageScroll.hidden && [state[@"preview"] boolValue];
        for(NSUInteger i=0;i<self.matches.count;i++){
            NSRange r=rows[i*_matches.stride/2];
            if(!r.length)continue;
            [sourceText.layoutManager addTemporaryAttribute:NSBackgroundColorAttributeName value:tint forCharacterRange:r];
            if(preview){
                NSRange shown=safeRange(mapped(r,NO),pageText.string.length);
                if(shown.length)[pageText.layoutManager addTemporaryAttribute:NSBackgroundColorAttributeName value:tint forCharacterRange:shown];
            }
        }
    }
    NSRange r=rows[self.index*_matches.stride/2];
    selectSource(r,!sourceScroll.hidden);
    if(!pageScroll.hidden && page){
        NSRange shown=safeRange(mapped(r,NO),pageText.string.length);
        if(shown.length){
            updating=YES;pageText.selectedRange=shown;updating=NO;
            [pageText scrollRangeToVisible:shown];
        }
    }
}
- (void)refresh {
    [self clearMarks];
    self.spans=nil;self.matches=(FindHits){0};self.version=revision;self.index=0;
    self.previous.enabled=self.next.enabled=self.replace.enabled=self.all.enabled=NO;
    NSString *query=self.query.stringValue,*body=sourceText.string;
    BOOL regex=self.regex.state==NSControlStateValueOn,exact=self.matchCase.state==NSControlStateValueOn;
    self.replacement.placeholderString=regex?@"Replace with ($1, $2…)":@"Replace with";
    self.status.stringValue=query.length?@"No matches":@"";
    if(!query.length)return;
    NSMutableData *spans=[NSMutableData data];
    NSUInteger stride=2;
    CFTimeInterval limit=CACurrentMediaTime()+.15;
    __block Key n=UINT64_MAX;
    if(!regex){
        spans.length=MIN(100001,body.length/query.length+1)*sizeof(NSRange);
        n=fullbleed_find_literal(FB_TEXT(body),FB_TEXT(query),exact,spans.mutableBytes,spans.length/sizeof(Key));
        spans.length=n==UINT64_MAX?0:n*sizeof(NSRange);
    }
    if(n==UINT64_MAX){
        NSRegularExpressionOptions options=NSRegularExpressionAnchorsMatchLines;
        if(!exact)options|=NSRegularExpressionCaseInsensitive;
        if(!regex)options|=NSRegularExpressionIgnoreMetacharacters;
        NSRegularExpression *pattern=[NSRegularExpression regularExpressionWithPattern:query options:options error:nil];
        if(!pattern){self.status.stringValue=@"Invalid regex";return;}
        stride=2*(pattern.numberOfCaptureGroups+1);
        n=0;
        [pattern enumerateMatchesInString:body options:NSMatchingReportProgress range:NSMakeRange(0,body.length) usingBlock:^(NSTextCheckingResult *m,NSMatchingFlags flags,BOOL *stop){
            if(CACurrentMediaTime()>limit || (m && ++n>100000)){*stop=YES;return;}
            for(NSUInteger i=0;i<m.numberOfRanges;i++){
                NSRange r=[m rangeAtIndex:i];
                [spans appendBytes:&r length:sizeof r];
            }
        }];
    }
    if(n>100000 || CACurrentMediaTime()>limit){self.status.stringValue=@"Refine query";return;}
    self.spans=spans;self.matches=(FindHits){n,stride};
    [self showMatch:0];
}
- (void)navigate:(NSButton *)sender {[self showMatch:sender==self.previous?-1:1];}
- (void)replaceMatches:(NSButton *)sender {
    if(![self.version isEqual:revision]){[self refresh];return;}
    if(!self.matches.count || [mode isEqual:@"read"])return;
    NSString *text=sourceText.string,*value=self.replacement.stringValue;
    applyChange(bloodJSON(fullbleed_find_replace(FB_TEXT(text),FB_TEXT(value),FIND_DATA,
        self.index,sender==self.all,self.regex.state==NSControlStateValueOn)));
    [self refresh];
}
- (void)controlTextDidChange:(NSNotification *)n {if(n.object==self.query)[self refresh];}
- (BOOL)control:(NSControl *)control textView:(NSTextView *)view doCommandBySelector:(SEL)sel {
    if(sel==@selector(cancelOperation:)){[self dismiss:nil];return YES;}
    if(sel==@selector(insertNewline:)){
        if(control==self.replacement)[self replaceMatches:self.replace];
        else [self navigate:NSApp.currentEvent.modifierFlags&NSEventModifierFlagShift?self.previous:self.next];
        return YES;
    }
    return NO;
}
@end
static void showFind(void){
    if(!searchBar)searchBar=[[FindBar alloc] initWithFrame:window.contentView.bounds];
    if(!searchBar.superview)[window.contentView addSubview:searchBar];
    placePanes();
    NSRange r=sourceText.selectedRange;
    if(r.length && r.length<256 && !searchBar.query.stringValue.length)
        searchBar.query.stringValue=[sourceText.string substringWithRange:r];
    [window makeFirstResponder:searchBar.query];
    [searchBar.query selectText:nil];
    [searchBar refresh];
}

#undef FIND_DATA
