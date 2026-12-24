#include "scroll.m"
// Compare visible capital tops, including the clip view's scroll position.
static CGFloat firstCapitalTop(NativeText *text){
    NSLayoutManager *layout=text.layoutManager;
    NSFont *font=[text.textStorage attribute:NSFontAttributeName atIndex:0 effectiveRange:NULL];
    NSRect line=[layout lineFragmentRectForGlyphAtIndex:0 effectiveRange:NULL];
    return text.textContainerOrigin.y+NSMinY(line)+[layout locationForGlyphAtIndex:0].y
        -font.capHeight-NSMinY(text.visibleRect);
}
static void sidebarClick(int x,int y){
    blood_ui_post_event(testHost,4,0,x*16,y*16);
    blood_ui_post_event(testHost,5,0,x*16,y*16);
}
// Wait for the external capture process before changing mode. Image
// conversion can outlast a frame when the machine is busy.
static NSString *captureAck;
static BOOL siteCapture(NSString *expected,NSString *name){
    if(![mode isEqual:expected] || sourceScroll.hidden!=([expected isEqual:@"visual"] || [expected isEqual:@"read"]) ||
       pageScroll.hidden!=[expected isEqual:@"write"])return NO;
    updating=YES;
    [window.contentView layoutSubtreeIfNeeded];
    for(NSTextView *view in @[sourceText,pageText]){
        [view.layoutManager ensureLayoutForTextContainer:view.textContainer];
        view.selectedRange=NSMakeRange(0,0);
        NSScrollView *scroll=view.enclosingScrollView;
        [scroll.contentView scrollToPoint:NSZeroPoint];
        [scroll reflectScrolledClipView:scroll.contentView];
    }
    updating=NO;
    [window displayIfNeeded];
    if(sourceScroll.contentView.bounds.origin.y!=0 || pageScroll.contentView.bounds.origin.y!=0)return NO;
    captureAck=[NSProcessInfo.processInfo.environment[@"FULLBLEED_ACK"] stringByAppendingPathComponent:name];
    fprintf(stderr,"TEST CAPTURE %s\n",name.UTF8String);
    return YES;
}
// Runs in an isolated offscreen process with a disposable file and preferences.
static void smoke(int step){
    if(!testing)return;
    if(queue.count || !page || (captureAck && ![NSFileManager.defaultManager fileExistsAtPath:captureAck])){
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,75*NSEC_PER_MSEC),dispatch_get_main_queue(),^{smoke(step);});
        return;
    }
    if(getenv("FULLBLEED_SCROLL")){scrollBenchmark();return;}
    #define CHECK(cond,msg) if(!(cond)){fprintf(stderr,"TEST FAIL %s at step %d\n",msg,step);return;}
    #define SHOT(name) fprintf(stderr,"TEST CAPTURE %s\n",name)
    #define ACT(action) enqueue(@{@"op":action})
    NSString *s=sourceText.string;
    static NSString *original;
    static NSSize size;
    if(!step && getenv("FULLBLEED_QUICK_TEST")){ACT(@"newTab");step=38;}
    else if(!step && getenv("FULLBLEED_CALLOUT_TEST")){ACT(@"newTab");step=61;}
    else if(!step && getenv("FULLBLEED_RENDER_TEST"))step=136;
    else if(!step && getenv("FULLBLEED_IMAGE_TEST"))step=130;
    else if(!step && getenv("FULLBLEED_SYNTAX_TEST"))step=123;
    else if(!step && getenv("FULLBLEED_SITE"))step=115;
    else if(!step && getenv("FULLBLEED_START_TEST"))step=149;
    else if(!step && getenv("FULLBLEED_GALLERY_TEST"))step=159;
    else if(!step && getenv("FULLBLEED_SETTINGS_TEST")){testSettings(@"open");step=169;}
    else if(!step && getenv("FULLBLEED_READING_TEST")){SHOT("before-search");step=105;}
    else if(!step && getenv("FULLBLEED_SIDEBAR_TEST"))step=94;
    else if(!step && getenv("FULLBLEED_RESIZE_TEST"))step=83;
    else switch(step){
        case 0:{
            original=s.copy;
            CHECK([s hasPrefix:@"# Editor test"],"startup");
            CHECK([pageText.string containsString:@"big ideas"] && ![pageText.string containsString:@"**big"],"strong markup");
            __block int tasks=0;
            [pageText.textStorage enumerateAttribute:@"FBAction" inRange:NSMakeRange(0,pageText.string.length) options:0 usingBlock:^(id obj,NSRange range,BOOL *stop){if([obj[@"kind"] isEqual:@"task"])tasks++;}];
            CHECK(tasks==3,"tasks");
            CHECK([pageText.textStorage attribute:@"FBShortcut" atIndex:NSMaxRange([pageText.string rangeOfString:@"Save your first note with "]) effectiveRange:nil],"shortcut keycaps");
            CHECK([pageText.string containsString:@"Tip"],"callout");
            NSUInteger cell=[pageText.string rangeOfString:@"Action\nShortcut"].location+7;
            NSParagraphStyle *style=[pageText.textStorage attribute:NSParagraphStyleAttributeName atIndex:cell effectiveRange:nil];
            CHECK(style.textBlocks.count==1 && style.alignment==NSTextAlignmentRight,"native table");
            __block int attachments=0;
            [pageText.textStorage enumerateAttribute:NSAttachmentAttributeName inRange:NSMakeRange(0,pageText.string.length) options:0 usingBlock:^(id obj,NSRange range,BOOL *stop){if(obj)attachments++;}];
            fprintf(stderr,"TEST %d attachments, %lu languages, source origin %.2f scroll %.2f\n",attachments,(unsigned long)[json(data(syntaxRuns(@":languages",@""))) count],sourceText.textContainerOrigin.y,sourceScroll.contentView.bounds.origin.y);
            CHECK(attachments>=4,"native code icons, diagrams and math");
            CHECK(![pageText.string containsString:@"flowchart LR"],"Mermaid");
            CHECK(![pageText.string containsString:@"frac{"],"math");
            CHECK([json(data(syntaxRuns(@":languages",@""))) count]>190,"grammars");
            SHOT("native-split");
            CHECK(sourceScroll.contentView.bounds.origin.y==0 && pageScroll.contentView.bounds.origin.y==0,"initial top margin");
            break;
        }
        case 1:
            [sourceText insertText:@"x" replacementRange:NSMakeRange(0,0)];
            break;
        case 2:
            CHECK([s hasPrefix:@"x#"],"typing");
            ACT(@"undo");break;
        case 3:
            CHECK([s isEqual:original],"undo");
            ACT(@"visual");break;
        case 4:{
            CHECK(visual() && pageText.editable && sourceScroll.hidden,"visual mode");
            CHECK(fabs(pageScroll.frame.size.width-window.contentView.bounds.size.width)<1,"full visual width");
            NSRange r=[pageText.string rangeOfString:@"big ideas"];
            [pageText insertText:@"native editing 🩸" replacementRange:r];break;
        }
        case 5:{
            CHECK([s containsString:@"**native editing 🩸**"],"visual edit keeps formatting");
            CHECK([pageText.string containsString:@"native editing 🩸"],"visual update");
            NSRange r=[pageText.string rangeOfString:@"little space"];
            pageText.selectedRange=r;
            ACT(@"bold");break;
        }
        case 6:
            CHECK([s containsString:@"**little space**"],"format selection");
            SHOT("native-visual");break;
        case 7: ACT(@"write");break;
        case 8:
            CHECK([mode isEqual:@"write"] && [s containsString:@"native editing 🩸"],"source round trip");
            CHECK(sourceScroll.frame.size.width==window.contentView.bounds.size.width,"full source width");
            SHOT("native-source");break;
        case 9: ACT(@"undo");break;
        case 10: ACT(@"undo");break;
        case 11:{
            CHECK([s isEqual:original],"undo across views");
            size=window.contentView.frame.size;
            [window setContentSize:NSMakeSize(1050,1150)];ACT(@"read");break;
        }
        case 12:
            CHECK(pageScroll.frame.origin.y==42 && NSMaxY(pageScroll.frame)==window.contentView.bounds.size.height-55,"live preview height");
            SHOT("native-tall");break;
        case 13:
            [window setContentSize:size];ACT(@"split");break;
        case 14: ACT(@"vertical");break;
        case 15:
            CHECK(pageScroll.frame.size.height+sourceScroll.frame.size.height==slot.size.height,"stacked split");
            ACT(@"detachWrite");break;
        case 16:
            CHECK(sourceScroll.window==floating && pageScroll.window==window,"detach");
            ACT(@"dock");break;
        case 17: ACT(@"horizontal");break;
        case 18:[sourceScroll.contentView scrollToPoint:NSMakePoint(0,110)];ACT(@"newTab");break;
        case 19:{
            CHECK(!s.length,"new tab");ACT(@"bold");break;
        }
        case 20: CHECK([s isEqual:@"**bold**"],"new tab format");ACT(@"prevTab");break;
        case 21:{
            CHECK([s isEqual:original],"restore tab");
            CHECK(fabs(sourceScroll.contentView.bounds.origin.y-110)<3,"restore tab offset");
            chooseLanguage([s rangeOfString:@"```blood"].location);
            CHECK(picker.anchor==pageText && picker.search.currentEditor,"language panel focus");
            for(NSString *key in @[@"r",@"u",@"b",@"y"]){
                NSEvent *typed=[NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint modifierFlags:0 timestamp:0 windowNumber:languagePanel.windowNumber context:nil characters:key charactersIgnoringModifiers:key isARepeat:NO keyCode:0];
                [NSApp sendEvent:typed];
            }
            CHECK([picker.search.stringValue isEqual:@"ruby"] && [picker.filtered.firstObject[0] isEqual:@"Ruby"],"actual search typing");
            [NSApp sendEvent:[NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint modifierFlags:0 timestamp:0 windowNumber:languagePanel.windowNumber context:nil characters:@"\r" charactersIgnoringModifiers:@"\r" isARepeat:NO keyCode:36]];
            break;
        }
        case 22:{
            CHECK([s containsString:@"```ruby"],"language choice");
            NSUInteger pos=[s rangeOfString:@"- [ ] Check"].location;
            hit(@{@"kind":@"task",@"arg":@"no",@"range":[NSValue valueWithRange:NSMakeRange(pos,6)]});break;
        }
        case 23:CHECK([s containsString:@"[x] Check"],"task toggle");ACT(@"save");break;
        case 24:testSettings(@"open");testSettings(@"Shortcuts");break;
        case 25:testSettings(@"checkBindings");testSettings(@"resetBindings");testSettings(@"close");break;
        case 26:enqueue(@{@"op":@"theme",@"text":@"Light"});break;
        case 27:CHECK(![palette[@"dark"] boolValue],"light theme");SHOT("native-light");break;
        case 28:enqueue(@{@"op":@"theme",@"text":@"Dark"});ACT(@"newTab");break;
        case 29:
            [window setContentSize:NSMakeSize(840,560)];
            ACT(@"visual");break;
        case 30:
            insertAt(NSMakeRange(0,0),@"Draft notes\n\n```text\nHello, FullBleed!\n```\n\n- [x] Write the first draft\n- [ ] Review the changes\n\nReady for another paragraph.\n");break;
        case 31:{
            CHECK(visual() && pageText.cards.count==1,"visual fixture");
            SHOT("visual-example");break;
        }
        case 32:{
            NSRange body=[pageText.cards.firstObject[@"body"] rangeValue];
            [pageText insertText:@"!" replacementRange:NSMakeRange(NSMaxRange(body),0)];break;
        }
        case 33:
            CHECK([s containsString:@"FullBleed!!\n```"],"edit code");
            exitBlock(pageText.cards.firstObject);break;
        case 34:
            CHECK(sourceText.selectedRange.location>=[s rangeOfString:@"```\n\n-"].location+4,"leave code block");
            testSettings(@"open");testSettings(@"Editor");break;
        case 35:SHOT("editor");break;
        case 36:testSettings(@"numbers");break;
        case 37:{
            CHECK(gutterWidth()==20*zoom && [preferences[@"code_numbers"] boolValue],"hide source numbers independently");
            testSettings(@"code_numbers");break;
        }
        case 38:{
            NSUInteger i=[pageText.cards.firstObject[@"body"] rangeValue].location;
            NSParagraphStyle *style=[pageText.textStorage attribute:NSParagraphStyleAttributeName atIndex:i effectiveRange:nil];
            CHECK(style.headIndent==12*zoom && ![preferences[@"code_numbers"] boolValue],"code gutter collapses");
            testSettings(@"close");SHOT("visual-no-numbers");break;
        }
        case 39: CHECK([preferences[@"slash"] boolValue],"slash enabled by default");testSettings(@"open");testSettings(@"Editor");testSettings(@"slash");break;
        case 40: CHECK(![preferences[@"slash"] boolValue],"slash setting disables menu");testSettings(@"slash");testSettings(@"close");ACT(@"write");break;
        case 41:
            CHECK([preferences[@"slash"] boolValue],"setting");
            sourceText.selectedRange=NSMakeRange(s.length,0);
            [sourceText insertText:@"/" replacementRange:sourceText.selectedRange];break;
        case 42: CHECK(quick.items.count>10,"source slash menu");SHOT("slash");break;
        case 43: [sourceText insertText:@"table" replacementRange:sourceText.selectedRange];break;
        case 44:{
            CHECK([quick.items.firstObject[2] isEqual:@"table"],"table search");
            acceptQuick();
            CHECK(quick.cols==3 && quick.rows==3,"inline grid");
            quickKey([NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint modifierFlags:0 timestamp:0 windowNumber:window.windowNumber context:nil characters:@"" charactersIgnoringModifiers:@"" isARepeat:NO keyCode:124]);
            SHOT("inline-grid");break;
        }
        case 45:acceptQuick();CHECK([sourceText.string containsString:@"| Column 4 |"],"table size");ACT(@"visual");break;
        case 46:insertAt(NSMakeRange(s.length,0),@"\n\n");break;
        case 47:[pageText insertText:@"/" replacementRange:pageText.selectedRange];break;
        case 48:CHECK(quick!=nil,"visual slash menu");[pageText insertText:@"note" replacementRange:pageText.selectedRange];break;
        case 49:CHECK([quick.items.firstObject[2] isEqual:@"callout:NOTE"],"note search");acceptQuick();break;
        case 50:CHECK([s hasSuffix:@"> [!NOTE]\n> "],"note inserted");ACT(@"split");break;
        case 51:{
            CHECK(!grip.hidden,"split grip");
            NSPoint start=[grip convertPoint:NSMakePoint(8,18) toView:nil];
            NSPoint end=[window.contentView convertPoint:NSMakePoint(NSMidX(slot),NSMinY(slot)+8) toView:nil];
            [grip mouseDown:[NSEvent mouseEventWithType:NSEventTypeLeftMouseDown location:start modifierFlags:0 timestamp:0 windowNumber:window.windowNumber context:nil eventNumber:1 clickCount:1 pressure:1]];
            [grip mouseDragged:[NSEvent mouseEventWithType:NSEventTypeLeftMouseDragged location:end modifierFlags:0 timestamp:0 windowNumber:window.windowNumber context:nil eventNumber:2 clickCount:1 pressure:1]];
            SHOT("drag");break;
        }
        case 52:[grip mouseUp:nil];break;
        case 53:CHECK(stacked && !reverse && NSMaxY(pageScroll.frame)==NSMinY(sourceScroll.frame),"drag preview below");testSettings(@"open");testSettings(@"Panes");break;
        case 54:SHOT("panes");break;
        case 55:testSettings(@"close");ACT(@"visual");break;
        case 56:
            insertAt(NSMakeRange(0,s.length),@"# Review\n\n> A quote with **bold** and `code`.\n> A line below it.\n>\n> One more paragraph.\n\n[Visit Blood](https://blood-lang.org)\n\n```ruby\nputs 'hello'\n```\n\nEnd.\n");
            break;
        case 57:{
            CHECK(pageText.cards.count==2 && [pageText.cards.firstObject[@"tone"] isEqual:@"muted"],"continuous quote");
            NSUInteger pos=[pageText.string rangeOfString:@"Visit Blood"].location;
            NSUInteger glyph=[pageText.layoutManager glyphIndexForCharacterAtIndex:pos];
            NSRect link=[pageText.layoutManager boundingRectForGlyphRange:NSMakeRange(glyph,1) inTextContainer:pageText.textContainer];
            NSPoint pt=NSMakePoint(pageText.textContainerOrigin.x+NSMidX(link),pageText.textContainerOrigin.y+NSMidY(link));
            CHECK([[pageText actionAt:pt][@"kind"] isEqual:@"link"],"link hotspot");
            pt.x+=280;CHECK(![pageText actionAt:pt],"empty space is text");
            SHOT("native-quotes");break;
        }
        case 58:ACT(@"detachRead");break;
        case 59:{
            NSDictionary *card=pageText.cards.lastObject;
            NSRect badge=[pageText badgeRect:card box:[pageText cardBounds:card]];
            NSPoint p=NSMakePoint(NSMidX(badge),NSMidY(badge));
            CHECK([[pageText actionAt:p][@"kind"] isEqual:@"picker"],"badge hotspot");
            chooseLanguage([card[@"fence"] unsignedIntegerValue]);
            CHECK(picker.anchor==pageText && languagePanel.parentWindow==floating,"picker follows detached preview");
            NSRect a=[floating convertRectToScreen:[pageText convertRect:badge toView:nil]];
            CHECK(fabs(NSMinX(languagePanel.frame)-NSMinX(a))<1 && !NSIntersectsRect(a,languagePanel.frame),"picker anchors to button");
            NSRect lower=floatingFrame(NSMakeRect(210,30,75,26),NSMakeRect(0,0,900,600));
            CHECK(NSMinY(lower)>56 && NSMaxY(lower)<=600,"flip near bottom");
            fprintf(stderr,"PICKER %ld\n",(long)languagePanel.windowNumber);
            SHOT("native-picker");break;
        }
        case 60:closePicker();ACT(@"dock");break;
        case 61:ACT(@"newTab");break;
        case 62:
            [window setContentSize:NSMakeSize(860,830)];ACT(@"visual");break;
        case 63:
            edit(NSMakeRange(0,s.length),@"## Before you publish\n\n"
                @"> [!NOTE]\n> Your changes stay in this **draft** until you save.\n\n"
                @"> [!TIP]\n> Use `⇧ ⌘ S` to save a copy before making edits.\n\n"
                @"> [!IMPORTANT]\n> Check the [style guide](https://github.github.com/gfm/) before sharing your work.\n> Make sure the examples match the latest release.\n\n"
                @"> [!WARNING]\n> Moving the document may break relative image paths.\n\n"
                @"> [!CAUTION]\n> Publishing makes this document visible to everyone.\n\n"
                @"> A regular quote keeps its own style.\n",NSMakeRange(0,0));break;
        case 64:
            for(NSDictionary *card in pageText.cards)if(card[@"alert"]){CHECK(card[@"icon"]!=nil,"callout symbol");}
            CHECK(pageText.cards.count==6,"five callouts and a quote");
            SHOT("native-callouts");break;
        case 65:ACT(@"read");enqueue(@{@"op":@"theme",@"text":@"Light"});break;
        case 66:SHOT("native-callouts-light");break;
        case 67:
            ACT(@"visual");enqueue(@{@"op":@"theme",@"text":@"Dark"});break;
        case 68:
            edit(NSMakeRange(0,s.length),@"## Draft\n\n\nThe **next paragraph** is still here.\n\n```yaml\nstatus: ready\n```\n",NSMakeRange(10,0));break;
        case 69:
            for(int k=0;k<3;k++)[pageText insertText:@"`" replacementRange:pageText.selectedRange];
            break;
        case 70:
            CHECK([s containsString:@"\n```\n\n```\n\nThe **next paragraph**"],"paired fence before existing content");
            CHECK(openingFence==10 && sourceText.selectedRange.location==13,"caret after opening ticks");
            CHECK(pageText.cards.count==2 && [pageText.string containsString:@"YAML"],"separate YAML block");
            [pageText insertText:@"php" replacementRange:pageText.selectedRange];break;
        case 71:
            CHECK([s containsString:@"```php\n\n```"] && [pageText.string containsString:@"```php"],"type language");
            SHOT("native-fence-entry");break;
        case 72:[pageText insertNewline:nil];break;
        case 73:{
            NSRange code=[pageText.cards.firstObject[@"source"] rangeValue];
            CHECK(openingFence==NSNotFound && code.length==0 && sourceText.selectedRange.location==code.location,"Return enters existing blank line");
            CHECK([pageText.string containsString:@"PHP"],"PHP capitalization");
            CHECK([languageTitle(@"tsx") isEqual:@"TSX"] && [languageTitle(@"yml") isEqual:@"YAML"] && [languageTitle(@"graphql") isEqual:@"GraphQL"],"catalog names");
            SHOT("native-fence-empty");break;
        }
        case 74:[pageText insertText:@"echo 'Hello';" replacementRange:pageText.selectedRange];break;
        case 75:
            CHECK([s containsString:@"```php\necho 'Hello';\n```\n\nThe **next paragraph**"],"type first code line safely");
            SHOT("native-fence-php");break;
        case 76:ACT(@"undo");break;
        case 77:CHECK([s containsString:@"```php\n\n```"],"undo first code line");ACT(@"undo");break;
        case 78:CHECK([s containsString:@"```\n\n```"],"undo info");ACT(@"undo");break;
        case 79:CHECK([s containsString:@"\n``\nThe **next paragraph**"],"undo auto-close");edit(NSMakeRange(0,s.length),@"",NSMakeRange(0,0));break;
        case 80:[pageText insertText:@"```" replacementRange:pageText.selectedRange];break;
        case 81:[pageText insertNewline:nil];break;
        case 82:
            CHECK([s isEqual:@"```\n\n```\n"] && [pageText.string containsString:@"Plain Text"],"blank language at EOF");
            [pageText insertText:@"abc" replacementRange:pageText.selectedRange];break;
        case 83:CHECK([s isEqual:@"```\nabc\n```\n"],"plain text insertion");break;
        case 84:ACT(@"split");break;
        case 85:[window setContentSize:NSMakeSize(2560,1325)];break;
        case 86:case 88:{
            if(getenv("FULLBLEED_RESIZE_TEST")){
                CGFloat source=firstCapitalTop(sourceText),preview=firstCapitalTop(pageText);
                fprintf(stderr,"TEST first line Source %.2f Preview %.2f\n",source,preview);
                CHECK(sourceScroll.contentView.bounds.origin.y==0 && pageScroll.contentView.bounds.origin.y==0,"split stays at top");
                CHECK(fabs(source-preview)<=1,"matching split top margins");
            }
            if(step==86){SHOT("toolbar-wide");}else{SHOT("toolbar-small");}
            break;
        }
        case 87:[window setContentSize:NSMakeSize(840,640)];break;
        case 89:
            CHECK(bottomInset==42,"bottom controls");
            sidebarClick(42,619);break;
        case 90:
            CHECK(sourceScroll.hidden!=pageScroll.hidden,"Edit shows one editor");
            if(!getenv("FULLBLEED_RESIZE_TEST")){fprintf(stderr,"TEST PASS\n");return;}
            CHECK([mode isEqual:@"write"],"default Source editor");
            sidebarClick(295,619);break;
        case 91:
            CHECK(visual() && pageScroll.frame.size.width==840,"flip to Visual editor");
            SHOT("toolbar-visual");
            break;
        case 92:
            [pageScroll.contentView scrollToPoint:NSMakePoint(0,pageText.textContainerInset.height)];
            ACT(@"write");break;
        case 93:
            [sourceScroll.contentView scrollToPoint:NSZeroPoint];
            ACT(@"split");break;
        case 94:
            CHECK(pageScroll.contentView.bounds.origin.y==0,"restored preview top after switching views");
            ACT(@"larger");step=122;break;
        case 123:
            CHECK(fabs(firstCapitalTop(sourceText)-firstCapitalTop(pageText))<=1,"split top after zoom");
            fprintf(stderr,"TEST PASS\n");return;
        case 95:{
            NSString *root=[document.stringByDeletingLastPathComponent stringByAppendingPathComponent:@"Writing"];
            folderStyles[[root stringByAppendingPathComponent:@"Notes"]]=@{@"symbol":@"archivebox",@"tint":@"#d8ab21"};
            folderStyles[[root stringByAppendingPathComponent:@"Projects"]]=@{@"symbol":@"paintbrush",@"tint":@"#9762dc"};
            folderStyles[[root stringByAppendingPathComponent:@"Research"]]=@{@"symbol":@"graduationcap",@"tint":@"#57b863"};
            [expandedFolders addObject:[root stringByAppendingPathComponent:@"Projects"]];
            [expandedFolders addObject:[root stringByAppendingPathComponent:@"Research"]];
            browseFolder([NSURL fileURLWithPath:root isDirectory:YES]);
            ACT(@"outline");ACT(@"visual");break;
        }
        case 96:
            CHECK(leftInset==240 && rightInset==240 && NSWidth(slot)==window.contentView.bounds.size.width-480,"two sidebars");
            sidebarClick(90,145);break;
        case 97:
            CHECK(expandedFolders.count==4,"expand folder");
            [sidebarEdge resizeTo:268];[outlineEdge resizeTo:218];break;
        case 98:
            CHECK(leftInset==268 && rightInset==218 && NSMinX(pageScroll.frame)==268,"resize sidebars");
            SHOT("locations");break;
        case 99:
            sidebarClick(100,207);break;
        case 100:
            CHECK([s hasPrefix:@"# Ideas"],"open file in nested folder");
            enqueue(@{@"op":@"theme",@"text":@"Light"});break;
        case 101:SHOT("locations-light");break;
        case 102:
            sidebarClick(54,145);break;
        case 103:{
            FolderStyleController *style=(FolderStyleController *)folderPopover.contentViewController;
            CHECK([style.path.lastPathComponent isEqual:@"Notes"],"folder icon opens appearance");
            [(NSButton *)[style.view viewWithTag:6] performClick:nil];
            [(NSButton *)[style.view viewWithTag:12] performClick:nil];
            CHECK([folderStyles[style.path][@"symbol"] isEqual:@"star"] && [folderStyles[style.path][@"tint"] isEqual:folderColors()[6]],"color and icon choices");
            [folderPopover close];
            NSString *root=locations.firstObject;
            NSMutableArray *rows=[NSMutableArray array];
            listFolder([NSURL fileURLWithPath:root],expandedFolders,folderStyles,@"",0,rows);
            CHECK([[rows valueForKey:@"path"] containsObject:[root stringByAppendingPathComponent:@"Notes/Reference.txt"]],"non-Markdown files visible");
            FolderMenu *menu=sidebarMenu(root,YES);
            [menu performActionForItemAtIndex:[menu indexOfItemWithTitle:@"Remove from Sidebar"]];
            CHECK(!locations.count && [NSFileManager.defaultManager fileExistsAtPath:document],"unpin preserves the file");
            [window setContentSize:NSMakeSize(840,640)];break;
        }
        case 104:
            CHECK(NSWidth(slot)>=440 && rightInset>=184 && leftInset>=184,"protect editor width");
            ACT(@"sidebar");ACT(@"outline");break;
        case 105:
            CHECK(NSWidth(slot)==840 && !leftInset && !rightInset,"hide both panels");
            fprintf(stderr,"TEST PASS\n");return;
        case 106:{
            NSString *shown=pageText.string;
            CHECK(![shown containsString:@"==highlighted"],"hide highlight delimiters");
            CHECK([pageText.textStorage attribute:NSBackgroundColorAttributeName atIndex:[shown rangeOfString:@"highlighted phrase"].location effectiveRange:nil],"highlight attribute");
            CHECK([pageText.textStorage attribute:NSToolTipAttributeName atIndex:[shown rangeOfString:@"footnote."].location+9 effectiveRange:nil],"footnote tooltip");
            CHECK([[pageText.textStorage attribute:NSForegroundColorAttributeName atIndex:[shown rangeOfString:@"+Ship"].location effectiveRange:nil] isEqual:ink(@"green")],"diff addition");
            CHECK([[sourceText.textStorage attribute:NSForegroundColorAttributeName atIndex:[s rangeOfString:@"-Ship"].location effectiveRange:nil] isEqual:ink(@"accent")],"diff removal");
            __block int formulas=0;
            [pageText.textStorage enumerateAttribute:@"FBAction" inRange:NSMakeRange(0,shown.length) options:0 usingBlock:^(id obj,NSRange r,BOOL *stop){
                if(([obj[@"kind"] isEqual:@"math"] || [obj[@"kind"] isEqual:@"equation"]) && [shown characterAtIndex:r.location]==0xfffc)formulas++;
            }];
            CHECK(formulas==2,"inline and display math");
            ACT(@"find");break;
        }
        case 107:
            CHECK(searchBar.superview,"find opened");
            searchBar.query.stringValue=@"Release-([0-9]+)";
            [searchBar refresh];CHECK(!searchBar.matches.count,"literal match");
            [searchBar.regex performClick:nil];
            CHECK(searchBar.matches.count==3,"case insensitive regex");
            [searchBar.matchCase performClick:nil];
            CHECK(searchBar.matches.count==2,"case sensitive regex");
            break;
        case 108:SHOT("native-search");break;
        case 109:
            searchBar.replacement.stringValue=@"Version $1";
            [searchBar.all performClick:nil];break;
        case 110:
            CHECK([s containsString:@"Version 12, release-18, Version 23"],"regex capture replacement");
            searchBar.query.stringValue=@"[";[searchBar refresh];
            CHECK(!searchBar.matches.count && !searchBar.all.enabled,"invalid regex");
            [searchBar dismiss:nil];ACT(@"undo");break;
        case 111:
            CHECK([s containsString:@"Release-12, release-18, Release-23"],"undo regex replacement");
            selectSource([s rangeOfString:@"Friday"],NO);
            ACT(@"link");break;
        case 112:
            CHECK([s containsString:@"[Friday](https://)"],"insert Markdown link");ACT(@"undo");break;
        case 113:
            ACT(@"read");break;
        case 114:{
            [pageScroll.contentView scrollToPoint:NSZeroPoint];
            NSUInteger index=[pageText.string rangeOfString:@"highlighted"].location;
            NSLayoutManager *layout=pageText.layoutManager;
            NSUInteger glyph=[layout glyphIndexForCharacterAtIndex:index];
            NSRect rect=[layout boundingRectForGlyphRange:NSMakeRange(glyph,1) inTextContainer:pageText.textContainer];
            NSPoint origin=pageText.textContainerOrigin;
            NSPoint point=[pageText convertPoint:NSMakePoint(origin.x+NSMinX(rect)+1,origin.y+NSMidY(rect)) toView:nil];
            NSUInteger last=[pageText.string rangeOfString:@"\uFFFC" options:NSBackwardsSearch].location;
            NSRect image=[layout boundingRectForGlyphRange:NSMakeRange([layout glyphIndexForCharacterAtIndex:last],1) inTextContainer:pageText.textContainer];
            NSDictionary *hitImage=[pageText actionAt:NSMakePoint(origin.x+NSMidX(image),origin.y+NSMidY(image))];
            CHECK([hitImage[@"kind"] isEqual:@"enlarge"],"zoom image action");
            [pageText mouseDown:[NSEvent mouseEventWithType:NSEventTypeLeftMouseDown location:point modifierFlags:0 timestamp:0 windowNumber:window.windowNumber context:nil eventNumber:1 clickCount:2 pressure:1]];
            break;
        }
        case 115:
            CHECK([mode isEqual:@"write"] && NSLocationInRange(sourceText.selectedRange.location,[s rangeOfString:@"highlighted"]),"double click to source");fprintf(stderr,"TEST PASS\n");return;
        case 116:{
            CHECK([appearance isEqual:NSProcessInfo.processInfo.environment[@"FULLBLEED_SITE_THEME"]?:@"Dark"],"capture theme");
            CHECK(![pageText.string containsString:@"flowchart LR"],"site diagram");
            CHECK(siteCapture(@"split",@"site-split"),"top of split");break;
        }
        case 117:ACT(@"visual");ACT(@"outline");break;
        case 118:CHECK(siteCapture(@"visual",@"site-visual"),"top of visual");break;
        case 119:ACT(@"write");break;
        case 120:CHECK(siteCapture(@"write",@"site-source"),"top of source");break;
        case 121:ACT(@"read");break;
        case 122:CHECK(siteCapture(@"read",@"site-preview"),"top of preview");step=126;break;
        case 124:{
            CHECK(languageCatalog().count>=206,"language catalog");
            CHECK(icons.count>=1215 && [icons[@"js"] isEqual:icons[@"javascript"]] &&
                  [[NSImage alloc] initWithData:data(icons[@"php"])],"compressed language icons");
            CHECK(![pageText.string containsString:@"private note"],"comment hidden");
            CHECK([pageText.string containsString:@"<!-- literal -->"],"inline example visible");
            NSDictionary *expected=@{@"private note":@"muted",@"second line":@"muted",
                @"literal":@"accent",@"data-id":@"blue",@"const":@"violet",@"42":@"gold"};
            for(NSString *token in expected){
                NSUInteger pos=[s rangeOfString:token].location;
                CHECK(pos!=NSNotFound && [[sourceText.textStorage attribute:NSForegroundColorAttributeName atIndex:pos effectiveRange:nil] isEqual:ink(expected[token])],token.UTF8String);
            }
            SHOT("highlighting");break;
        }
        case 125:ACT(@"sidebar");break;
        case 126:
            CHECK(leftInset>0,"show settings sidebar");
            SHOT("sidebar-settings");
            sidebarClick(26,(int)window.contentView.bounds.size.height-21);
            step=138;break;
        case 139:CHECK(settings.window.visible,"sidebar settings");fprintf(stderr,"TEST PASS\n");return;
        case 131:{
            original=s.copy;
            NSString *shown=pageText.string;
            CHECK([shown hasPrefix:@"untitled"] && ![shown containsString:@"<span"],"no HTML markup");
            CHECK([pageText.textStorage attribute:NSBackgroundColorAttributeName atIndex:0 effectiveRange:nil],"mark highlight");
            NSUInteger pink=[shown rangeOfString:@"its a girl!"].location;
            CHECK(pink!=NSNotFound && [[pageText.textStorage attribute:NSForegroundColorAttributeName atIndex:pink effectiveRange:nil] isEqual:rgb(@"#ec4899")],"span foreground");
            CHECK([shown containsString:@"fwasfa"] && ![shown containsString:@"fwasfa\nfsafas"] && [shown containsString:@"fsafafaf"],"table width");
            CHECK(![shown containsString:@"folded note"] && [shown containsString:@"Try closing"],"initial disclosure state");
            CHECK(![shown containsString:@"Load image"] && pendingImages.count==0,"collapsed images stay unloaded");
            SHOT("html-folded");break;
        }
        case 132:{
            BOOL automatic=[preferences[@"remote_images"] boolValue];
            CHECK(automatic==!getenv("FULLBLEED_MANUAL_IMAGES"),"image loading preference");
            for(NSString *label in (automatic?@[@"Show screenshots"]:@[@"Show screenshots",@"Server",@"Missing"])){
                NSUInteger pos=[pageText.string rangeOfString:label].location;
                CHECK(pos!=NSNotFound,"clickable label");
                NSDictionary *action=[pageText.textStorage attribute:@"FBAction" atIndex:pos effectiveRange:nil];
                CHECK(action!=nil,"clickable action");
                hit(action);
            }
            break;
        }
        case 133:{
            if(pendingImages.count){dispatch_after(dispatch_time(DISPATCH_TIME_NOW,100*NSEC_PER_MSEC),dispatch_get_main_queue(),^{smoke(133);});return;}
            CHECK([pageText.string containsString:@"folded note"] && ![pageText.string containsString:@"nested paragraph"],"nested disclosure");
            CHECK([pageText.string containsString:@"Retry"],"failed request offers retry");
            __block int loaded=0;
            [pageText.textStorage enumerateAttribute:NSAttachmentAttributeName inRange:NSMakeRange(0,pageText.string.length) options:0 usingBlock:^(NSTextAttachment *attachment,NSRange r,BOOL *stop){
                if(attachment.image)loaded++;
            }];
            CHECK(loaded==2,"local and remote attachments");
            NSUInteger pos=[pageText.string rangeOfString:@"More details"].location;
            CHECK(pos!=NSNotFound,"nested summary");
            hit([pageText.textStorage attribute:@"FBAction" atIndex:pos effectiveRange:nil]);
            CHECK([pageText.string containsString:@"nested paragraph"],"nested disclosure expands");
            __block int zoomable=0;
            [pageText.layoutManager ensureLayoutForTextContainer:pageText.textContainer];
            [pageText.textStorage enumerateAttribute:NSAttachmentAttributeName inRange:NSMakeRange(0,pageText.string.length) options:0 usingBlock:^(NSTextAttachment *attachment,NSRange r,BOOL *stop){
                if(!attachment.image)return;
                NSLayoutManager *layout=pageText.layoutManager;
                NSUInteger glyph=[layout glyphIndexForCharacterAtIndex:r.location];
                NSRect box=[layout boundingRectForGlyphRange:NSMakeRange(glyph,1) inTextContainer:pageText.textContainer];
                NSPoint inset=pageText.textContainerOrigin;
                NSDictionary *action=[pageText actionAt:NSMakePoint(inset.x+NSMidX(box),inset.y+NSMidY(box))];
                if([action[@"kind"] isEqual:@"enlarge"])zoomable++;
            }];
            CHECK(zoomable==3,"all three nested images support zoom");
            SHOT("html-expanded");break;
        }
        case 134:{
            NSUInteger pos=[pageText.string rangeOfString:@"Show screenshots"].location;
            hit([pageText.textStorage attribute:@"FBAction" atIndex:pos effectiveRange:nil]);
            CHECK(![pageText.string containsString:@"folded note"] && [original isEqual:s],"toggle preserved source");
            ACT(@"visual");break;
        }
        case 135:{
            CHECK([mode isEqual:@"visual"] && ![pageText.string containsString:@"<mark"] && [original isEqual:s],"visual mode");
            ACT(@"read");break;
        }
        case 136:CHECK([mode isEqual:@"read"] && [pageText.string hasPrefix:@"untitled"],"preview");fprintf(stderr,"TEST PASS\n");return;
        case 137:{
            __block int charts=0,equations=0;
            [pageText.textStorage enumerateAttribute:@"FBAction" inRange:NSMakeRange(0,pageText.string.length) options:0 usingBlock:^(NSDictionary *action,NSRange r,BOOL *stop){
                NSTextAttachment *item=[pageText.textStorage attribute:NSAttachmentAttributeName atIndex:r.location effectiveRange:nil];
                if(!item.image || !item.image.size.width)return;
                if([action[@"kind"] isEqual:@"diagram"])charts++;
                if([action[@"kind"] isEqual:@"equation"])equations++;
            }];
            fprintf(stderr,"FIGURES %d diagrams, %d equations\n",charts,equations);
            for(NSDictionary *run in page[@"runs"])if([run[@"kind"] isEqual:@"diagram"] && ![run[@"rendered"] length])
                fprintf(stderr,"NO SVG %s\n",[run[@"text"] UTF8String]);
            CHECK(charts==23 && equations>=3,"gallery");
            SHOT("gallery");break;
        }
        case 150:{
            NSString *test=NSProcessInfo.processInfo.environment[@"FULLBLEED_START_TEST"];
            if([test isEqual:@"skip"]){
                CHECK([mode isEqual:@"write"] && !s.length,"opted out into source");
                CHECK(window.firstResponder==sourceText,"focus blank source on launch");
                showSettings();[settings select:@"General"];
                fprintf(stderr,"SETTINGS %ld\n",(long)settings.window.windowNumber);
                step=156;break;
            }
            CHECK([mode isEqual:@"start"] && sourceScroll.hidden && pageScroll.hidden && !s.length,"launch screen");
            if([test isEqual:@"recent"]){SHOT("start-recent");step=154;break;}
            SHOT("start-new");break;
        }
        case 151:
            sidebarClick(window.contentView.bounds.size.width-95,window.contentView.bounds.size.height-29);break;
        case 152:
            CHECK(![preferences[@"start_screen"] boolValue] && [mode isEqual:@"start"],"opt out");
            sidebarClick(window.contentView.bounds.size.width/2,window.contentView.bounds.size.height/2+16);break;
        case 153:
            CHECK([mode isEqual:@"split"] && window.firstResponder==sourceText && !s.length && !document.length,"new blank draft");
            fprintf(stderr,"TEST PASS\n");return;
        case 155:
            sidebarClick(window.contentView.bounds.size.width/2+115,window.contentView.bounds.size.height/2-96);break;
        case 156:
            CHECK([mode isEqual:@"split"] && [s hasPrefix:@"# Editor test"] && [document.lastPathComponent isEqual:@"Field Notes.md"],"open recent");
            fprintf(stderr,"TEST PASS\n");return;
        case 157:
            CHECK(settings.controls[@"start_screen"] && ![settings.controls[@"start_screen"] state],"startup switch");
            SHOT("general");break;
        case 158:{
            NSSwitch *toggle=settings.controls[@"start_screen"];
            toggle.state=NSControlStateValueOn;
            [toggle sendAction:toggle.action to:toggle.target];break;
        }
        case 159:
            CHECK([preferences[@"start_screen"] boolValue] && [mode isEqual:@"write"],"restore start screen for next launch");
            fprintf(stderr,"TEST PASS\n");return;
        case 160:{
            CHECK(!galleryTheme(@"fullbleed://theme/../Dark.json") && !galleryTheme(@"fullbleed://theme/nord?x=1"),"unknown theme links");
            original=s.copy;
            NSAppleEventDescriptor *event=[NSAppleEventDescriptor appleEventWithEventClass:kInternetEventClass
                eventID:kAEGetURL targetDescriptor:[NSAppleEventDescriptor currentProcessDescriptor]
                returnID:kAutoGenerateReturnID transactionID:kAnyTransactionID];
            [event setParamDescriptor:[NSAppleEventDescriptor descriptorWithString:@"fullbleed://theme/tokyo-night"] forKeyword:keyDirectObject];
            NSError *err=nil;
            [event sendEventWithOptions:NSAppleEventSendNoReply timeout:2 error:&err];
            CHECK(!err,"send theme event");break;
        }
        case 161:
            CHECK(window.attachedSheet && themes().count==2,"confirm before import");
            SHOT("gallery-confirm");break;
        case 162:
            [window endSheet:window.attachedSheet returnCode:NSAlertFirstButtonReturn];break;
        case 163:{
            CHECK([appearance isEqual:@"Tokyo Night"] && [palette[@"editor"] isEqual:@"#1a1b26"],"apply theme");
            applyGalleryTheme(galleryTheme(@"fullbleed://theme/tokyo-night"));
            CHECK(themes().count==3,"repeat link");
            offerTheme(@"fullbleed://theme/nord");break;
        }
        case 164:
            CHECK(window.attachedSheet,"second theme");
            [window endSheet:window.attachedSheet returnCode:NSAlertSecondButtonReturn];break;
        case 165:
            CHECK([s isEqual:original] && [appearance isEqual:@"Tokyo Night"] && themes().count==3,"cancel leaves theme and document alone");
            SHOT("gallery-installed");break;
        case 166:
            testSettings(@"open");testSettings(@"Appearance");break;
        case 167:
            CHECK([settings.themeList.titleOfSelectedItem isEqual:@"Tokyo Night"],"theme library");
            SHOT("settings");step=199;break;
        case 200:
            NSApp.appearance=[NSAppearance appearanceNamed:NSAppearanceNameAqua];
            offerTheme(@"fullbleed://family/github?dark=nord");
            CHECK(!window.attachedSheet,"reject unknown family keys");
            offerTheme(@"fullbleed://family/github");break;
        case 201:
            CHECK(window.attachedSheet && themes().count==3,"confirm family before installing");
            SHOT("family-confirm");break;
        case 202:
            [window endSheet:window.attachedSheet returnCode:NSAlertSecondButtonReturn];break;
        case 203:
            CHECK(themes().count==3 && [appearance isEqual:@"Tokyo Night"],"cancel family");
            offerTheme(@"fullbleed://family/github");break;
        case 204:
            [window endSheet:window.attachedSheet returnCode:NSAlertFirstButtonReturn];break;
        case 205:
            CHECK(themes().count==5 && [appearance isEqual:@"System"] && [palette[@"name"] isEqual:@"GitHub Light"],"family applies light theme");
            CHECK([settings.pairPickers[0].title isEqual:@"GitHub Light"] && [settings.pairPickers[1].title isEqual:@"GitHub Dark"],"pair menus");
            SHOT("settings-family");break;
        case 206:
            NSApp.appearance=[NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];break;
        case 207:{
            CHECK([palette[@"name"] isEqual:@"GitHub Dark"],"family follows macOS dark");
            NSPopUpButton *picker=settings.pairPickers[1];
            [picker selectItemWithTitle:@"Dracula"];
            [picker sendAction:picker.action to:picker.target];break;
        }
        case 208:
            CHECK([palette[@"name"] isEqual:@"Dracula"] && [preferences[@"light_theme"] isEqual:@"GitHub Light"],"mix families");
            SHOT("settings-mixed");break;
        case 209:
            NSApp.appearance=[NSAppearance appearanceNamed:NSAppearanceNameAqua];break;
        case 210:
            CHECK([palette[@"name"] isEqual:@"GitHub Light"],"mixed pair follows macOS light");
            [settings.themeList selectItemWithTitle:@"Tokyo Night"];[settings choose:settings.themeList];break;
        case 211:
            NSApp.appearance=[NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];break;
        case 212:
            CHECK([appearance isEqual:@"Tokyo Night"] && [palette[@"name"] isEqual:@"Tokyo Night"],"fixed theme ignores macOS");
            [settings.themeList selectItemWithTitle:@"System"];[settings choose:settings.themeList];break;
        case 213:{
            CHECK([palette[@"name"] isEqual:@"Dracula"] && [s isEqual:original],"restore mixed pair and preserve document");
            NSArray *pair=@[galleryTheme(@"fullbleed://theme/github-light"),galleryTheme(@"fullbleed://theme/github-dark")];
            CHECK(installPalettes(pair).count==2 && themes().count==6,"repeat family reuses files");
            NSMutableDictionary *edited=[pair[0] mutableCopy];
            edited[@"ink"]=@"#010203";
            CHECK([installPalettes(@[edited]).firstObject isEqual:@"GitHub Light 2"],"preserve local namesake");
            CHECK([installPalettes(@[edited]).firstObject isEqual:@"GitHub Light 2"] && themes().count==7,"reuse suffixed install");
            useThemePair(@"Missing Light",@"Dracula");
            NSApp.appearance=[NSAppearance appearanceNamed:NSAppearanceNameAqua];break;
        }
        case 214:
            CHECK([palette[@"name"] isEqual:@"Light"] && [settings.pairPickers[1].title isEqual:@"Dracula"],"missing theme falls back independently");
            fprintf(stderr,"TEST PASS\n");return;
        case 170:
            CHECK(settings.window.visible && [settings.page isEqual:@"General"],"open General");
            SHOT("general");break;
        case 171:testSettings(@"Editor");break;
        case 172:
            CHECK(settings.controls[@"numbers"] && settings.controls[@"zoom"],"editor controls");
            SHOT("editor");break;
        case 173:testSettings(@"Panes");break;
        case 174:
            CHECK(settings.position.selectedSegment==1 && settings.separate.selectedSegment==0,"default split");
            SHOT("panes");break;
        case 175:
            settings.position.selectedSegment=2;[settings positionChanged:settings.position];break;
        case 176:
            CHECK(stacked && reverse && settings.position.selectedSegment==2,"preview above");
            settings.ratioSlider.integerValue=65;[settings resizePanes:settings.ratioSlider];break;
        case 177:
            CHECK(ratio==65 && settings.balance.enabled,"resize from settings");
            [settings.balance performClick:nil];break;
        case 178:
            CHECK(ratio==50 && !settings.balance.enabled,"balance from settings");
            testSettings(@"Shortcuts");break;
        case 179:SHOT("shortcuts");break;
        case 180:
            testSettings(@"checkBindings");testSettings(@"resetBindings");
            testSettings(@"Appearance");break;
        case 181:SHOT("settings");step=219;break;
        case 220:{
            ThemeBuilder *builder=settings.builder;
            CHECK(builder.fields.count==17 && builder.wells.count==17 && builder.checks.count==34,"builder palette controls and checks");
            NSTextField *field=builder.fields[@"accent"];
            field.stringValue=@"#xyz";
            [builder controlTextDidChange:[NSNotification notificationWithName:NSControlTextDidChangeNotification object:field]];
            CHECK(!builder.save.enabled,"reject invalid hex");
            field.stringValue=@"#5080ff";
            [builder controlTextDidChange:[NSNotification notificationWithName:NSControlTextDidChangeNotification object:field]];
            CHECK(builder.save.enabled && [hexColor([builder.wells[@"accent"] color]) isEqual:@"#5080ff"],"hex updates color well");
            [settings.nav.detail.documentView scrollPoint:NSMakePoint(0,1200)];
            break;
        }
        case 221:SHOT("settings-builder");break;
        case 222:
            [settings.builder.review performClick:nil];break;
        case 223:
            [settings.builder.popover close];step=181;break;
        case 182:
            testSettings(@"custom");break;
        case 183:
            CHECK([appearance isEqual:@"Test theme"] && [settings.themeList.titleOfSelectedItem isEqual:appearance],"save custom theme");
            SHOT("settings-custom");
            break;
        case 184:
            [settings.themeList selectItemWithTitle:[appearance isEqual:@"Test theme"] && [palette[@"dark"] boolValue]?@"Light":@"Dark"];
            [settings choose:settings.themeList];break;
        case 185:
            CHECK([settings.window.appearance.name isEqual:window.appearance.name],"settings tracks appearance");
            settings.nameField.stringValue=@"Theme draft";
            [settings.window makeFirstResponder:settings.nameField];
            [settings.window setContentSize:NSMakeSize(705,320)];
            break;
        case 186:{
            NSTableView *table=settings.nav.table;
            CHECK(table.numberOfRows==pages().count,"sidebar categories");
            for(NSInteger i=0;i<table.numberOfRows;i++){
                NSTableCellView *cell=[table viewAtColumn:0 row:i makeIfNecessary:YES];
                NSTextField *label=cell.textField;
                CHECK(label.superview==cell && [label.stringValue isEqual:pages()[i]],"category label missing");
                CHECK(NSMinX(label.frame)>NSMaxX(cell.imageView.frame) && NSMaxX(label.frame)<=NSWidth(cell.bounds)
                    && NSWidth(label.frame)>=label.fittingSize.width && NSHeight(label.frame)>0,"category label clipped");
            }
            CHECK([settings.nameField.stringValue isEqual:@"Theme draft"] && settings.nameField.currentEditor,"resize keeps theme draft and focus");
            NSScrollView *scroll=settings.nav.detail;
            CHECK(NSHeight(scroll.documentView.frame)>scroll.contentSize.height,"settings can scroll");
            [scroll.documentView scrollPoint:NSMakePoint(0,1000)];
            break;
        }
        case 187:
            CHECK(NSMinY(settings.nav.detail.contentView.bounds)>0,"scroll to bottom");
            CHECK(NSWidth(settings.nameField.frame)>100,"theme name fits compact layout");
            SHOT("settings-compact");break;
        case 188:
            settings.nav.search.stringValue=@"line numbers";
            [settings.nav filter];[settings.nav searchReturn:settings.nav.search];
            CHECK(settings.nav.matches.count==1 && [settings.page isEqual:@"Editor"],"find by setting");
            CHECK(NSMinY(settings.nav.detail.contentView.bounds)==0,"show new category at top");
            [settings.nav navigate:settings.nav.back];
            CHECK([settings.page isEqual:@"Appearance"] && settings.nav.matches.count==pages().count,"back clears filter");
            [settings.nav navigate:settings.nav.forward];
            CHECK([settings.page isEqual:@"Editor"],"forward");
            [settings.window setContentSize:NSMakeSize(970,620)];break;
        case 189:
            CHECK(NSWidth(settings.content.frame)>settingsWidth && NSWidth(settings.content.frame)<=740,"form grows with window");
            SHOT("settings-wide");break;
        case 190:
            fprintf(stderr,"TEST PASS\n");return;
        default:fprintf(stderr,"TEST PASS\n");return;
    }
    #undef SHOT
    #undef CHECK
    #undef ACT
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(step>=169?650:step>=84?1000:400)*NSEC_PER_MSEC),dispatch_get_main_queue(),^{smoke(step+1);});
}
