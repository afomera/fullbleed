// Run only in the disposable screenshot copy. Keep the real UI, including
// the slash panel and the live Markdown preview, in each frame.
static BOOL launchDemo(int step) {
    BOOL light=[NSProcessInfo.processInfo.environment[@"FULLBLEED_SITE_THEME"] isEqual:@"Light"];
    NSArray *names=@[@"01-blank",@"02-slash",@"03-t",@"04-ta",@"05-tab",@"06-grid1",@"07-grid2",
        @"08-grid3",@"09-insert",@"10-header",@"11-row",@"12-filled",@"13-visual",@"14-checked",
        @"15-source",@"16-split",@"17-diagram",light?@"18-tokyo-day":@"18-tokyo",light?@"19-rose":@"19-dracula",light?@"20-solarized":@"20-nord",
        @"21-github",light?@"22-light":@"22-dark",
        @"23-plain",@"25-picker",@"26-filter",@"24-color",@"27-themes",@"28-palette",@"29-python",@"30-tabs"];
    NSString *s=sourceText.string;
    if(step>=names.count*2){fprintf(stderr,"TEST PASS\n");return YES;}
    if(step%2){
        NSString *name=names[step/2];
        if(![s hasPrefix:@"# Launch notes"] && step<58){fprintf(stderr,"TEST FAIL launch title\n");return YES;}
        if(step==27 && ![s containsString:@"[x] Review"]){fprintf(stderr,"TEST FAIL review task\n");return YES;}
        if(step==47 || step==49)fprintf(stderr,"PICKER %ld\n",(long)languagePanel.windowNumber);
        if(step==53 || step==55){
            if(!onSettingsPage(@"Appearance") || (step==55 && [settingsSnapshot[@"scroll"] doubleValue]<=0)){
                fprintf(stderr,"TEST FAIL appearance frame %d\n",step);return YES;
            }
            [settingsWindow displayIfNeeded];
        }
        [window.contentView layoutSubtreeIfNeeded];
        [window displayIfNeeded];
        captureAck=[NSProcessInfo.processInfo.environment[@"FULLBLEED_ACK"] stringByAppendingPathComponent:name];
        fprintf(stderr,"TEST CAPTURE %s\n",name.UTF8String);
        return NO;
    }
    switch(step/2){
        case 0:
            sourceText.selectedRange=NSMakeRange(s.length,0);[window makeFirstResponder:sourceText];break;
        case 1:case 2:case 3:case 4:{
            NSString *letter=[@"/tab" substringWithRange:NSMakeRange(step/2-1,1)];
            [sourceText insertText:letter replacementRange:sourceText.selectedRange];
            break;
        }
        case 5:case 6:case 7:{
            if(step==10)acceptQuick();
            if(!quick.cols){fprintf(stderr,"TEST FAIL table grid\n");return YES;}
            CGFloat at=20*(step/2-5);
            NSPoint point=[quick convertPoint:NSMakePoint(25+at,44+at) toView:nil];
            [quick mouseMoved:[NSEvent mouseEventWithType:NSEventTypeMouseMoved location:point modifierFlags:0 timestamp:0 windowNumber:window.windowNumber context:nil eventNumber:0 clickCount:0 pressure:0]];
            break;
        }
        case 8:acceptQuick();break;
        case 9:insertAt([s rangeOfString:@"Column 1 | Column 2 | Column 3"],@"Phase | Owner | Status");break;
        case 10:insertAt([s rangeOfString:@"|   |   |   |"],@"| Design | Mia | Ready |");break;
        case 11:insertAt([s rangeOfString:@"|   |   |   |\n|   |   |   |"],@"| Build | Sam | Ready |\n| Release | Alex | In review |");break;
        case 12:enqueue(@{@"op":@"visual"});break;
        case 13:{
            NSUInteger at=[s rangeOfString:@"- [ ] Review"].location;
            hit(@{@"kind":@"task",@"arg":@"no",@"range":[NSValue valueWithRange:NSMakeRange(at,6)]});
            break;
        }
        case 14:{
            enqueue(@{@"op":@"write"});
            insertAt(NSMakeRange(0,s.length),@"# Launch notes\n\n## Release pipeline\n\n```blood\npub fn publish(draft: str) -> str {\n    \"Ready to ship, $draft!\"\n}\n```\n\n```mermaid\nflowchart LR\n  A(Draft) --> B{Review}\n  B -->|Approved| C(Publish)\n  B -->|Revise| A\n```\n");
            break;
        }
        case 15:enqueue(@{@"op":@"split"});break;
        case 16:enqueue(@{@"op":@"visual"});break;
        case 17:enqueue(@{@"op":@"split"});applyGalleryTheme(galleryTheme(light?@"fullbleed://theme/tokyo-day":@"fullbleed://theme/tokyo-night"));break;
        case 18:applyGalleryTheme(galleryTheme(light?@"fullbleed://theme/rose-pine-dawn":@"fullbleed://theme/dracula"));break;
        case 19:applyGalleryTheme(galleryTheme(light?@"fullbleed://theme/solarized-light":@"fullbleed://theme/nord"));break;
        case 20:applyGalleryTheme(galleryTheme(light?@"fullbleed://theme/github-light":@"fullbleed://theme/github-dark"));break;
        case 21:enqueue(@{@"op":@"theme",@"text":light?@"Light":@"Dark"});break;
        case 22:insertAt([s rangeOfString:@"blood"],@"");break;
        case 23:chooseLanguage([s rangeOfString:@"```"].location);break;
        case 24:picker.search.stringValue=@"blood";
            [picker controlTextDidChange:[NSNotification notificationWithName:NSControlTextDidChangeNotification object:picker.search]];break;
        case 25:[picker accept:nil];break;
        case 26:testSettings(@"open");testSettings(@"Appearance");break;
        case 27:settingsInput(@"scrollDown",@"",0,0);break;
        case 28:{
            testSettings(@"close");
            NSRange start=[s rangeOfString:@"```"];
            NSRange end=[s rangeOfString:@"```mermaid"];
            insertAt(NSMakeRange(start.location,end.location-start.location),
                     @"```python\nfrom datetime import date\n\ndef publish(title: str) -> str:\n    return f\"{title} ships on {date.today()}\"\n```\n\n");
            break;
        }
        case 29:enqueue(@{@"op":@"openTab",@"path":[document.stringByDeletingLastPathComponent stringByAppendingPathComponent:@"Field notes.md"]});break;
    }
    return NO;
}

// Each language starts as a plain fence. Exercise the real filter for every
// prefix and capture the panel over the same split view without keyboard events.
static BOOL filmLanguages(int step){
    NSArray *keys=@[@"blood",@"python",@"php",@"ruby"];
    NSArray *samples=@[
        @"pub fn publish(draft: str) -> str {\n    \"Ready to ship, $draft!\"\n}",
        @"from datetime import date\n\ndef publish(title: str) -> str:\n    return f\"{title} ships on {date.today()}\"",
        @"<?php\nfunction publish(string $title): string {\n    return \"Ready to ship, $title!\";\n}",
        @"def publish(title)\n  \"Ready to ship, #{title}!\"\nend"
    ];
    NSUInteger index=0,n=step/2;
    while(index<keys.count && n>=[keys[index] length]+3){n-=[keys[index] length]+3;index++;}
    if(index==keys.count){fprintf(stderr,"TEST PASS\n");return YES;}
    NSString *key=keys[index],*s=sourceText.string;
    BOOL selecting=n && n<=key.length+1;
    if(step%2){
        if(selecting && (!picker.anchor || !picker.filtered.count)){fprintf(stderr,"TEST FAIL empty filter\n");return YES;}
        if(!selecting && n && ![s containsString:[@"```" stringByAppendingString:key]]){
            fprintf(stderr,"TEST FAIL missing language %s\n",key.UTF8String);return YES;
        }
        NSString *name=[NSString stringWithFormat:@"code-%@-%lu",key,(unsigned long)n];
        [window.contentView layoutSubtreeIfNeeded];[window displayIfNeeded];
        captureAck=[NSProcessInfo.processInfo.environment[@"FULLBLEED_ACK"] stringByAppendingPathComponent:name];
        fprintf(stderr,"TEST CAPTURE %s\n",name.UTF8String);
    }else if(!n){
        insertAt(NSMakeRange(0,s.length),[NSString stringWithFormat:@"# Launch notes\n\n## Release pipeline\n\n```\n%@\n```\n\n```mermaid\nflowchart LR\n  A(Draft) --> B{Review}\n  B -->|Approved| C(Publish)\n  B -->|Revise| A\n```\n",samples[index]]);
    }else if(n==1){
        chooseLanguage([s rangeOfString:@"```"].location);
    }else if(selecting){
        picker.search.stringValue=[key substringToIndex:n-1];
        [picker controlTextDidChange:[NSNotification notificationWithName:NSControlTextDidChangeNotification object:picker.search]];
    }else [picker accept:nil];
    return NO;
}

static BOOL filmActions(int step){
    int n=step/2;
    if(n==6){fprintf(stderr,"TEST PASS\n");return YES;}
    if(step%2){
        NSString *name=[NSString stringWithFormat:@"action-%d",n];
        [window.contentView layoutSubtreeIfNeeded];[window displayIfNeeded];
        captureAck=[NSProcessInfo.processInfo.environment[@"FULLBLEED_ACK"] stringByAppendingPathComponent:name];
        fprintf(stderr,"TEST CAPTURE %s\n",name.UTF8String);
    }else if(n<4){
        NSArray *lines=@[@"flowchart LR",@"  A(Draft) --> B{Review}",@"  B -->|Approved| C(Publish)",@"  B -->|Revise| A"];
        NSString *diagram=[[lines subarrayWithRange:NSMakeRange(0,n+1)] componentsJoinedByString:@"\n"];
        NSString *md=[NSString stringWithFormat:@"# Launch notes\n\n## Release pipeline\n\n```mermaid\n%@\n```\n",diagram];
        insertAt(NSMakeRange(0,sourceText.string.length),md);
    }else if(n==4)enqueue(@{@"op":@"openTab",@"path":[document.stringByDeletingLastPathComponent stringByAppendingPathComponent:@"Field notes.md"]});
    else enqueue(@{@"op":@"prevTab"});
    return NO;
}

static BOOL filmAgents(int step){
    if(step>=3){fprintf(stderr,"TEST PASS\n");return YES;}
    NSString *name=[NSString stringWithFormat:@"agent-%d",step];
    [window.contentView layoutSubtreeIfNeeded];[window displayIfNeeded];
    captureAck=[NSProcessInfo.processInfo.environment[@"FULLBLEED_ACK"] stringByAppendingPathComponent:name];
    fprintf(stderr,"TEST CAPTURE %s\n",name.UTF8String);
    return NO;
}
