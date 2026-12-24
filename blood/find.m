// Search the underlying Markdown in every view so replacements are exact and
// participate in the same document history as ordinary edits.
@interface FindBar : NSView<NSTextFieldDelegate>
@property NSTextField *query,*replacement,*status;
@property NSButton *regex,*matchCase,*previous,*next,*replace,*all,*done;
@property NSRegularExpression *pattern;
@property NSArray<NSTextCheckingResult *> *matches;
@property NSString *version;
@property NSInteger index;
- (void)refresh;
- (void)showMatch;
@end
static FindBar *searchBar;
@implementation FindBar
- (NSButton *)button:(NSString *)title action:(SEL)action {
    NSButton *b=[NSButton buttonWithTitle:title target:self action:action];
    b.controlSize=NSControlSizeSmall;
    [self addSubview:b];return b;
}
- (instancetype)initWithFrame:(NSRect)frame {
    if(!(self=[super initWithFrame:frame]))return nil;
    self.wantsLayer=YES;
    _query=[NSTextField new];_replacement=[NSTextField new];
    _query.placeholderString=@"Find in Markdown";_replacement.placeholderString=@"Replace with";
    for(NSTextField *field in @[_query,_replacement]){
        field.bezelStyle=NSTextFieldRoundedBezel;field.delegate=self;
        field.usesSingleLineMode=YES;[self addSubview:field];
    }
    _query.nextKeyView=_replacement;
    _status=[NSTextField labelWithString:@""];
    _status.font=[NSFont systemFontOfSize:11];_status.alignment=NSTextAlignmentRight;
    [self addSubview:_status];
    _regex=[NSButton checkboxWithTitle:@"Regex" target:self action:@selector(refresh)];
    _matchCase=[NSButton checkboxWithTitle:@"Match Case" target:self action:@selector(refresh)];
    for(NSButton *check in @[_regex,_matchCase]){
        check.controlSize=NSControlSizeSmall;[self addSubview:check];
    }
    _previous=[self button:@"↑" action:@selector(navigate:)];
    _previous.toolTip=@"Previous match (Shift-Return)";
    _next=[self button:@"↓" action:@selector(navigate:)];
    _next.toolTip=@"Next match (Return)";
    _replace=[self button:@"Replace" action:@selector(replaceMatches:)];
    _all=[self button:@"All" action:@selector(replaceMatches:)];
    _all.toolTip=@"Replace all matches in this document";
    _done=[self button:@"Done" action:@selector(dismiss:)];
    return self;
}
- (void)layout {
    [super layout];
    CGFloat w=NSWidth(self.bounds),field=w-290;
    self.query.frame=NSMakeRect(12,40,field,24);
    self.replacement.frame=NSMakeRect(12,9,field,24);
    self.matchCase.frame=NSMakeRect(w-268,43,94,20);
    self.regex.frame=NSMakeRect(w-172,43,64,20);
    self.previous.frame=NSMakeRect(w-98,39,40,26);
    self.next.frame=NSMakeRect(w-56,39,40,26);
    self.status.frame=NSMakeRect(w-277,13,78,18);
    self.replace.frame=NSMakeRect(w-193,8,75,26);
    self.all.frame=NSMakeRect(w-118,8,46,26);
    self.done.frame=NSMakeRect(w-72,8,60,26);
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
    self.matches=nil;self.version=nil;
}
- (void)showMatch {
    if(!self.matches.count || ![self.version isEqual:revision])return;
    self.status.stringValue=[NSString stringWithFormat:@"%ld of %lu",self.index+1,self.matches.count];
    NSRange r=self.matches[self.index].range;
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
    self.matches=nil;self.version=revision;self.index=0;
    NSString *query=self.query.stringValue;
    BOOL regex=self.regex.state==NSControlStateValueOn;
    self.replacement.placeholderString=regex?@"Replace with ($1, $2…)":@"Replace with";
    self.status.stringValue=query.length?@"No matches":@"";
    if(query.length){
        NSRegularExpressionOptions options=NSRegularExpressionAnchorsMatchLines;
        if(!self.matchCase.state)options|=NSRegularExpressionCaseInsensitive;
        if(!regex)options|=NSRegularExpressionIgnoreMetacharacters;
        self.pattern=[NSRegularExpression regularExpressionWithPattern:query options:options error:nil];
        if(!self.pattern)self.status.stringValue=@"Invalid regex";
        else {
            NSMutableArray *results=[NSMutableArray array];
            CFTimeInterval limit=CACurrentMediaTime()+.15;
            __block BOOL interrupted=NO;
            [self.pattern enumerateMatchesInString:sourceText.string options:NSMatchingReportProgress range:NSMakeRange(0,sourceText.string.length) usingBlock:^(NSTextCheckingResult *m,NSMatchingFlags flags,BOOL *stop){
                if(m)[results addObject:m];
                if(CACurrentMediaTime()>limit || results.count>100000)interrupted=*stop=YES;
            }];
            if(interrupted)self.status.stringValue=@"Refine query";
            else self.matches=results;
        }
    }
    self.previous.enabled=self.next.enabled=self.matches.count>0;
    self.replace.enabled=self.all.enabled=self.matches.count>0 && ![mode isEqual:@"read"];
    NSColor *tint=[ink(@"gold") colorWithAlphaComponent:.26];
    if(self.matches.count<2000)for(NSTextCheckingResult *match in self.matches){
        NSRange r=match.range;
        if(!r.length)continue;
        [sourceText.layoutManager addTemporaryAttribute:NSBackgroundColorAttributeName value:tint forCharacterRange:r];
        if(page && !pageScroll.hidden && self.matches.count<250){
            NSRange shown=safeRange(mapped(r,NO),pageText.string.length);
            if(shown.length)[pageText.layoutManager addTemporaryAttribute:NSBackgroundColorAttributeName value:tint forCharacterRange:shown];
        }
    }
    NSUInteger pos=sourceText.selectedRange.location;
    for(NSTextCheckingResult *m in self.matches){
        if(m.range.location>=pos)break;
        self.index++;
    }
    if(self.index>=self.matches.count)self.index=0;
    [self showMatch];
}
- (void)navigate:(NSButton *)sender {
    if(![self.version isEqual:revision]){[self refresh];return;}
    NSInteger count=self.matches.count;
    if(!count)return;
    self.index=(self.index+count+(sender==self.previous?-1:1))%count;
    [self showMatch];
}
- (void)replaceMatches:(NSButton *)sender {
    if(![self.version isEqual:revision]){[self refresh];return;}
    if(!self.matches.count || [mode isEqual:@"read"])return;
    NSString *text=sourceText.string;
    NSString *value=self.replacement.stringValue;
    if(!self.regex.state)value=[NSRegularExpression escapedTemplateForString:value];
    NSRange r=self.matches[self.index].range;
    NSString *result=nil;
    if(sender==self.all){
        r=NSMakeRange(0,text.length);
        result=[self.pattern stringByReplacingMatchesInString:text options:0 range:r withTemplate:value];
    }else result=[self.pattern replacementStringForResult:self.matches[self.index] inString:text offset:0 template:value];
    edit(r,result,NSMakeRange(sender==self.all?0:r.location+result.length,0));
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
    if(!searchBar)searchBar=[FindBar new];
    if(!searchBar.superview)[window.contentView addSubview:searchBar];
    placePanes();
    NSRange r=sourceText.selectedRange;
    if(r.length && r.length<256 && !searchBar.query.stringValue.length)
        searchBar.query.stringValue=[sourceText.string substringWithRange:r];
    [window makeFirstResponder:searchBar.query];
    [searchBar.query selectText:nil];
    [searchBar refresh];
}
