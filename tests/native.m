#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#include "controls.m"
static Key testHost;
static BOOL resizedBeforeShow;
static NSString *testContextChoice;
extern Key blood_ui_post_event(Key,Key,Key,int64_t,int64_t);
extern NSArray *fullbleed_local_themes(void);
extern NSDictionary *fullbleed_gallery_offer(NSString *,NSDictionary *,NSWindow *);
extern NSDictionary *fullbleed_gallery(void);
void fullbleed_begin_menu(NSMenu *menu){
    if(!testContextChoice)return;
    NSInteger index=[menu indexOfItemWithTitle:testContextChoice];
    testContextChoice=nil;
    if(index>=0)[menu performActionForItemAtIndex:index];
}
// Installed only in the disposable UI test process. Exercise AppKit layout
// without bringing Settings, pickers or detached panes onto a real display.
static void orderTestWindow(NSWindow *panel){
    panel.ignoresMouseEvents=YES;
    panel.excludedFromWindowsMenu=YES;
    panel.collectionBehavior=NSWindowCollectionBehaviorTransient|NSWindowCollectionBehaviorIgnoresCycle;
    NSRect desktop=NSZeroRect;
    for(NSScreen *screen in NSScreen.screens)desktop=NSUnionRect(desktop,screen.frame);
    if(NSIntersectsRect(desktop,panel.frame))
        [panel setFrameOrigin:NSMakePoint(NSMinX(desktop)-NSWidth(panel.frame)-4096,NSMinY(desktop)-4096)];
    if(NSIntersectsRect(desktop,panel.frame)){
        fprintf(stderr,"TEST FAIL could not isolate %s %s\n",panel.className.UTF8String,NSStringFromRect(panel.frame).UTF8String);
        _exit(1);
    }
    [panel orderWindow:NSWindowBelow relativeTo:0];
}
static void isolateTestWindows(void){
    // AppKit can pull a titled window back onto the desktop even after
    // setFrameOrigin:. Allow fully offscreen requests in the test process.
    Method constrain=class_getInstanceMethod(NSWindow.class,@selector(constrainFrameRect:toScreen:));
    NSRect (*original)(id,SEL,NSRect,NSScreen *)=(void *)method_getImplementation(constrain);
    method_setImplementation(constrain,imp_implementationWithBlock(^NSRect(NSWindow *panel,NSRect rect,NSScreen *screen){
        for(NSScreen *display in NSScreen.screens)
            if(NSIntersectsRect(display.frame,rect))return original(panel,@selector(constrainFrameRect:toScreen:),rect,screen);
        return rect;
    }));
    method_setImplementation(class_getInstanceMethod(NSWindow.class,@selector(makeKeyAndOrderFront:)),
        imp_implementationWithBlock(^(NSWindow *panel,id sender){orderTestWindow(panel);}));
    method_setImplementation(class_getInstanceMethod(NSWindow.class,@selector(orderFrontRegardless)),
        imp_implementationWithBlock(^(NSWindow *panel){orderTestWindow(panel);}));
}
static void testInactive(Key host){
    testHost=host;
    if(!getenv("FULLBLEED_VISUAL_QA"))isolateTestWindows();
    if(getenv("FULLBLEED_RESIZE_TEST"))
        [NSNotificationCenter.defaultCenter addObserverForName:NSWindowDidResizeNotification object:window queue:nil
            usingBlock:^(NSNotification *note){if(!sessionState[@"shown"])resizedBeforeShow=YES;}];
    if(NSApp.active){fprintf(stderr,"TEST FAIL offscreen app already active\n");_exit(1);}
    [NSNotificationCenter.defaultCenter addObserverForName:NSApplicationDidBecomeActiveNotification object:NSApp queue:nil
        usingBlock:^(NSNotification *note){
            fprintf(stderr,"TEST FAIL offscreen app activated\n");
            _exit(1);
        }];
}
extern NSString *syntaxRuns(NSString *,NSString *);
// Drive the same synchronous event route as the native delegate and Blood UI.
static void edit(NSRange r,NSString *text,NSRange selected){editorEvent(@"edit",r,text,selected);}
static void insertAt(NSRange r,NSString *text){edit(r,text,NSMakeRange(r.location+text.length,0));}
static void exitBlock(NSDictionary *card){editorEvent(@"exit",caret,card,caret);}
static void hit(NSDictionary *action){editorEvent(@"hit",caret,action,caret);}
extern NSRect fullbleed_badge_bounds(id,id);
extern NSDictionary *fullbleed_hit(id,double,double,double,bool);
static NSDictionary *previewAction(NSPoint pt){return fullbleed_hit(pageText,pt.x,pt.y,geometry.zoom,visual());}
static NSDictionary *linkAtLabel(NSString *label){
    NSUInteger pos=[pageText.string rangeOfString:label].location;
    if(pos==NSNotFound)return nil;
    NSUInteger glyph=[pageText.layoutManager glyphIndexForCharacterAtIndex:pos];
    NSRect box=[pageText.layoutManager boundingRectForGlyphRange:NSMakeRange(glyph,1) inTextContainer:pageText.textContainer];
    NSPoint origin=pageText.textContainerOrigin;
    return previewAction(NSMakePoint(origin.x+NSMidX(box),origin.y+NSMidY(box)));
}
static NSDictionary *galleryTheme(NSString *url){return [fullbleed_gallery_offer(url,fullbleed_gallery(),nil)[@"palettes"] firstObject];}
static void applyGalleryTheme(NSDictionary *entry){enqueue(@{@"op":@"installThemes",@"themes":@[entry]});}
static void testTheme(NSString *name){enqueue(@{@"op":@"theme",@"text":name,@"themes":fullbleed_local_themes(),@"dark":@(fullbleed_dark())});}
#include "scroll.m"
// Compare visible capital tops, including the clip view's scroll position.
static CGFloat firstCapitalTop(NativeText *text){
    NSLayoutManager *layout=text.layoutManager;
    NSFont *font=[text.textStorage attribute:NSFontAttributeName atIndex:0 effectiveRange:NULL];
    NSRect line=[layout lineFragmentRectForGlyphAtIndex:0 effectiveRange:NULL];
    return text.textContainerOrigin.y+NSMinY(line)+[layout locationForGlyphAtIndex:0].y
        -font.capHeight-NSMinY(text.visibleRect);
}
static void findType(NSString *text){
    for(NSUInteger i=0;i<text.length;i++)blood_ui_post_event(testHost,8,0,0,[text characterAtIndex:i]);
}
static void sidebarClick(int x,int y){
    blood_ui_post_event(testHost,4,0,x*16,y*16);
    blood_ui_post_event(testHost,5,0,x*16,y*16);
}
// Verify the actual backing image, including when restoring an offset
// without a user-initiated scroll event.
static BOOL viewportMatches(NSTextView *view){
    CGImageRef image=(__bridge CGImageRef)view.layer.contents;
    if(!image || CFGetTypeID(image)!=CGImageGetTypeID())return NO;
    CGFloat z=view.window.backingScaleFactor;
    CGRect visible=view.visibleRect, crop=view.layer.contentsRect;
    CGFloat w=CGImageGetWidth(image),h=CGImageGetHeight(image);
    return fabs(w-NSWidth(visible)*z)<2 && fabs(h-NSHeight(visible)*z)<2 &&
        fabs(crop.origin.x*w+NSMinX(visible)*z)<1 && fabs(crop.origin.y*h+NSMinY(visible)*z)<1;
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
// Actions cross the same Blood settings state machine as the real controls.
// Verify rendered state on a later turn, after the window has presented.
static void settingsInput(NSString *action,NSString *value,NSUInteger index,NSUInteger target){
    enqueue(@{@"op":@"settingsAction",@"text":action,@"path":value,@"line":@(index),@"column":@(target)});
}
static BOOL onSettingsPage(NSString *name){
    return settingsWindow.visible && settingsTestHost && [settingsSnapshot[@"page"] isEqual:name];
}
static void testSettings(NSString *op){
    if([op isEqual:@"open"])enqueue(@{@"op":@"settings"});
    else if([op isEqual:@"close"])enqueue(@{@"op":@"settingsClose"});
    else if([op isEqual:@"checkBindings"] || [op isEqual:@"resetBindings"])testBindings(op);
    else if([op isEqual:@"custom"]){
        settingsInput(@"appearance:name",@"Test theme",0,0);
        settingsInput(@"appearance:save",@"",0,0);
    } else if([@[@"numbers",@"code_numbers",@"slash",@"tabs",@"start_screen"] containsObject:op]){
        settingsInput(@"setting",op,![preferences[op] boolValue],0);
    } else settingsInput(@"select",op,0,0);
}
static BOOL clickProperty(NSString *part){
    NSUInteger index=[pageText.string rangeOfString:part].location;
    if(index==NSNotFound)return NO;
    NSLayoutManager *layout=pageText.layoutManager;
    NSRect box=[layout boundingRectForGlyphRange:NSMakeRange([layout glyphIndexForCharacterAtIndex:index],1) inTextContainer:pageText.textContainer];
    NSPoint origin=pageText.textContainerOrigin;
    NSPoint pt=[pageText convertPoint:NSMakePoint(origin.x+NSMidX(box),origin.y+NSMidY(box)) toView:nil];
    NSEvent *event=[NSEvent mouseEventWithType:NSEventTypeLeftMouseDown location:pt modifierFlags:0 timestamp:0 windowNumber:window.windowNumber context:nil eventNumber:1 clickCount:1 pressure:1];
    return fullbleed_pointer(pageText,event,false,false);
}
static void cellReturn(NSTextView *view){
    [view keyDown:[NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint modifierFlags:NSEventModifierFlagOption
        timestamp:0 windowNumber:window.windowNumber context:nil characters:@"\r" charactersIgnoringModifiers:@"\r" isARepeat:NO keyCode:36]];
}
static void languageKey(NSString *text,NSUInteger code){
    for(NSUInteger i=0;i<text.length;i++){
        NSString *key=[text substringWithRange:NSMakeRange(i,1)];
        NSEvent *typed=[NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint modifierFlags:0 timestamp:0 windowNumber:languagePanel.windowNumber context:nil characters:key charactersIgnoringModifiers:key isARepeat:NO keyCode:code];
        [NSApp postEvent:typed atStart:NO];
    }
}
#include "launch.m"

// Exercise the actual AppKit destinations with a private drag pasteboard.
@interface TestFileDrag : NSObject
@property NSPasteboard *draggingPasteboard;
@end
@implementation TestFileDrag
- (NSDragOperation)draggingSourceOperationMask {return NSDragOperationCopy;}
@end
static BOOL dropOn(id<NSDraggingDestination> target,NSArray<NSString *> *names){
    NSString *root=NSProcessInfo.processInfo.environment[@"FULLBLEED_ACK"];
    NSMutableArray *urls=[NSMutableArray array];
    for(NSString *name in names)[urls addObject:[NSURL fileURLWithPath:[root stringByAppendingPathComponent:name]]];
    TestFileDrag *drag=[TestFileDrag new];
    drag.draggingPasteboard=[NSPasteboard pasteboardWithUniqueName];
    id<NSDraggingInfo> info=(id)drag;
    BOOL accepted=[drag.draggingPasteboard writeObjects:urls] &&
        [target draggingEntered:info]==NSDragOperationCopy &&
        (![target respondsToSelector:@selector(draggingUpdated:)] || [target draggingUpdated:info]==NSDragOperationCopy) &&
        (![target respondsToSelector:@selector(prepareForDragOperation:)] || [target prepareForDragOperation:info]) &&
        [target performDragOperation:info];
    [drag.draggingPasteboard releaseGlobally];
    return accepted;
}

// Runs in an isolated offscreen process with a disposable file and preferences.
static void smoke(int step){
    if(!testing)return;
    if([sessionState[@"events"] count] || !pageReady || needsLayout || (captureAck && ![NSFileManager.defaultManager fileExistsAtPath:captureAck])){
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,75*NSEC_PER_MSEC),dispatch_get_main_queue(),^{smoke(step);});
        return;
    }
    if(getenv("FULLBLEED_FILM")){
        BOOL finished=getenv("FULLBLEED_FILM_AGENTS")?filmAgents(step):
            getenv("FULLBLEED_FILM_ACTIONS")?filmActions(step):
            getenv("FULLBLEED_FILM_CODE")?filmLanguages(step):launchDemo(step);
        if(!finished)dispatch_after(dispatch_time(DISPATCH_TIME_NOW,260*NSEC_PER_MSEC),dispatch_get_main_queue(),^{smoke(step+1);});
        return;
    }
    if(getenv("FULLBLEED_SCROLL")){scrollBenchmark();return;}
    #define CHECK(cond,msg) if(!(cond)){fprintf(stderr,"TEST FAIL %s at step %d\n",msg,step);return;}
    #define SHOT(name) fprintf(stderr,"TEST CAPTURE %s\n",name)
    #define ACT(action) enqueue(@{@"op":action})
    NSString *s=sourceText.string;
    if(getenv("FULLBLEED_GIF_TEST")){
        // Sample the actual viewport bitmap. Reading the attachment directly
        // could start playback even if TextKit never drew it.
        static int seen=0, stage=0, scrolling=0;
        if(scrolling){
            CGFloat end=NSHeight(pageText.bounds)-NSHeight(pageText.visibleRect);
            [pageText scrollPoint:NSMakePoint(0,end*scrolling/32)];
            scrolling=scrolling==32?0:scrolling+1;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW,35*NSEC_PER_MSEC),dispatch_get_main_queue(),^{smoke(step+1);});
            return;
        }
        if(step==0)ACT(@"read");
        else if(viewportMatches(pageText) && (stage!=2 || visual())){
            CGImageRef frame=(__bridge CGImageRef)pageText.layer.contents;
            NSBitmapImageRep *rep=[[NSBitmapImageRep alloc] initWithCGImage:frame];
            for(int i=1;i<8;i++){
                NSColor *sample=[[rep colorAtX:rep.pixelsWide/3 y:rep.pixelsHigh*i/8] colorUsingColorSpace:NSColorSpace.sRGBColorSpace];
                if(stage==1 && sample.greenComponent>.8 && sample.blueComponent<.35)
                    seen|=sample.redComponent>.7?1:2;
                if(stage!=1 && sample.greenComponent<.35){
                    if(sample.redComponent>.8)seen|=1;
                    if(sample.blueComponent>.8)seen|=2;
                }
            }
            if(seen==3){
                seen=0;
                if(stage==0)scrolling=1;
                if(stage==1){[pageText scrollRangeToVisible:NSMakeRange(0,1)];ACT(@"visual");}
                if(stage==2 && visual()){fprintf(stderr,"TEST PASS\n");return;}
                stage++;
            }
        }
        if(step>=150){fprintf(stderr,"TEST FAIL GIF playback stage %d, frames %d\n",stage,seen);return;}
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,90*NSEC_PER_MSEC),dispatch_get_main_queue(),^{smoke(step+1);});
        return;
    }
    if(getenv("FULLBLEED_LONG_SCROLL")){
        static NSRange sourceRange,previewRange;
        static NSUInteger insertion;
        switch(step){
            case 0:
                CHECK(s.length==1548000 && [pageText.string isEqual:s],"complete large document");
                CHECK(sessionState[@"chromeBase"] && sessionState[@"chromeOverlay"] && !sessionState[@"metal"],"Split starts with lightweight chrome");
                for(NSTextView *view in @[sourceText,pageText]){
                    [view scrollRangeToVisible:NSMakeRange(s.length-1,1)];
                    CHECK(NSMaxRange(visibleCharacters(view))==s.length,"last line reachable");
                    [view scrollRangeToVisible:NSMakeRange(0,1)];
                    CHECK(visibleCharacters(view).location==0,"first line reachable");
                }
                syncing=YES;
                insertion=[s rangeOfString:@"Paragraph 09000"].location;
                sourceText.selectedRange=NSMakeRange(insertion,9);
                [sourceText scrollRangeToVisible:sourceText.selectedRange];
                [pageText scrollRangeToVisible:[s rangeOfString:@"Paragraph 15000"]];
                syncing=NO;
                break;
            case 1:
                sourceRange=visibleCharacters(sourceText);
                previewRange=visibleCharacters(pageText);
                CHECK(NSLocationInRange(insertion,sourceRange),"source jump");
                CHECK(NSLocationInRange([s rangeOfString:@"Paragraph 15000"].location,previewRange),"preview jump");
                ACT(@"newTab");break;
            case 2:CHECK(!s.length,"blank tab");ACT(@"prevTab");break;
            case 3:
                CHECK(NSEqualRanges(sourceText.selectedRange,NSMakeRange(insertion,9)),"selection restored");
                // The second tab adds a tab strip and shortens the viewport.
                CHECK(visibleCharacters(sourceText).location==sourceRange.location,"source restored");
                CHECK(visibleCharacters(pageText).location==previewRange.location,"preview restored");
                ACT(@"visual");break;
            case 4:
                CHECK([mode isEqual:@"visual"],"enter visual");
                [pageText insertText:@"🩸" replacementRange:NSMakeRange(insertion,9)];
                break;
            case 5:
                CHECK([s containsString:@"🩸 09000"] && [s isEqual:pageText.string],"visual edit maps back to source");
                fprintf(stderr,"TEST PASS\n");return;
        }
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,400*NSEC_PER_MSEC),dispatch_get_main_queue(),^{smoke(step+1);});
        return;
    }
    NSTextField *statistics=sessionState[@"statistics"];
    static NSString *original;
    static NSSize size;
    static NSPasteboard *board;
    if(!step && getenv("FULLBLEED_PASTE_TEST")){
        // Isolate both our responder actions and AppKit's plain-text fallback.
        board=[NSPasteboard pasteboardWithUniqueName];
        method_setImplementation(class_getClassMethod(NSPasteboard.class,@selector(generalPasteboard)),
            imp_implementationWithBlock(^NSPasteboard *(id cls){return board;}));
        ACT(@"split");step=599;
    }
    else if(!step && getenv("FULLBLEED_DROP_TEST"))step=499;
    else if(!step && getenv("FULLBLEED_QUICK_TEST")){ACT(@"newTab");step=38;}
    else if(!step && getenv("FULLBLEED_CALLOUT_TEST")){ACT(@"newTab");step=61;}
    else if(!step && getenv("FULLBLEED_TABLE_TEST"))step=359;
    else if(!step && getenv("FULLBLEED_LINK_TEST")){ACT(@"read");step=719;}
    else if(!step && getenv("FULLBLEED_RTL_TEST")){ACT(@"split");step=699;}
    else if(!step && getenv("FULLBLEED_PROPERTIES_TEST")){ACT(@"visual");ACT(@"properties");step=378;}
    else if(!step && getenv("FULLBLEED_RENDER_TEST"))step=136;
    else if(!step && getenv("FULLBLEED_IMAGE_TEST"))step=239;
    else if(!step && getenv("FULLBLEED_SYNTAX_TEST"))step=123;
    else if(!step && getenv("FULLBLEED_SITE"))step=115;
    else if(!step && getenv("FULLBLEED_START_TEST"))step=149;
    else if(!step && getenv("FULLBLEED_GALLERY_TEST"))step=159;
    else if(!step && getenv("FULLBLEED_UPDATE_TEST")){
        NSMenu *appMenu=NSApp.mainMenu.itemArray.firstObject.submenu;
        NSInteger index=[appMenu indexOfItemWithTitle:@"Check for Updates…"];
        CHECK(index==1,"update item follows About");
        [appMenu performActionForItemAtIndex:index];
        step=193;
    }
    else if(!step && getenv("FULLBLEED_SETTINGS_TEST")){testSettings(@"open");step=169;}
    else if(!step && getenv("FULLBLEED_READING_TEST")){SHOT("before-search");step=105;}
    else if(!step && getenv("FULLBLEED_SIDEBAR_TEST"))step=94;
    else if(!step && getenv("FULLBLEED_RESIZE_TEST"))step=83;
    else switch(step){
        case 720:
            CHECK([linkAtLabel(@"Read plan")[@"kind"] isEqual:@"link"],"Preview link");
            hit(linkAtLabel(@"Missing"));break;
        case 721:hit(linkAtLabel(@"Folder"));break;
        case 722:hit(linkAtLabel(@"Other"));break;
        case 723:
            CHECK([s hasPrefix:@"[Read plan]"],"invalid destinations ignored");
            hit(linkAtLabel(@"Read plan"));break;
        case 724:
            CHECK([s hasPrefix:@"# Week"],"relative link opens file");
            CHECK(sourceText.selectedRange.location==[s rangeOfString:@"## Next steps"].location,"fragment reveals heading");
            CHECK(NSLocationInRange([pageText.string rangeOfString:@"Next steps"].location,visibleCharacters(pageText)),"Preview scrolled to heading");
            insertAt(NSMakeRange(s.length,0),@"\n## Draft\n");break;
        case 725:ACT(@"prevTab");break;
        case 726:
            CHECK([s hasPrefix:@"[Read plan]"],"source tab retained");
            ACT(@"visual");break;
        case 727:
            CHECK([linkAtLabel(@"Return to plan")[@"kind"] isEqual:@"link"],"Visual link");
            hit(linkAtLabel(@"Return to plan"));break;
        case 728:
            CHECK([s hasSuffix:@"## Draft\n"],"reuse dirty tab");
            CHECK(sourceText.selectedRange.location==[s rangeOfString:@"## Draft"].location,"jump to unsaved heading");
            fprintf(stderr,"TEST PASS\n");return;
        case 700:
            original=@"## مَرحبا\n\nهذا **FullBleed** 123 هنا.\n\nEnglish שלום\n\n- שלום עולם\n- [x] اكتمل\n- [ ] مشروع\n\n| الميزة | الحالة | Version | عدد |\n| --- | :--- | :---: | ---: |\n| تلقائي **HTML** | يسار | وسط | ימין |\n| עורך Markdown | בבדיקה | 0.5.0 | 42 |\n| Editing | Done | 0.5.0 | 23 |";
            insertAt(NSMakeRange(0,s.length),original);break;
        case 701:{
            for(NSTextView *view in @[sourceText,pageText]){
                for(NSString *word in @[@"مَرحبا",@"هذا",@"English",@"עולם",@"اكتمل",@"مشروع"]){
                    NSRange range=[view.string rangeOfString:word];
                    CHECK(range.location!=NSNotFound,"missing mixed-direction text");
                    NSParagraphStyle *style=[view.textStorage attribute:NSParagraphStyleAttributeName atIndex:range.location effectiveRange:nil];
                    CHECK((style.alignment==NSTextAlignmentRight)!=[word isEqual:@"English"],"paragraph alignment");
                }
            }
            for(NSTextView *view in @[sourceText,pageText]){
                NSLayoutManager *layout=view.layoutManager;
                [layout ensureLayoutForTextContainer:view.textContainer];
                CGFloat edge=CGFLOAT_MAX;
                for(NSString *word in @[@"Editing",@"Done",@"23"]){
                    NSRange at=[view.string rangeOfString:word options:NSBackwardsSearch];
                    CHECK(at.location!=NSNotFound,"missing Latin table entry");
                    NSRange glyphs=[layout glyphRangeForCharacterRange:at actualCharacterRange:NULL];
                    NSRect box=[layout boundingRectForGlyphRange:glyphs inTextContainer:view.textContainer];
                    CHECK(NSMaxX(box)<=edge && NSWidth(box)>0,"Latin row reversed the RTL table");
                    NSUInteger hit=[layout characterIndexForPoint:NSMakePoint(NSMidX(box),NSMidY(box)) inTextContainer:view.textContainer fractionOfDistanceBetweenInsertionPoints:NULL];
                    CHECK(NSLocationInRange(hit,at),"table click mapped to the wrong cell");
                    edge=NSMinX(box);
                }
            }
            CGFloat previousLeft=CGFLOAT_MAX;
            for(NSString *word in @[@"تلقائي",@"يسار",@"وسط",@"ימין"]){
                NSRange range=[pageText.string rangeOfString:word];
                CHECK(range.location!=NSNotFound,"missing table cell");
                NSParagraphStyle *style=[pageText.textStorage attribute:NSParagraphStyleAttributeName atIndex:range.location effectiveRange:nil];
                NSTextAlignment expected=[word isEqual:@"يسار"]?NSTextAlignmentLeft:[word isEqual:@"وسط"]?NSTextAlignmentCenter:NSTextAlignmentRight;
                CHECK(style.alignment==expected && style.textBlocks.count==1,"table direction preserves cell and explicit alignment");
                NSUInteger glyph=[pageText.layoutManager glyphIndexForCharacterAtIndex:range.location];
                NSRect line=[pageText.layoutManager lineFragmentRectForGlyphAtIndex:glyph effectiveRange:NULL];
                CHECK(NSMaxX(line)<=previousLeft && line.size.width>0,"mixed-script table columns overlap");
                previousLeft=NSMinX(line);
            }
            ACT(@"visual");break;
        }
        case 702:
            [pageText insertText:@"Editor" replacementRange:[pageText.string rangeOfString:@"FullBleed"]];break;
        case 703:
            CHECK([s isEqual:[original stringByReplacingOccurrencesOfString:@"FullBleed" withString:@"Editor"]],"RTL edit keeps Markdown");
            ACT(@"undo");break;
        case 704:
            CHECK([s isEqual:original],"RTL edit undo");
            fprintf(stderr,"TEST PASS\n");return;
        case 600:
            original=@"---\ntitle: note\n---\n\n# Clipboard\n\n🩸 Replace\n\n~~~txt\nliteral\n~~~\n\n| Notes |\n| --- |\n| cell |\n\nPicture";
            insertAt(NSMakeRange(0,s.length),original);break;
        case 601:
            [board clearContents];
            [board setString:@"plain" forType:NSPasteboardTypeString];
            [board setString:@"<b>Bold</b> &amp; <a href='https://example.org'>linked</a><script>no</script>" forType:NSPasteboardTypeHTML];
            sourceText.selectedRange=[s rangeOfString:@"Replace"];
            [sourceText paste:nil];break;
        case 602:
            CHECK([s containsString:@"🩸 **Bold** & [linked](https://example.org)\n"],"rich paste replaces selected source");
            ACT(@"undo");break;
        case 603:
            CHECK([s isEqual:original],"one-step undo");
            sourceText.selectedRange=[s rangeOfString:@"note"];
            [sourceText paste:nil];break;
        case 604:
            CHECK([s containsString:@"title: plain"],"literal YAML");
            sourceText.selectedRange=[s rangeOfString:@"literal"];
            [sourceText paste:nil];break;
        case 605:{
            CHECK([s containsString:@"~~~txt\nplain\n~~~"],"literal fenced code");
            NSMenuItem *item=[[NSMenuItem alloc] initWithTitle:@"Paste as Plain Text" action:@selector(pasteAsPlainText:) keyEquivalent:@"V"];
            CHECK([sourceText validateUserInterfaceItem:item],"Paste as Plain Text enabled");
            sourceText.selectedRange=[s rangeOfString:@"Replace"];
            [sourceText pasteAsPlainText:nil];break;
        }
        case 606:
            CHECK([s containsString:@"🩸 plain"],"force plain text");
            ACT(@"visual");break;
        case 607:
            // Pick a prose range, avoiding identical text inside the code block.
            pageText.selectedRange=NSMakeRange(NSMaxRange([pageText.string rangeOfString:@"🩸 "]),5);
            [pageText paste:nil];break;
        case 608:
            CHECK([s containsString:@"🩸 **Bold** & [linked](https://example.org)"],"visual rich paste");
            [board clearContents];
            [board setString:@"<strong>One</strong><br>Two | Three" forType:NSPasteboardTypeHTML];
            pageText.selectedRange=[pageText.string rangeOfString:@"cell"];
            [pageText paste:nil];break;
        case 609:{
            CHECK([s containsString:@"**One**<br>Two \\| Three"],"visual table stays intact");
            [board clearContents];
            NSData *png=[NSData dataWithContentsOfFile:[pathForImages.stringByDeletingLastPathComponent stringByAppendingPathComponent:@"local.png"]];
            CHECK([board setData:png forType:NSPasteboardTypePNG],"image board");
            NSMenuItem *item=[[NSMenuItem alloc] initWithTitle:@"Paste" action:@selector(paste:) keyEquivalent:@"v"];
            CHECK([pageText validateUserInterfaceItem:item],"image-only Paste enabled");
            pageText.selectedRange=[pageText.string rangeOfString:@"Picture"];
            [pageText paste:nil];break;
        }
        case 610:{
            CHECK([s containsString:@"![Pasted image](pasted-"] && [s hasSuffix:@".png)"],"visual image");
            NSUInteger last=pageText.string.length-1;
            while(last && ![pageText.textStorage attribute:NSAttachmentAttributeName atIndex:last effectiveRange:nil])last--;
            CHECK(last>0,"image rendered");
            [board clearContents];
            NSImage *image=[[NSImage alloc] initWithContentsOfFile:[pathForImages.stringByDeletingLastPathComponent stringByAppendingPathComponent:@"local.png"]];
            PicturePanel *panel=[PicturePanel new];
            NSScrollView *scroll=[NSScrollView new];
            scroll.documentView=[NSImageView imageViewWithImage:image];
            panel.contentView=scroll;
            CHECK([panel tryToPerform:@selector(copy:) with:nil],"zoom window routes copy");
            CHECK([[NSImage alloc] initWithData:[board dataForType:NSPasteboardTypePNG]],"copy zoomed PNG");
            [board clearContents];
            [board setData:image.TIFFRepresentation forType:NSPasteboardTypeTIFF];
            ACT(@"undo");ACT(@"split");break;
        }
        case 611:
            CHECK([s hasSuffix:@"Picture"],"undo image");
            sourceText.selectedRange=[s rangeOfString:@"Picture"];
            [sourceText paste:nil];break;
        case 612:
            CHECK([s hasSuffix:@".png)"],"TIFF converted to PNG");
            SHOT("clipboard");break;
        case 613:
            ACT(@"undo");break;
        case 614:
            CHECK([s hasSuffix:@"Picture"],"undo TIFF");
            ACT(@"redo");break;
        case 615:
            CHECK([s hasSuffix:@".png)"],"redo uses the saved image");
            [board clearContents];
            [board setString:@"fallback" forType:NSPasteboardTypeString];
            [board setString:@"<!--incomplete" forType:NSPasteboardTypeHTML];
            sourceText.selectedRange=[s rangeOfString:@"Clipboard"];
            [sourceText paste:nil];break;
        case 616:
            CHECK([s containsString:@"# fallback"],"broken HTML uses plain text");
            [board releaseGlobally];
            fprintf(stderr,"TEST PASS\n");return;
        case 500:{
            CHECK([mode isEqual:@"start"],"start screen before drop");
            id dest=window.delegate;
            CHECK(!dropOn(dest,@[@"Folder.md"]),"reject directory");
            CHECK(!dropOn(dest,@[@"Missing.md"]),"reject missing file");
            CHECK((!dropOn(dest,@[@"One.MD",@"local.png"])),"reject mixed selection");
            CHECK(![sessionState[@"events"] count],"no partial opens");
            CHECK(dropOn(dest,@[@"One.MD"]),"start screen accepts Markdown");
            CHECK([sessionState[@"events"] count]==1,"dropping a file should not move the window");
            break;
        }
        case 501:
            CHECK([s isEqual:@"# One\n"] && !sourceScroll.hidden,"first drop opens document");
            CHECK([sourceText.registeredDraggedTypes containsObject:NSPasteboardTypeFileURL],"source accepts files");
            CHECK(!dropOn(sourceText,@[@"local.png"]),"no path inserted for image");
            CHECK(dropOn(sourceText,@[@"Two 🩸.markdown"]),"source drop");
            break;
        case 502:
            CHECK([s isEqual:@"# Two\n"] && [pathForImages.lastPathComponent isEqual:@"Two 🩸.markdown"],"Unicode filename");
            ACT(@"read");break;
        case 503:
            CHECK([mode isEqual:@"read"] && !pageScroll.hidden,"preview mode");
            CHECK(dropOn(pageText,@[@"Three.mkd"]),"preview drop");
            break;
        case 504:
            CHECK([s isEqual:@"# Three\n"],"preview opened file");
            insertAt(NSMakeRange(s.length,0),@"Unsaved");ACT(@"visual");break;
        case 505:
            CHECK([mode isEqual:@"visual"] && [s hasSuffix:@"Unsaved"],"unsaved draft");
            CHECK((dropOn(pageText,@[@"One.MD",@"Two 🩸.markdown"])),"multiple files in visual editor");
            break;
        case 506:CHECK([s isEqual:@"# Two\n"],"second tab");ACT(@"prevTab");break;
        case 507:CHECK([s isEqual:@"# One\n"],"first tab");ACT(@"prevTab");break;
        case 508:{
            CHECK([s isEqual:@"# Three\nUnsaved"],"drop preserved unsaved draft");
            // A second Finder selection targets the existing editor. Exercise
            // the open-documents handler without activating the user's Space.
            sessionState[@"priorBehavior"]=@(window.collectionBehavior);
            NSString *root=NSProcessInfo.processInfo.environment[@"FULLBLEED_ACK"];
            NSAppleEventDescriptor *items=[NSAppleEventDescriptor listDescriptor];
            for(NSString *name in @[@"One.MD",@"Two 🩸.markdown"]){
                NSURL *url=[NSURL fileURLWithPath:[root stringByAppendingPathComponent:name]];
                [items insertDescriptor:[NSAppleEventDescriptor descriptorWithFileURL:url] atIndex:0];
            }
            fullbleed_open_documents(items);
            NSArray *events=sessionState[@"events"];
            CHECK(events.count==3 && [events[0][@"op"] isEqual:@"revealDocument"],"one reveal before Finder opens");
            step=619;break;
        }
        case 620:
            CHECK([s isEqual:@"# Two\n"],"Finder switched to the last selected document");
            CHECK(window.collectionBehavior==[sessionState[@"priorBehavior"] unsignedIntegerValue],"restore Space behavior");
            ACT(@"prevTab");break;
        case 621:ACT(@"prevTab");break;
        case 622:
            CHECK([s isEqual:@"# Three\nUnsaved"],"Finder preserved unsaved draft");
            fprintf(stderr,"TEST PASS\n");return;
        case 379:
            CHECK([s hasPrefix:@"---\ntitle: \"\"\n---\n\n"] && [pageText.string containsString:@"Done"] && sourceText.selectedRange.location==12,"create front matter in Visual");
            hit([pageText.textStorage attribute:@"FBAction" atIndex:[pageText.string rangeOfString:@"Done"].location effectiveRange:nil]);break;
        case 380:
            original=@"---\ntitle: \"Field Notes\" # keep this\npublished: true\nauthors:\n  - name: June\n    role: Editor\n  - name: Sky\n    role: Writer\nproject:\n  release: 0.2.0\n  tags: [macOS, Markdown]\n---\n\n# Field Notes\n\nA quiet morning by the lake.";
            insertAt(NSMakeRange(0,s.length),original);ACT(@"read");break;
        case 381:{
            NSString *page=pageText.string;
            CHECK([page containsString:@"Properties"] && [page containsString:@"June"] && [page containsString:@"Sky"] && [page containsString:@"Markdown"],"nested properties in Preview");
            CHECK(![page containsString:@"Edit YAML"] && ![page containsString:@"keep this"],"read only Preview");
            CHECK(![page containsString:@"\n1."] && ![page containsString:@"\n2."],"unnumbered property lists");
            SHOT("properties-preview");break;
        }
        case 382:{
            NSString *page=pageText.string;
            hit([pageText.textStorage attribute:@"FBAction" atIndex:[page rangeOfString:@"Properties"].location effectiveRange:nil]);break;
        }
        case 383:
            CHECK(![pageText.string containsString:@"June"] && [pageText.string containsString:@"morning"] && [s isEqual:original],"collapse properties");
            ACT(@"visual");break;
        case 384:{
            NSRange editLink=[pageText.string rangeOfString:@"Edit YAML"];
            CHECK(editLink.location!=NSNotFound,"visual metadata editor available");
            CHECK(clickProperty(@"Edit YAML"),"Edit YAML button handles click");break;
        }
        case 385:{
            CHECK([pageText.string containsString:@"# keep this"] && [pageText.string containsString:@"Done"],"edit inline");
            CHECK(sourceText.selectedRange.location==4 && pageText.selectedRange.location==[pageText.string rangeOfString:@"title:"].location,"focus YAML after opening fence");
            CHECK(!clickProperty(@"June"),"editable YAML passes clicks to TextKit");
            NSUInteger june=[pageText.string rangeOfString:@"June"].location;
            pageText.selectedRange=NSMakeRange(june+2,0);
            CHECK(pageText.selectedRange.location==june+2 && sourceText.selectedRange.location==[s rangeOfString:@"June"].location+2,"YAML caret stays at clicked character");
            SHOT("properties-edit");
            [pageText insertText:@"River 🩸" replacementRange:[pageText.string rangeOfString:@"June"]];break;
        }
        case 386:{
            CHECK([s isEqual:[original stringByReplacingOccurrencesOfString:@"June" withString:@"River 🩸"]],"only changed property updated");
            hit([pageText.textStorage attribute:@"FBAction" atIndex:[pageText.string rangeOfString:@"Done"].location effectiveRange:nil]);break;
        }
        case 387:{
            CHECK([pageText.string containsString:@"River 🩸"] && ![pageText.string containsString:@"keep this"],"refresh property tree");
            pageText.selectedRange=NSMakeRange([pageText.string rangeOfString:@"morning"].location+2,0);
            NSRange writing=pageText.selectedRange,raw=sourceText.selectedRange;
            CHECK(clickProperty(@"River") && clickProperty(@"authors") && clickProperty(@"Sky"),"summary consumes clicks on keys and values");
            CHECK(NSEqualRanges(writing,pageText.selectedRange) && NSEqualRanges(raw,sourceText.selectedRange),"summary leaves writing cursor in place");
            CHECK([pageText.textStorage attribute:@"FBReadOnly" atIndex:[pageText.string rangeOfString:@"Sky"].location effectiveRange:nil] && !clickProperty(@"morning"),"only the summary is read-only");
            SHOT("properties-visual");
            ACT(@"undo");break;
        }
        case 388:
            CHECK([s isEqual:original],"undo front matter edit");
            [pageText insertText:@"dawn" replacementRange:[pageText.string rangeOfString:@"morning"]];break;
        case 389:
            CHECK([s isEqual:[original stringByReplacingOccurrencesOfString:@"morning" withString:@"dawn"]],"body mapping after YAML");
            ACT(@"properties");break;
        case 390:
            CHECK([pageText.string containsString:@"Done"] && sourceText.selectedRange.location==4 && [s containsString:@"dawn"],"reopen existing properties");
            [pageText insertText:@"# New" replacementRange:NSMakeRange(0,pageText.string.length)];break;
        case 391:
            CHECK([s isEqual:@"# New"],"replace entire document with properties");
            ACT(@"undo");break;
        case 392:
            CHECK([s isEqual:[original stringByReplacingOccurrencesOfString:@"morning" withString:@"dawn"]],"undo replacement restores properties");
            insertAt(NSMakeRange(0,s.length),@"# Notes 🩸\n\n");ACT(@"write");break;
        case 393:
            [sourceText insertText:@"/" replacementRange:NSMakeRange(s.length,0)];break;
        case 394:
            [sourceText insertText:@"frontmatter" replacementRange:sourceText.selectedRange];break;
        case 395:
            CHECK([json(data(quick))[@"first"] isEqual:@"properties"],"frontmatter alias");
            fullbleed_slash_event(false,36,0,0);break;
        case 396:
            CHECK([s isEqual:@"---\ntitle: \"\"\n---\n\n# Notes 🩸\n\n"] && sourceText.selectedRange.location==12,"Source creates YAML at the top");
            ACT(@"undo");break;
        case 397:
            CHECK([s isEqual:@"# Notes 🩸\n\n/frontmatter"],"one undo restores command and body");
            insertAt(NSMakeRange(0,s.length),@"");ACT(@"visual");break;
        case 398:
            [pageText insertText:@"/" replacementRange:pageText.selectedRange];break;
        case 399:
            [pageText insertText:@"properties" replacementRange:pageText.selectedRange];step=419;break;
        case 420:
            CHECK([json(data(quick))[@"first"] isEqual:@"properties"],"properties in Visual");
            SHOT("properties-menu");break;
        case 421:fullbleed_slash_event(false,36,0,0);break;
        case 422:
            CHECK([s isEqual:@"---\ntitle: \"\"\n---\n\n"] && [pageText.string containsString:@"Done"],"Visual creates inline editor");
            [pageText insertText:@"First draft" replacementRange:pageText.selectedRange];break;
        case 423:
            CHECK([s containsString:@"title: \"First draft\""],"type into title directly");
            hit([pageText.textStorage attribute:@"FBAction" atIndex:[pageText.string rangeOfString:@"Done"].location effectiveRange:nil]);break;
        case 424:
            original=s.copy;
            [pageText insertText:@"/" replacementRange:NSMakeRange(pageText.string.length,0)];break;
        case 425:
            [pageText insertText:@"frontmatter" replacementRange:pageText.selectedRange];break;
        case 426:fullbleed_slash_event(false,36,0,0);break;
        case 427:
            CHECK([s isEqual:original] && [pageText.string containsString:@"Done"] && sourceText.selectedRange.location==4,"existing properties reopen without duplication");
            fprintf(stderr,"TEST PASS\n");return;
        case 360:
            original=@"Before 🩸\n\n|Item|Cost|\n|---|---:|\n|Tea|12|\n\nAfter";
            insertAt(NSMakeRange(0,s.length),original);ACT(@"split");break;
        case 361:
            CHECK(![preferences[@"align_tables"] boolValue],"auto alignment is opt in");
            sourceText.selectedRange=NSMakeRange([s rangeOfString:@"Tea"].location+1,0);
            cellReturn(sourceText);break;
        case 362:{
            CHECK([s containsString:@"|T<br>ea|12|"] && sourceText.selectedRange.location==[s rangeOfString:@"ea|"].location,"source cell break and caret");
            NSUInteger a=[pageText.string rangeOfString:@"T\u2028ea"].location;
            CHECK(a!=NSNotFound,"soft line break");
            NSParagraphStyle *before=[pageText.textStorage attribute:NSParagraphStyleAttributeName atIndex:a effectiveRange:nil];
            NSParagraphStyle *after=[pageText.textStorage attribute:NSParagraphStyleAttributeName atIndex:a+2 effectiveRange:nil];
            CHECK(before.textBlocks.count==1 && before.textBlocks.firstObject==after.textBlocks.firstObject,"one native table cell");
            ACT(@"undo");break;
        }
        case 363:
            CHECK([s isEqual:original],"undo break");
            sourceText.selectedRange=[s rangeOfString:@"Tea"];ACT(@"formatTable");break;
        case 364:
            CHECK([s containsString:@"| Tea  | 12   |"] && NSEqualRanges(sourceText.selectedRange,[s rangeOfString:@"Tea"]),"align source and retain selection");
            ACT(@"undo");ACT(@"visual");break;
        case 365:
            CHECK([s isEqual:original] && visual(),"undo alignment");
            pageText.selectedRange=NSMakeRange(NSMaxRange([pageText.string rangeOfString:@"Cost"]),0);
            cellReturn(pageText);break;
        case 366:
            CHECK([s containsString:@"|Item|Cost<br>|"],"visual last header cell");
            [pageText insertText:@"USD" replacementRange:pageText.selectedRange];break;
        case 367:
            CHECK([s containsString:@"|Item|Cost<br>USD|"],"visual typing after break");
            ACT(@"formatTable");break;
        case 368:
            CHECK([s containsString:@"| Item | Cost<br>USD |"],"visual format command");
            testSettings(@"open");break;
        case 369:settingsInput(@"setting",@"align_tables",1,0);break;
        case 370:
            CHECK([preferences[@"align_tables"] boolValue],"enable automatic alignment");
            testSettings(@"close");ACT(@"write");break;
        case 371:
            sourceText.selectedRange=[s rangeOfString:@"Tea"];
            [sourceText insertText:@"Peppermint" replacementRange:sourceText.selectedRange];break;
        case 372:
            CHECK([s containsString:@"| Item |"],"no alignment during typing");
            sourceText.selectedRange=[s rangeOfString:@"Cost"];break;
        case 373:
            CHECK([s containsString:@"| Item |"],"no alignment within table");
            sourceText.selectedRange=[s rangeOfString:@"After"];break;
        case 374:
            CHECK([s containsString:@"| Item       |"] && NSEqualRanges(sourceText.selectedRange,[s rangeOfString:@"After"]),"align on exit and retain next selection");
            ACT(@"undo");break;
        case 375:
            CHECK([s containsString:@"| Item |"] && [s containsString:@"Peppermint"],"undo automatic alignment independently");
            ACT(@"visual");break;
        case 376:
            pageText.selectedRange=[pageText.string rangeOfString:@"Peppermint"];
            [pageText insertText:@"Coffee" replacementRange:pageText.selectedRange];break;
        case 377:
            CHECK([s containsString:@"| Item |"] && [s containsString:@"Coffee"],"visual stays put while editing");
            pageText.selectedRange=[pageText.string rangeOfString:@"Before"];break;
        case 378:
            CHECK([s containsString:@"| Item   |"] && NSEqualRanges(sourceText.selectedRange,[s rangeOfString:@"Before"]),"visual exit upwards");
            original=@"# Field notes\n\n| Trail |Length| Guide | Status |\n|---|---:|---|:---:|\n|Cedar Loop| 3 km| June |Open|\n| Ponderosa Ridge|12 km| Sky|Open |\n|Mirror Lake | 8 km|River| Closed|\n\n## Trail conditions\n\nPack water and check the forecast before setting out.";
            insertAt(NSMakeRange(0,s.length),original);ACT(@"split");step=399;break;
        case 400:sourceText.selectedRange=NSMakeRange([s rangeOfString:@"June"].location,0);break;
        case 401:SHOT("trail-before");break;
        case 402:ACT(@"formatTable");break;
        case 403:
            CHECK([s containsString:@"| Cedar Loop      |"],"longest row determines width");
            SHOT("trail-after");break;
        case 404:
            sourceText.selectedRange=NSMakeRange(NSMaxRange([s rangeOfString:@"June"]),0);
            cellReturn(sourceText);break;
        case 405:[sourceText insertText:@"Alex" replacementRange:sourceText.selectedRange];break;
        case 406:
            CHECK([s containsString:@"June<br>Alex"] && [pageText.string containsString:@"June\u2028Alex"],"two guides within one cell");
            sourceText.selectedRange=[s rangeOfString:@"Trail conditions"];break;
        case 407:
            CHECK([s containsString:@"| Guide        |"],"align the expanded cell on exit");
            SHOT("trail-break");break;
        case 408:
            fprintf(stderr,"TEST PASS\n");return;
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
            CHECK(viewportMatches(sourceText) && viewportMatches(pageText),"each pane backs only the viewport");
            break;
        }
        case 1:
            [sourceText insertText:@"x" replacementRange:NSMakeRange(0,0)];
            break;
        case 2:
            CHECK([s hasPrefix:@"x#"],"typing");
            CHECK(window.documentEdited && sessionState[@"modified"] && ![sessionState[@"modified"] isHidden],"first edit marks the document");
            CHECK([statistics.stringValue containsString:@"Ln 1, Col 2"],"typing updates the status bar");
            sourceText.selectedRange=NSMakeRange(4,0);
            step=429;break;
        case 430:
            CHECK([statistics.stringValue containsString:@"Ln 1, Col 5"],"caret updates without document changes");
            step=2;
            ACT(@"undo");break;
        case 3:
            CHECK([s isEqual:original],"undo");
            CHECK(!window.documentEdited && [sessionState[@"modified"] isHidden],"undo clears modified indicators");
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
            CHECK(pageScroll.frame.size.height+sourceScroll.frame.size.height==geometry.slot.size.height,"stacked split");
            ACT(@"detachWrite");break;
        case 16:
            CHECK(sourceScroll.window==floating && pageScroll.window==window,"detach");
            ACT(@"dock");break;
        case 17: ACT(@"horizontal");break;
        case 18:
            sourceText.selectedRange=NSMakeRange(2,4);
            syncing=YES; // Seed independent clip positions even when scroll sync is enabled.
            [sourceScroll.contentView scrollToPoint:NSMakePoint(0,110)];
            [pageScroll.contentView scrollToPoint:NSMakePoint(0,64)];
            syncing=NO;
            ACT(@"newTab");break;
        case 19:{
            CHECK(!s.length && [mode isEqual:@"write"],"new tab starts in editor");ACT(@"bold");break;
        }
        case 20: CHECK([s isEqual:@"**bold**"],"new tab format");ACT(@"prevTab");break;
        case 21:{
            CHECK([s isEqual:original] && [mode isEqual:@"split"],"restore split tab");
            CHECK(fabs(sourceScroll.contentView.bounds.origin.y-110)<3,"restore tab offset");
            CHECK(NSEqualRanges(sourceText.selectedRange,NSMakeRange(2,4)),"restore tab selection");
            CHECK(fabs(pageScroll.contentView.bounds.origin.y-64)<3,"restore independent preview offset");
            CHECK(viewportMatches(sourceText) && viewportMatches(pageText),"restore both backing images at the new offsets");
            chooseLanguage([s rangeOfString:@"```blood"].location);
            step=259;break;
        }
        case 260:
            CHECK(picker[@"anchor"]==pageText && [languageSnapshot[@"focused"] boolValue],"language panel focus");
            languageKey(@"ruby",0);break;
        case 261:
            CHECK([languageSnapshot[@"query"] isEqual:@"ruby"] && [languageSnapshot[@"choice"] isEqual:@"Ruby"],"actual search typing");
            languageKey(@"\r",36);step=21;break;
        case 22:{
            CHECK([s containsString:@"```ruby"],"language choice");
            NSUInteger pos=[s rangeOfString:@"- [ ] Check"].location;
            hit([pageText.textStorage attribute:@"FBAction" atIndex:fullbleed_preview_range(NSMakeRange(pos,0)).location effectiveRange:nil]);break;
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
            CHECK(sourceText.textContainerInset.width==20*geometry.zoom && [preferences[@"code_numbers"] boolValue],"hide source numbers independently");
            testSettings(@"code_numbers");break;
        }
        case 38:{
            NSUInteger i=[pageText.cards.firstObject[@"body"] rangeValue].location;
            NSParagraphStyle *style=[pageText.textStorage attribute:NSParagraphStyleAttributeName atIndex:i effectiveRange:nil];
            CHECK(style.headIndent==12*geometry.zoom && ![preferences[@"code_numbers"] boolValue],"code gutter collapses");
            testSettings(@"close");SHOT("visual-no-numbers");break;
        }
        case 39: CHECK([preferences[@"slash"] boolValue],"slash enabled by default");testSettings(@"open");testSettings(@"Editor");testSettings(@"slash");break;
        case 40: CHECK(![preferences[@"slash"] boolValue],"slash setting disables menu");testSettings(@"slash");testSettings(@"close");ACT(@"write");break;
        case 41:
            CHECK([preferences[@"slash"] boolValue],"setting");
            sourceText.selectedRange=NSMakeRange(s.length,0);
            [sourceText insertText:@"/" replacementRange:sourceText.selectedRange];break;
        case 42: CHECK([json(data(quick))[@"count"] unsignedIntegerValue]>10,"source slash menu");SHOT("slash");break;
        case 43: [sourceText insertText:@"table" replacementRange:sourceText.selectedRange];break;
        case 44:{
            CHECK([json(data(quick))[@"first"] isEqual:@"table"],"table search");
            fullbleed_slash_event(false,36,0,0);
            CHECK([json(data(quick))[@"popup"][@"cols"] integerValue]==3 && [json(data(quick))[@"popup"][@"rows"] integerValue]==3,"inline grid");
            quickKey([NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint modifierFlags:0 timestamp:0 windowNumber:window.windowNumber context:nil characters:@"" charactersIgnoringModifiers:@"" isARepeat:NO keyCode:124]);
            SHOT("inline-grid");break;
        }
        case 45:{
            NSDictionary *popup=json(data(quick))[@"popup"];
            sidebarClick([popup[@"x"] intValue]+85,[popup[@"y"] intValue]+84);step=252;break;
        }
        case 253:CHECK([sourceText.string containsString:@"| Column 4 |"],"table pointer selection");ACT(@"visual");step=45;break;
        case 46:insertAt(NSMakeRange(s.length,0),@"\n\n");break;
        case 47:[pageText insertText:@"/" replacementRange:pageText.selectedRange];break;
        case 48:CHECK(quick!=nil,"visual slash menu");[pageText insertText:@"note" replacementRange:pageText.selectedRange];break;
        case 49:CHECK([json(data(quick))[@"first"] isEqual:@"callout:NOTE"],"note search");fullbleed_slash_event(false,36,0,0);break;
        case 50:CHECK([s hasSuffix:@"> [!NOTE]\n> "],"note inserted");ACT(@"split");break;
        case 51:{
            int x=NSMaxX(sourceScroll.frame),y=NSHeight(window.contentView.bounds)-NSMaxY(geometry.slot)+44;
            int target=NSMinX(geometry.slot)+NSWidth(geometry.slot)*.6;
            blood_ui_post_event(testHost,4,0,x*16,y*16);
            blood_ui_post_event(testHost,3,0,target*16,y*16);
            blood_ui_post_event(testHost,5,0,target*16,y*16);
            step=263;break;
        }
        case 264:{
            CHECK(geometry.ratio==60 && [preferences[@"ratio"] intValue]==60,"drag split divider");
            int x=NSMaxX(sourceScroll.frame),y=NSHeight(window.contentView.bounds)-NSMaxY(geometry.slot)+44;
            sidebarClick(x,y);sidebarClick(x,y);break;
        }
        case 265:{
            CHECK(geometry.ratio==50 && [preferences[@"ratio"] intValue]==50,"double click to balance");
            testContextChoice=@"Preview on Left";
            sidebarClick(NSMidX(geometry.slot),NSHeight(window.contentView.bounds)-NSMidY(geometry.slot));break;
        }
        case 266:{
            CHECK(geometry.reverse && !geometry.stacked && !testContextChoice,"choose preview position from grip");
            testContextChoice=@"Preview on Right";
            sidebarClick(NSMidX(geometry.slot),NSHeight(window.contentView.bounds)-NSMidY(geometry.slot));break;
        }
        case 267:{
            CHECK(!geometry.reverse && !geometry.stacked && !testContextChoice,"restore preview position from grip");
            step=51;
            int x=NSMidX(geometry.slot),y=NSHeight(window.contentView.bounds)-NSMidY(geometry.slot);
            blood_ui_post_event(testHost,4,0,x*16,y*16);
            blood_ui_post_event(testHost,3,0,x*16,(NSHeight(window.contentView.bounds)-NSMinY(geometry.slot)-8)*16);
            SHOT("drag");break;
        }
        case 52:{
            blood_ui_post_event(testHost,5,0,NSMidX(geometry.slot)*16,(NSHeight(window.contentView.bounds)-NSMinY(geometry.slot)-8)*16);
            break;
        }
        case 53:CHECK(geometry.stacked && !geometry.reverse && NSMaxY(pageScroll.frame)==NSMinY(sourceScroll.frame),"drag preview below");testSettings(@"open");testSettings(@"Panes");break;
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
            CHECK([previewAction(pt)[@"kind"] isEqual:@"link"],"link hotspot");
            pt.x+=280;CHECK(!previewAction(pt),"empty space is text");
            SHOT("native-quotes");break;
        }
        case 58:ACT(@"detachRead");break;
        case 59:{
            NSDictionary *card=pageText.cards.lastObject;
            NSRect badge=fullbleed_badge_bounds(pageText,card);
            NSPoint p=NSMakePoint(NSMidX(badge),NSMidY(badge));
            CHECK([previewAction(p)[@"kind"] isEqual:@"picker"],"badge hotspot");
            chooseLanguage([card[@"fence"] unsignedIntegerValue]);
            step=270;break;
        }
        case 271:{
            NSDictionary *card=pageText.cards.lastObject;
            NSRect badge=fullbleed_badge_bounds(pageText,card);
            CHECK(picker[@"anchor"]==pageText && languagePanel.parentWindow==floating,"picker follows detached preview");
            NSRect a=[floating convertRectToScreen:[pageText convertRect:badge toView:nil]];
            CHECK(fabs(NSMinX(languagePanel.frame)-NSMinX(a))<1 && !NSIntersectsRect(a,languagePanel.frame),"picker anchors to button");
            extern NSRect fullbleed_picker_bounds(NSRect,NSRect);
            NSRect lower=fullbleed_picker_bounds(NSMakeRect(210,30,75,26),NSMakeRect(0,0,900,600));
            CHECK(NSMinY(lower)>56 && NSMaxY(lower)<=600,"flip near bottom");
            fprintf(stderr,"PICKER %ld\n",(long)languagePanel.windowNumber);
            SHOT("native-picker");step=59;break;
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
            CHECK(visualDraft[0]==10 && sourceText.selectedRange.location==13,"caret after opening ticks");
            CHECK(pageText.cards.count==2 && [pageText.string containsString:@"YAML"],"separate YAML block");
            [pageText insertText:@"php" replacementRange:pageText.selectedRange];break;
        case 71:
            CHECK([s containsString:@"```php\n\n```"] && [pageText.string containsString:@"```php"],"type language");
            SHOT("native-fence-entry");break;
        case 72:[pageText insertNewline:nil];break;
        case 73:{
            NSRange code=[pageText.cards.firstObject[@"source"] rangeValue];
            CHECK(visualDraft[0]==NSNotFound && code.length==0 && sourceText.selectedRange.location==code.location,"Return enters existing blank line");
            CHECK([pageText.string containsString:@"PHP"],"PHP capitalization");
            NSDictionary *names=artwork[@"languages"][@"titles"];
            CHECK([names[@"tsx"] isEqual:@"TSX"] && [names[@"yml"] isEqual:@"YAML"] && [names[@"graphql"] isEqual:@"GraphQL"],"catalog names");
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
        case 84:
            if(getenv("FULLBLEED_RESIZE_TEST")){
                CHECK(resizedBeforeShow && window.frame.size.width==1260 && window.frame.size.height==772,"launch fits 773pt screen plus AppKit adjustment");
                CHECK(NSMaxY(sourceScroll.frame)<=772 && NSMaxY(pageScroll.frame)<=772,"panes respect adjusted bounds");
            }
            ACT(@"split");break;
        case 85:[window setContentSize:NSMakeSize(2560,1325)];break;
        case 86:case 88:{
            if(getenv("FULLBLEED_RESIZE_TEST")){
                CGFloat source=firstCapitalTop(sourceText),preview=firstCapitalTop(pageText);
                fprintf(stderr,"TEST first line Source %.2f Preview %.2f\n",source,preview);
                CHECK(sourceScroll.contentView.bounds.origin.y==0 && pageScroll.contentView.bounds.origin.y==0,"split stays at top");
                CHECK(fabs(source-preview)<=1,"matching split top margins");
            }
            CHECK(!statistics.hidden && NSMaxX(statistics.frame)==NSWidth(window.contentView.bounds)-88,"statistics follow window width");
            if(step==86){SHOT("toolbar-wide");}else{SHOT("toolbar-small");}
            break;
        }
        case 87:[window setContentSize:NSMakeSize(840,640)];break;
        case 89:
            CHECK(geometry.bottom==42,"bottom controls");
            sidebarClick(42,619);break;
        case 90:
            CHECK(sourceScroll.hidden!=pageScroll.hidden,"Edit shows one editor");
            if(!getenv("FULLBLEED_RESIZE_TEST")){ACT(@"write");step=349;break;}
            CHECK([mode isEqual:@"write"],"default Source editor");
            sidebarClick(295,619);break;
        case 350:{
            NSString *item=@"  * first 🩸";
            edit(NSMakeRange(0,s.length),item,NSMakeRange(item.length,0));break;
        }
        case 351:
            CHECK([mode isEqual:@"write"],"source list test mode");
            [sourceText insertNewline:nil];break;
        case 352:
            CHECK([s isEqual:@"  * first 🩸\n  * "] && sourceText.selectedRange.location==s.length,"source continues bullet");
            [sourceText insertNewline:nil];break;
        case 353:
            CHECK([s isEqual:@"  * first 🩸\n"],"source exits empty list");
            ACT(@"undo");break;
        case 354:
            CHECK([s isEqual:@"  * first 🩸\n  * "],"undo list exit");
            ACT(@"split");break;
        case 355:{
            NSString *item=@"- [x] done";
            edit(NSMakeRange(0,s.length),item,NSMakeRange(item.length,0));break;
        }
        case 356:
            CHECK([mode isEqual:@"split"],"split list test mode");
            [sourceText insertNewline:nil];break;
        case 357:{
            CHECK([s isEqual:@"- [x] done\n- [ ] "],"split resets task");
            NSString *code=@"```md\n* literal\n```";
            edit(NSMakeRange(0,s.length),code,NSMakeRange([code rangeOfString:@"literal"].location+7,0));break;
        }
        case 358:[sourceText insertNewline:nil];break;
        case 359:
            CHECK([s isEqual:@"```md\n* literal\n\n```"],"no continuation inside code");
            fprintf(stderr,"TEST PASS\n");return;
        case 91:{
            CHECK(visual() && pageScroll.frame.size.width==840,"flip to Visual editor");
            [window makeFirstResponder:pageText];
            CHECK(window.firstResponder==pageText,"Visual editor focused");
            NSPoint bar=[pageText convertPoint:NSMakePoint(NSMidX(pageText.visibleRect),NSMinY(pageText.visibleRect)-10) toView:nil];
            NSEvent *outside=[NSEvent mouseEventWithType:NSEventTypeMouseMoved location:bar modifierFlags:0 timestamp:0 windowNumber:window.windowNumber context:nil eventNumber:1 clickCount:0 pressure:0];
            NSCursor *before=NSCursor.currentCursor;
            [NSCursor.arrowCursor set];
            [pageText mouseMoved:outside];
            CHECK(NSCursor.currentCursor==NSCursor.arrowCursor,"focused editor leaves toolbar arrow alone");
            [NSCursor.pointingHandCursor set];
            [pageText cursorUpdate:outside];
            CHECK(NSCursor.currentCursor==NSCursor.pointingHandCursor,"focused editor leaves control cursor alone");
            [before set];
            SHOT("toolbar-visual");
            break;
        }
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
            ACT(@"detachWrite");step=509;break;
        case 510:
            CHECK(floating && sourceScroll.window==floating && pageScroll.window==window,"editor popped out");
            CHECK(NSHeight(floating.frame)==520 && NSEqualRects(sourceScroll.frame,floating.contentView.bounds),"editor fits adjusted pop-out");
            [floating setContentSize:NSMakeSize(540,470)];break;
        case 511:
            CHECK(NSHeight(sourceScroll.frame)==470,"editor follows live resize");
            ACT(@"dock");break;
        case 512:
            CHECK(!floating && sourceScroll.window==window,"editor docks");
            ACT(@"detachRead");break;
        case 513:
            CHECK(floating && pageScroll.window==floating && sourceScroll.window==window,"preview popped out");
            CHECK(NSHeight(floating.frame)==520 && NSEqualRects(pageScroll.frame,floating.contentView.bounds),"preview fits adjusted pop-out");
            ACT(@"dock");break;
        case 514:
            CHECK(!floating && pageScroll.window==window,"preview docks");
            CHECK(sessionState[@"chromeBase"] && !sessionState[@"metal"],"lightweight chrome survives resize and docking");
            fprintf(stderr,"TEST PASS\n");return;
        case 95:{
            NSString *root=[pathForImages.stringByDeletingLastPathComponent stringByAppendingPathComponent:@"Writing"];
            folderState[@"styles"][[root stringByAppendingPathComponent:@"Notes"]]=@{@"symbol":@"archivebox",@"tint":@"#d8ab21"};
            folderState[@"styles"][[root stringByAppendingPathComponent:@"Projects"]]=@{@"symbol":@"paintbrush",@"tint":@"#9762dc"};
            folderState[@"styles"][[root stringByAppendingPathComponent:@"Research"]]=@{@"symbol":@"graduationcap",@"tint":@"#57b863"};
            enqueue(@{@"op":@"toggleFolder",@"path":[root stringByAppendingPathComponent:@"Projects"]});
            enqueue(@{@"op":@"toggleFolder",@"path":[root stringByAppendingPathComponent:@"Research"]});
            enqueue(@{@"op":@"pinFolder",@"path":root});
            ACT(@"outline");ACT(@"visual");break;
        }
        case 96:
            CHECK(geometry.left==240 && geometry.right==240 && NSWidth(geometry.slot)==window.contentView.bounds.size.width-480,"two sidebars");
            sidebarClick(90,145);break;
        case 97:
            CHECK([folderState[@"plan"][@"expanded"] count]==4,"expand folder");
            blood_ui_post_event(testHost,4,0,240*16,300*16);
            blood_ui_post_event(testHost,3,0,268*16,300*16);
            blood_ui_post_event(testHost,5,0,268*16,300*16);
            step=262;break;
        case 263:{
            int w=NSWidth(window.contentView.bounds);
            blood_ui_post_event(testHost,4,0,(w-240)*16,300*16);
            blood_ui_post_event(testHost,3,0,(w-218)*16,300*16);
            blood_ui_post_event(testHost,5,0,(w-218)*16,300*16);
            step=97;break;
        }
        case 98:
            CHECK(geometry.left==268 && geometry.right==218 && NSMinX(pageScroll.frame)==268,"resize sidebars");
            CHECK(!statistics.hidden && ![statistics.stringValue containsString:@"Col "],"compact statistics between sidebars");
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
            SHOT("folder-icons");sidebarClick(geometry.left+5+205,100+44);step=249;break;
        }
        case 250:{
            sidebarClick(geometry.left+5+140,100+107);break;
        }
        case 251:{
            NSString *path=[locations().firstObject stringByAppendingPathComponent:@"Notes"];
            CHECK([folderState[@"styles"][path][@"symbol"] isEqual:@"star"] && [folderState[@"styles"][path][@"tint"] isEqual:@"#548cde"],"Blood color and icon choices");
            sidebarClick(20,600);break;
        }
        case 252:{
            testContextChoice=@"Dark";ACT(@"themes");step=271;break;
        }
        case 272:{
            CHECK([palette[@"dark"] boolValue] && !testContextChoice,"choose theme from menu");
            step=103;
            NSString *root=locations().firstObject;
            NSArray *rows=fullbleed_location_rows(folderState[@"plan"]);
            CHECK([[rows valueForKey:@"path"] containsObject:[root stringByAppendingPathComponent:@"Notes/Reference.txt"]],"non-Markdown files visible");
            testContextChoice=@"Remove from Sidebar";
            enqueue(@{@"op":@"contextSidebar",@"line":@114});
            [window setContentSize:NSMakeSize(840,640)];break;
        }
        case 104:
            CHECK(!locations().count && [NSFileManager.defaultManager fileExistsAtPath:pathForImages],"unpin preserves the file");
            CHECK(NSWidth(geometry.slot)>=440 && geometry.right>=184 && geometry.left>=184,"protect editor width");
            CHECK(statistics.hidden,"hide statistics when both sidebars crowd the status bar");
            ACT(@"sidebar");ACT(@"outline");break;
        case 105:
            CHECK(!statistics.hidden && [statistics.stringValue containsString:@"Col "],"restore full statistics");
            CHECK(NSWidth(geometry.slot)==840 && !geometry.left && !geometry.right,"hide both panels");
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
            CHECK(finding && window.firstResponder!=sourceText && window.firstResponder!=pageText && [findSnapshot[@"focused"] boolValue],"find opened and received keyboard focus");
            findType(@"Release-([0-9]+)");step=329;break;
        case 330:
            CHECK([findSnapshot[@"query"] isEqual:@"Release-([0-9]+)"] && ![findSnapshot[@"hits"] intValue],"literal match");
            sidebarClick(NSMaxX(geometry.slot)-143,geometry.top+21);break;
        case 331:
            CHECK([findSnapshot[@"hits"] intValue]==3,"case insensitive regex");
            sidebarClick(NSMaxX(geometry.slot)-226,geometry.top+21);break;
        case 332:
            CHECK([findSnapshot[@"hits"] intValue]==2,"case sensitive regex");
            SHOT("native-search");ACT(@"find");break;
        case 333:
            blood_ui_post_event(testHost,7,0,13,0);break;
        case 334:
            CHECK([findSnapshot[@"status"] isEqual:@"2 of 2"],"Return advances");
            blood_ui_post_event(testHost,7,2,13,0);break;
        case 335:
            CHECK([findSnapshot[@"status"] isEqual:@"1 of 2"],"Shift-Return reverses");
            sidebarClick(NSMinX(geometry.slot)+65,geometry.top+53);findType(@"Version $1");break;
        case 336:
            CHECK([findSnapshot[@"replacement"] isEqual:@"Version $1"],"replacement field");
            sidebarClick(NSMaxX(geometry.slot)-90,geometry.top+53);break;
        case 337:
            CHECK([s containsString:@"Version 12, release-18, Version 23"],"regex capture replacement");
            ACT(@"find");break;
        case 338:
            findType(@"[");break;
        case 339:
            CHECK([findSnapshot[@"status"] isEqual:@"Invalid regex"] && ![findSnapshot[@"enabled"] boolValue],"invalid regex");
            blood_ui_post_event(testHost,7,0,27,0);break;
        case 340:
            CHECK(!finding,"Escape dismisses Find");
            ACT(@"undo");step=110;break;
        case 111:
            CHECK([s containsString:@"Release-12, release-18, Release-23"],"undo regex replacement");
            editorEvent(@"select",[s rangeOfString:@"Friday"],nil,caret);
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
            NSDictionary *hitImage=previewAction(NSMakePoint(origin.x+NSMidX(image),origin.y+NSMidY(image)));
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
            NSDictionary *catalog=artwork[@"languages"], *icons=catalog[@"icons"];
            CHECK([catalog[@"rows"] count]>=206,"language catalog");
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
            CHECK(geometry.left>0,"show settings sidebar");
            SHOT("sidebar-settings");
            sidebarClick(26,(int)window.contentView.bounds.size.height-21);
            step=138;break;
        case 139:CHECK(settingsWindow.visible && settingsTestHost,"sidebar settings");fprintf(stderr,"TEST PASS\n");return;
        case 240:{
            original=s.copy;
            NSString *shown=pageText.string;
            CHECK([shown hasPrefix:@"untitled"] && ![shown containsString:@"<span"],"no HTML markup");
            CHECK([pageText.textStorage attribute:NSBackgroundColorAttributeName atIndex:0 effectiveRange:nil],"mark highlight");
            NSUInteger pink=[shown rangeOfString:@"its a girl!"].location;
            CHECK(pink!=NSNotFound && [[pageText.textStorage attribute:NSForegroundColorAttributeName atIndex:pink effectiveRange:nil] isEqual:fullbleed_rgb(@"#ec4899")],"span foreground");
            CHECK([shown containsString:@"fwasfa"] && ![shown containsString:@"fwasfa\nfsafas"] && [shown containsString:@"fsafafaf"],"table width");
            CHECK(![shown containsString:@"folded note"] && [shown containsString:@"Try closing"],"initial disclosure state");
            CHECK(![shown containsString:@"Load image"] && [artwork[@"pending"] count]==0,"collapsed images stay unloaded");
            SHOT("html-folded");break;
        }
        case 241:{
            BOOL automatic=[preferences[@"remote_images"] boolValue];
            CHECK(automatic==!getenv("FULLBLEED_MANUAL_IMAGES"),"image loading preference");
            NSUInteger pos=[pageText.string rangeOfString:@"Show screenshots"].location;
            CHECK(pos!=NSNotFound,"clickable summary");
            hit([pageText.textStorage attribute:@"FBAction" atIndex:pos effectiveRange:nil]);
            break;
        }
        case 242:{
            if(getenv("FULLBLEED_MANUAL_IMAGES"))for(NSString *label in @[@"Server",@"Missing",@"Oversized"]){
                NSUInteger pos=[pageText.string rangeOfString:label].location;
                CHECK(pos!=NSNotFound,"clickable label");
                NSDictionary *action=[pageText.textStorage attribute:@"FBAction" atIndex:pos effectiveRange:nil];
                CHECK(action!=nil,"clickable action");
                hit(action);
            }
            break;
        }
        case 243:{
            if([artwork[@"pending"] count]){dispatch_after(dispatch_time(DISPATCH_TIME_NOW,100*NSEC_PER_MSEC),dispatch_get_main_queue(),^{smoke(243);});return;}
            CHECK([pageText.string containsString:@"folded note"] && ![pageText.string containsString:@"nested paragraph"],"nested disclosure");
            CHECK([pageText.string containsString:@"Missing · Retry"],"failed request offers retry");
            CHECK([pageText.string containsString:@"Oversized · Retry"],"oversized request refused");
            __block int loaded=0;
            [pageText.textStorage enumerateAttribute:NSAttachmentAttributeName inRange:NSMakeRange(0,pageText.string.length) options:0 usingBlock:^(NSTextAttachment *attachment,NSRange r,BOOL *stop){
                if(attachment.image)loaded++;
            }];
            CHECK(loaded==2,"local and remote attachments");
            NSUInteger pos=[pageText.string rangeOfString:@"More details"].location;
            CHECK(pos!=NSNotFound,"nested summary");
            hit([pageText.textStorage attribute:@"FBAction" atIndex:pos effectiveRange:nil]);
            break;
        }
        case 244:{
            CHECK([pageText.string containsString:@"nested paragraph"],"nested disclosure expands");
            __block int zoomable=0;
            [pageText.layoutManager ensureLayoutForTextContainer:pageText.textContainer];
            [pageText.textStorage enumerateAttribute:NSAttachmentAttributeName inRange:NSMakeRange(0,pageText.string.length) options:0 usingBlock:^(NSTextAttachment *attachment,NSRange r,BOOL *stop){
                if(!attachment.image)return;
                NSLayoutManager *layout=pageText.layoutManager;
                NSUInteger glyph=[layout glyphIndexForCharacterAtIndex:r.location];
                NSRect box=[layout boundingRectForGlyphRange:NSMakeRange(glyph,1) inTextContainer:pageText.textContainer];
                NSPoint inset=pageText.textContainerOrigin;
                NSDictionary *action=previewAction(NSMakePoint(inset.x+NSMidX(box),inset.y+NSMidY(box)));
                if([action[@"kind"] isEqual:@"enlarge"])zoomable++;
            }];
            CHECK(zoomable==3,"all three nested images support zoom");
            SHOT("html-expanded");
            NSUInteger retry=[pageText.string rangeOfString:@"Missing · Retry"].location;
            CHECK(retry!=NSNotFound,"failed image waits for explicit retry");
            NSDictionary *action=[pageText.textStorage attribute:@"FBAction" atIndex:retry effectiveRange:nil];
            hit(action);hit(action); // A second click while pending must not issue a second request.
            step=299;break;
        }
        case 300:{
            if([artwork[@"pending"] count]){dispatch_after(dispatch_time(DISPATCH_TIME_NOW,100*NSEC_PER_MSEC),dispatch_get_main_queue(),^{smoke(300);});return;}
            CHECK(![pageText.string containsString:@"Missing"] && [pageText.string containsString:@"Oversized · Retry"],"retry replaces only the requested image");
            step=244;break;
        }
        case 245:{
            NSUInteger pos=[pageText.string rangeOfString:@"Show screenshots"].location;
            hit([pageText.textStorage attribute:@"FBAction" atIndex:pos effectiveRange:nil]);
            break;
        }
        case 246:{
            CHECK(![pageText.string containsString:@"folded note"] && [original isEqual:s],"toggle preserved source");
            ACT(@"visual");break;
        }
        case 247:{
            CHECK([mode isEqual:@"visual"] && ![pageText.string containsString:@"<mark"] && [original isEqual:s],"visual mode");
            ACT(@"read");break;
        }
        case 248:CHECK([mode isEqual:@"read"] && [pageText.string hasPrefix:@"untitled"],"preview");fprintf(stderr,"TEST PASS\n");return;
        case 137:{
            __block int charts=0,equations=0;
            [pageText.textStorage enumerateAttribute:@"FBAction" inRange:NSMakeRange(0,pageText.string.length) options:0 usingBlock:^(NSDictionary *action,NSRange r,BOOL *stop){
                NSTextAttachment *item=[pageText.textStorage attribute:NSAttachmentAttributeName atIndex:r.location effectiveRange:nil];
                if(!item.image || !item.image.size.width)return;
                if([action[@"kind"] isEqual:@"diagram"])charts++;
                if([action[@"kind"] isEqual:@"equation"])equations++;
            }];
            fprintf(stderr,"FIGURES %d diagrams, %d equations\n",charts,equations);
            CHECK(charts==23 && equations>=3,"gallery");
            // The diagram header must keep its two clipboard formats distinct.
            NSDictionary *card=pageText.cards.firstObject;
            NSRect badge=fullbleed_badge_bounds(pageText,card);
            CGFloat right=NSWidth(pageText.bounds)-pageText.textContainerOrigin.x;
            NSPoint button=NSMakePoint(right-154*geometry.zoom,NSMidY(badge));
            NSDictionary *png=previewAction(button);
            CHECK([png[@"kind"] isEqual:@"copyPNG"] && png[@"image"],"diagram image hotspot");
            NSPasteboard *board=[NSPasteboard pasteboardWithUniqueName];
            fullbleed_copy_picture(png[@"image"],board);
            CHECK([[NSImage alloc] initWithData:[board dataForType:NSPasteboardTypePNG]],"diagram PNG");
            [board releaseGlobally];
            button.x=right-40*geometry.zoom;
            CHECK([previewAction(button)[@"kind"] isEqual:@"copy"],"diagram source hotspot");
            SHOT("gallery");break;
        }
        case 150:{
            NSString *test=NSProcessInfo.processInfo.environment[@"FULLBLEED_START_TEST"];
            if([test isEqual:@"skip"]){
                CHECK([mode isEqual:@"write"] && !s.length,"opted out into source");
                CHECK(window.firstResponder==sourceText,"focus blank source on launch");
                testSettings(@"open");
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
            CHECK([mode isEqual:@"write"] && window.firstResponder==sourceText && !s.length && !pathForImages.length,"new blank draft");
            fprintf(stderr,"TEST PASS\n");return;
        case 155:
            sidebarClick(window.contentView.bounds.size.width/2+115,window.contentView.bounds.size.height/2-96);break;
        case 156:
            CHECK([mode isEqual:@"split"] && [s hasPrefix:@"# Editor test"] && [pathForImages.lastPathComponent isEqual:@"Field Notes.md"],"open recent");
            fprintf(stderr,"TEST PASS\n");return;
        case 157:
            CHECK(onSettingsPage(@"General") && ![preferences[@"start_screen"] boolValue],"startup switch");
            SHOT("general");break;
        case 158:{
            testSettings(@"start_screen");break;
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
            CHECK(window.attachedSheet && fullbleed_local_themes().count==2,"confirm before import");
            SHOT("gallery-confirm");break;
        case 162:
            [window endSheet:window.attachedSheet returnCode:NSAlertFirstButtonReturn];break;
        case 163:{
            CHECK([appearance isEqual:@"Tokyo Night"] && [palette[@"editor"] isEqual:@"#1a1b26"],"apply theme");
            applyGalleryTheme(galleryTheme(@"fullbleed://theme/tokyo-night"));
            CHECK(fullbleed_local_themes().count==3,"repeat link");
            fullbleed_receive_link(@"fullbleed://theme/nord");break;
        }
        case 164:
            CHECK(window.attachedSheet,"second theme");
            [window endSheet:window.attachedSheet returnCode:NSAlertSecondButtonReturn];break;
        case 165:
            CHECK([s isEqual:original] && [appearance isEqual:@"Tokyo Night"] && fullbleed_local_themes().count==3,"cancel leaves theme and document alone");
            SHOT("gallery-installed");break;
        case 166:
            testSettings(@"open");testSettings(@"Appearance");break;
        case 167:
            CHECK(onSettingsPage(@"Appearance") && [appearance isEqual:@"Tokyo Night"],"theme library");
            SHOT("settings");step=199;break;
        case 200:
            NSApp.appearance=[NSAppearance appearanceNamed:NSAppearanceNameAqua];
            fullbleed_receive_link(@"fullbleed://family/github?dark=nord");
            CHECK(!window.attachedSheet,"reject unknown family keys");
            fullbleed_receive_link(@"fullbleed://family/github");break;
        case 201:
            CHECK(window.attachedSheet && fullbleed_local_themes().count==3,"confirm family before installing");
            SHOT("family-confirm");break;
        case 202:
            [window endSheet:window.attachedSheet returnCode:NSAlertSecondButtonReturn];break;
        case 203:
            CHECK(fullbleed_local_themes().count==3 && [appearance isEqual:@"Tokyo Night"],"cancel family");
            fullbleed_receive_link(@"fullbleed://family/github");break;
        case 204:
            [window endSheet:window.attachedSheet returnCode:NSAlertFirstButtonReturn];break;
        case 205:
            CHECK(fullbleed_local_themes().count==5 && [appearance isEqual:@"System"] && [palette[@"name"] isEqual:@"GitHub Light"],"family applies light theme");
            CHECK([preferences[@"light_theme"] isEqual:@"GitHub Light"] && [preferences[@"dark_theme"] isEqual:@"GitHub Dark"],"pair menus");
            SHOT("settings-family");break;
        case 206:
            NSApp.appearance=[NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];break;
        case 207:{
            CHECK([palette[@"name"] isEqual:@"GitHub Dark"],"family follows macOS dark");
            NSDictionary *variant=galleryTheme(@"fullbleed://theme/dracula");
            CHECK(variant,"find dark variant");
            enqueue(@{@"op":@"installThemes",@"themes":@[variant],@"text":@"useVariant"});break;
        }
        case 208:
            CHECK([palette[@"name"] isEqual:@"Dracula"] && [preferences[@"light_theme"] isEqual:@"GitHub Light"],"mix families");
            SHOT("settings-mixed");break;
        case 209:
            NSApp.appearance=[NSAppearance appearanceNamed:NSAppearanceNameAqua];break;
        case 210:
            CHECK([palette[@"name"] isEqual:@"GitHub Light"],"mixed pair follows macOS light");
            testTheme(@"Tokyo Night");break;
        case 211:
            NSApp.appearance=[NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];break;
        case 212:
            CHECK([appearance isEqual:@"Tokyo Night"] && [palette[@"name"] isEqual:@"Tokyo Night"],"fixed theme ignores macOS");
            testTheme(@"System");break;
        case 213:{
            CHECK([palette[@"name"] isEqual:@"Dracula"] && [s isEqual:original],"restore mixed pair and preserve document");
            NSArray *pair=@[galleryTheme(@"fullbleed://theme/github-light"),galleryTheme(@"fullbleed://theme/github-dark")];
            enqueue(@{@"op":@"installThemes",@"themes":pair});break;
        }
        case 214:{
            CHECK(fullbleed_local_themes().count==6,"repeat family reuses files");
            NSMutableDictionary *edited=[galleryTheme(@"fullbleed://theme/github-light") mutableCopy];
            edited[@"ink"]=@"#010203";
            applyGalleryTheme(edited);break;
        }
        case 215:{
            CHECK([appearance isEqual:@"GitHub Light 2"],"preserve local namesake");
            NSMutableDictionary *edited=[galleryTheme(@"fullbleed://theme/github-light") mutableCopy];
            edited[@"ink"]=@"#010203";
            applyGalleryTheme(edited);break;
        }
        case 216:{
            CHECK([appearance isEqual:@"GitHub Light 2"] && fullbleed_local_themes().count==7,"reuse suffixed install");
            enqueue(@{@"op":@"pair",@"text":@"System",@"prefs":@{@"light_theme":@"Missing Light",@"dark_theme":@"Dracula"},@"dark":@(fullbleed_dark())});
            NSApp.appearance=[NSAppearance appearanceNamed:NSAppearanceNameAqua];break;
        }
        case 217:
            CHECK([palette[@"name"] isEqual:@"Light"] && [preferences[@"dark_theme"] isEqual:@"Dracula"],"missing theme falls back independently");
            NSApp.appearance=[NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
            testTheme(@"Tokyo Night");step=409;break;
        case 410:{
            NSArray *available=[fullbleed_local_themes() filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"name != %@",@"Tokyo Night"]];
            enqueue(@{@"op":@"theme",@"text":appearance,@"themes":available,@"dark":@YES});break;
        }
        case 411:
            CHECK([appearance isEqual:@"Tokyo Night"] && [palette[@"name"] isEqual:@"Dracula"],"retain unavailable fixed theme");
            SHOT("settings-fallback");break;
        case 412:testTheme(appearance);break;
        case 413:
            CHECK([palette[@"name"] isEqual:@"Tokyo Night"] && [s isEqual:original],"restore fixed theme after reload");
            SHOT("settings-recovered");break;
        case 414:
            fprintf(stderr,"TEST PASS\n");return;
        case 170:
            CHECK(onSettingsPage(@"General"),"open General");
            SHOT("general");break;
        case 171:
            blood_ui_post_event(settingsTestHost,4,0,80*16,149*16);
            blood_ui_post_event(settingsTestHost,5,0,80*16,149*16);
            break;
        case 172:
            CHECK(onSettingsPage(@"Editor") && preferences[@"numbers"] && preferences[@"zoom"],"editor controls");
            SHOT("editor");break;
        case 173:testSettings(@"Panes");break;
        case 174:
            CHECK(onSettingsPage(@"Panes") && !geometry.stacked && !geometry.reverse && !detached.length,"default split");
            SHOT("panes");break;
        case 175:settingsInput(@"setting",@"position",2,0);break;
        case 176:
            CHECK(geometry.stacked && geometry.reverse && [preferences[@"vertical"] boolValue] && [preferences[@"reverse"] boolValue],"preview above");
            settingsInput(@"setting",@"ratio",65,0);break;
        case 177:
            CHECK(geometry.ratio==65 && [preferences[@"ratio"] integerValue]==65,"resize from settings");
            settingsInput(@"setting",@"ratio",50,0);break;
        case 178:
            CHECK(geometry.ratio==50 && [preferences[@"ratio"] integerValue]==50,"balance from settings");
            testSettings(@"Shortcuts");break;
        case 179:
            CHECK(onSettingsPage(@"Shortcuts") && shortcutRows.count>0,"shortcut controls");
            SHOT("shortcuts");break;
        case 180:
            testSettings(@"checkBindings");testSettings(@"resetBindings");
            testSettings(@"Appearance");break;
        case 181:
            CHECK(onSettingsPage(@"Appearance"),"appearance controls");
            SHOT("settings");step=219;break;

        // Palette order comes from palette_keys(). Accent is the tenth entry.
        case 220:
            CHECK([settingsSnapshot[@"checks"] integerValue]==34 && [settingsSnapshot[@"valid"] boolValue],"builder palette and checks");
            settingsInput(@"appearance:hex",@"#xyz",9,0);break;
        case 221:
            CHECK(![settingsSnapshot[@"valid"] boolValue],"reject invalid hex");
            settingsInput(@"appearance:hex",@"#5080ff",9,0);
            settingsInput(@"scrollDown",@"",0,0);break;
        case 222:
            CHECK([settingsSnapshot[@"valid"] boolValue] && [[settingsSnapshot[@"accent"] uppercaseString] isEqual:@"#5080FF"],"hex updates color well");
            SHOT("settings-builder");break;
        case 223:settingsInput(@"appearance:pick",@"",9,0);break;
        case 224:
            CHECK([settingsSnapshot[@"picking"] boolValue],"Blood HSV picker");
            settingsInput(@"scrollDown",@"",0,0);break;
        case 225:
            fprintf(stderr,"PICKER %ld\n",(long)settingsWindow.windowNumber);
            SHOT("color-picker");break;
        case 226:
            settingsInput(@"appearance:hue",@"",3333,0);
            settingsInput(@"appearance:sv",@"",10000,0);break;
        case 227:
            CHECK([[settingsSnapshot[@"accent"] uppercaseString] isEqual:@"#00FF00"],"picker updates preview live");
            settingsInput(@"appearance:hex",@"123",9,0);break;
        case 228:
            CHECK(![settingsSnapshot[@"valid"] boolValue],"incomplete picker input");
            settingsInput(@"appearance:hex",@"#3fbe94",9,0);break;
        case 229:
            CHECK([settingsSnapshot[@"valid"] boolValue] && [[settingsSnapshot[@"accent"] uppercaseString] isEqual:@"#3FBE94"],"picker hex updates preview");
            settingsInput(@"appearance:cancel",@"",0,0);break;
        case 230:
            CHECK(![settingsSnapshot[@"picking"] boolValue] && [[settingsSnapshot[@"accent"] uppercaseString] isEqual:@"#5080FF"],"cancel restores original");
            settingsInput(@"appearance:review",@"",0,0);break;
        case 231:
            CHECK([settingsSnapshot[@"review"] boolValue] && [settingsSnapshot[@"checks"] integerValue]==34,"contrast report");
            settingsInput(@"appearance:review",@"",0,0);step=181;break;
        case 182:
            CHECK(![settingsSnapshot[@"review"] boolValue],"hide contrast");
            testSettings(@"custom");break;
        case 183:
            CHECK([appearance isEqual:@"Test theme"] && [[palette[@"accent"] uppercaseString] isEqual:@"#5080FF"],"save custom theme");
            SHOT("settings-custom");break;
        case 184:
            testTheme([palette[@"dark"] boolValue]?@"Light":@"Dark");break;
        case 185:
            CHECK([settingsWindow.effectiveAppearance.name isEqual:window.effectiveAppearance.name],"settings tracks appearance");
            settingsInput(@"appearance:name",@"Theme draft",0,0);
            [settingsWindow setContentSize:NSMakeSize(705,320)];break;
        case 186:
            CHECK(onSettingsPage(@"Appearance"),"sidebar categories");
            CHECK([settingsSnapshot[@"name"] isEqual:@"Theme draft"],"resize keeps theme draft");
            settingsInput(@"scrollDown",@"",0,0);break;
        case 187:
            CHECK([settingsSnapshot[@"scroll"] doubleValue]>0,"scroll to bottom");
            CHECK([settingsSnapshot[@"width"] doubleValue]>350,"theme name fits compact layout");
            SHOT("settings-compact");break;
        case 188:
            testSettings(@"Editor");break;
        case 189:
            CHECK(onSettingsPage(@"Editor"),"select category");
            CHECK([settingsSnapshot[@"scroll"] doubleValue]==0,"show new category at top");
            settingsInput(@"back",@"",0,0);break;
        case 190:
            CHECK(onSettingsPage(@"Appearance"),"back restores previous category");
            settingsInput(@"forward",@"",0,0);break;
        case 191:
            CHECK(onSettingsPage(@"Editor"),"forward");
            [settingsWindow setContentSize:NSMakeSize(970,620)];break;
        case 192:
            CHECK([settingsSnapshot[@"width"] doubleValue]>560 && [settingsSnapshot[@"width"] doubleValue]<=740,"form grows with window");
            SHOT("settings-wide");break;
        case 194:
            CHECK(onSettingsPage(@"Updates"),"manual check opens Updates");
            break;
        case 195:break;
        case 196:
            SHOT("settings-updates");break;
        case 197:
            settingsInput(@"setting",@"update:auto",0,0);break;
        case 198:
            CHECK(![preferences[@"updates"][@"automatic"] boolValue],"disable daily checks");
            settingsInput(@"setting",@"update:channel",0,0);break;
        case 199:
            CHECK([preferences[@"updates"][@"channel"] isEqual:@"stable"],"opt out of betas");
            fprintf(stderr,"TEST PASS\n");return;
        case 193:
            fprintf(stderr,"TEST PASS\n");return;
        default:fprintf(stderr,"TEST PASS\n");return;
    }
    #undef SHOT
    #undef CHECK
    #undef ACT
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(step>=169?650:step>=84?1000:400)*NSEC_PER_MSEC),dispatch_get_main_queue(),^{smoke(step+1);});
}

// Exercise real NSTextView insertion without posting system keyboard events.
static void typingSample(int n){
    if(!n)sourceText.selectedRange=NSMakeRange(30,0);
    if(n==60){
        if(!pageReady || ![pageText.string containsString:@"aaaaa aaaaa"] ||
           ![mode isEqual:@"split"] || !viewportMatches(sourceText) || !viewportMatches(pageText))_exit(1);
        fprintf(stderr,"TYPED\n");
        return;
    }
    [sourceText insertText:n%6?@"a":@" " replacementRange:sourceText.selectedRange];
    fprintf(stderr,"KEY %d\n",n);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,100*NSEC_PER_MSEC),dispatch_get_main_queue(),^{typingSample(n+1);});
}
void fullbleed_test_shown(void){
    fprintf(stderr,"WINDOW %ld\n",(long)window.windowNumber);
    if(getenv("FULLBLEED_TEST_TYPING"))dispatch_after(dispatch_time(DISPATCH_TIME_NOW,3*NSEC_PER_SEC),dispatch_get_main_queue(),^{typingSample(0);});
    if(getenv("FULLBLEED_SMOKE"))dispatch_after(dispatch_time(DISPATCH_TIME_NOW,NSEC_PER_SEC),dispatch_get_main_queue(),^{smoke(0);});
}
