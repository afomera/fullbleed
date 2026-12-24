// Translate Blood's display list to TextKit primitives. Source and rendered
// ranges are kept together so Visual edits only touch the selected Markdown.
static NSDictionary *icons;
static NSImage *badge(NSString *language) {
    NSString *name=language.lowercaseString;
    NSImage *im=nil;
    if([@[@"text",@"txt",@"plaintext"] containsObject:name]) im=symbol(@"text.alignleft",@"Plain Text");
    else if([name isEqual:@"blood"]){
        im=[[NSImage imageWithSystemSymbolName:@"drop.fill" accessibilityDescription:@"Blood"]
            imageWithSymbolConfiguration:[NSImageSymbolConfiguration configurationWithPaletteColors:@[ink(@"accent")]]];
    }
    else if([name isEqual:@"mermaid"] && !icons[name])
        im=[[NSImage imageWithSystemSymbolName:@"point.3.connected.trianglepath.dotted" accessibilityDescription:@"Mermaid"]
            imageWithSymbolConfiguration:[NSImageSymbolConfiguration configurationWithPaletteColors:@[ink(@"accent")]]];
    else if(icons[name]) im=[[NSImage alloc] initWithData:[icons[name] dataUsingEncoding:NSUTF8StringEncoding]];
    if(!im) im=symbol(@"chevron.left.forwardslash.chevron.right",name);
    im.size=NSMakeSize(16,16);
    return im;
}
#include "images.m"
static NSAttributedString *picture(NSImage *image,CGFloat width,CGFloat height,CGFloat y){
    NSTextAttachment *a=[NSTextAttachment new];
    a.image=image;
    a.bounds=NSMakeRect(0,y,width,height);
    return [NSAttributedString attributedStringWithAttachment:a];
}
#include "keycaps.m"
static NSAttributedString *taskBox(BOOL done){
    NSColor *accent=ink(@"accent"),*border=[ink(@"muted") colorWithAlphaComponent:.56];
    NSImage *image=[NSImage imageWithSize:NSMakeSize(27,18) flipped:YES drawingHandler:^BOOL(NSRect rect){
        NSBezierPath *shape=[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(1,1,16,16) xRadius:4 yRadius:4];
        if(done){
            [accent setFill];[shape fill];
            NSBezierPath *check=[NSBezierPath bezierPath];
            [check moveToPoint:NSMakePoint(5,9)];[check lineToPoint:NSMakePoint(8,12)];[check lineToPoint:NSMakePoint(13,5.5)];
            check.lineCapStyle=NSLineCapStyleRound;check.lineJoinStyle=NSLineJoinStyleRound;
            check.lineWidth=1.8;[NSColor.whiteColor setStroke];[check stroke];
        }else{[border setStroke];shape.lineWidth=1.5;[shape stroke];}
        return YES;
    }];
    image.accessibilityDescription=done?@"Completed task":@"Incomplete task";
    return picture(image,27*zoom,18*zoom,-3.5*zoom);
}
// Share display names with the picker. Keep the original fence token for
// source edits, icon selection and syntax lookup.
static NSArray *languageCatalog(void){
    static NSArray *catalog;
    if(!catalog){
        extern Key fullbleed_language_catalog(STR(input));
        NSString *source=syntaxRuns(@":languages",@"");
        catalog=bloodJSON(fullbleed_language_catalog(FB_TEXT(source)));
    }
    return catalog;
}
static NSString *languageTitle(NSString *key){
    static NSDictionary *titles;
    if(!titles){
        extern Key fullbleed_language_titles(void);
        NSMutableDictionary *names=[NSMutableDictionary dictionary];
        for(NSArray *entry in languageCatalog()){
            for(NSUInteger i=1;i<entry.count;i++){
                NSString *alias=[entry[i] lowercaseString];
                if(!names[alias])names[alias]=entry[0];
            }
            names[[entry[0] lowercaseString]]=entry[0];
        }
        [names addEntriesFromDictionary:bloodJSON(fullbleed_language_titles())];
        titles=names.copy;
    }
    return titles[key.lowercaseString]?:key.capitalizedString;
}
static void highlightCode(NSMutableAttributedString *str,NSRange range,NSString *lang){
    NSString *s=[str.string substringWithRange:range];
    if(!s.length || s.length>250000)return;
    BOOL diff=[@[@"diff",@"patch",@"git-diff"] containsObject:lang.lowercaseString];
    if([lang hasPrefix:@":"])return;
    for(NSArray *r in json(data(syntaxRuns(lang,s)))){
        NSRange part=NSMakeRange([r[0] unsignedIntegerValue],[r[1] unsignedIntegerValue]);
        if(NSMaxRange(part)>range.length)continue;
        part.location+=range.location;
        NSColor *color=ink(r[2]);
        [str addAttribute:NSForegroundColorAttributeName value:color range:part];
        if(diff && ([r[2] isEqual:@"green"] || [r[2] isEqual:@"accent"]))
            [str addAttribute:NSBackgroundColorAttributeName value:[color colorWithAlphaComponent:.13] range:part];
    }
}
static NSDictionary *baseStyle(BOOL source){
    NSMutableParagraphStyle *style=[NSMutableParagraphStyle new];
    style.lineSpacing=(source?5:4)*zoom;
    style.paragraphSpacing=source?0:3*zoom;
    style.defaultTabInterval=180*zoom;
    style.tabStops=@[];
    return @{NSFontAttributeName:source?mono(14):[NSFont systemFontOfSize:16*zoom],NSForegroundColorAttributeName:ink(@"ink"),NSParagraphStyleAttributeName:style};
}
extern Key fullbleed_figure(STR(svg),STR(colors));
extern double fullbleed_figure_scale(double,double,double,double,bool,bool);
static NSData *figurePalette;
static NSImage *figureImage(NSString *svg){
    if(!svg.length)return nil;
    if(!figurePalette)figurePalette=[NSJSONSerialization dataWithJSONObject:palette options:0 error:nil];
    char *bytes=(char *)fullbleed_figure(FB_TEXT(svg),figurePalette.bytes,figurePalette.length);
    return bytes?[[NSImage alloc] initWithData:[NSData dataWithBytesNoCopy:bytes length:strlen(bytes) freeWhenDone:YES]]:nil;
}
static NSMutableAttributedString *paintRun(NSDictionary *run,NSRange range,NSMutableAttributedString *src){
    NSString *kind=run[@"kind"],*arg=run[@"arg"],*text=run[@"text"],*tone=run[@"tone"];
    CGFloat size=[run[@"size"] doubleValue];
    BOOL code=[kind isEqual:@"code"],inlineCode=[kind isEqual:@"inline"];
    BOOL alert=[kind isEqual:@"alert"];
    BOOL language=[kind isEqual:@"language"],bold=[run[@"bold"] boolValue];
    BOOL image=[kind isEqual:@"image"],diagram=[kind isEqual:@"diagram"],math=[kind isEqual:@"math"] || [kind isEqual:@"equation"];
    BOOL opening=language && range.location==visualDraft[HeaderOffset];
    if(opening)text=[src.string substringWithRange:range];
    BOOL disclosure=[kind isEqual:@"details"];
    if(![run[@"sourceTone"] isEqual:@"ink"])
        [src addAttribute:NSForegroundColorAttributeName value:ink(run[@"sourceTone"]) range:range];
    if(bold)[src addAttribute:NSFontAttributeName value:[NSFont monospacedSystemFontOfSize:14*zoom weight:NSFontWeightSemibold] range:range];
    if([kind isEqual:@"html"] || disclosure || [kind isEqual:@"detailsEnd"])highlightCode(src,range,@"html");
    NSFont *font=code||inlineCode?mono(size):[NSFont systemFontOfSize:size*zoom weight:bold?NSFontWeightBold:NSFontWeightRegular];
    if(opening)font=mono(14);
    if(alert)font=[NSFont systemFontOfSize:size*zoom weight:NSFontWeightSemibold];
    if([run[@"italic"] boolValue]) font=[NSFontManager.sharedFontManager convertFont:font toHaveTrait:NSItalicFontMask];
    NSMutableDictionary *attrs=[baseStyle(NO) mutableCopy];
    attrs[NSFontAttributeName]=font;attrs[NSForegroundColorAttributeName]=ink(tone);
    if([run[@"foreground"] length])attrs[NSForegroundColorAttributeName]=rgb(run[@"foreground"]);
    if([run[@"decoration"] isEqual:@"u"])attrs[NSUnderlineStyleAttributeName]=@1;
    if([run[@"decoration"] isEqual:@"sup"])attrs[NSSuperscriptAttributeName]=@1;
    if([run[@"decoration"] isEqual:@"sub"])attrs[NSSuperscriptAttributeName]=@(-1);
    if([run[@"strike"] boolValue]) attrs[NSStrikethroughStyleAttributeName]=@1;
    if([run[@"marked"] boolValue]){
        NSColor *mark=[ink(@"gold") colorWithAlphaComponent:.28];
        attrs[NSBackgroundColorAttributeName]=mark;
        [src addAttribute:NSBackgroundColorAttributeName value:mark range:range];
    }
    if(inlineCode)attrs[NSBackgroundColorAttributeName]=ink(@"selected");
    if([kind isEqual:@"footnote"] && [page[@"notes"][arg] length])attrs[NSToolTipAttributeName]=page[@"notes"][arg];
    NSMutableAttributedString *part=[[NSMutableAttributedString alloc] initWithString:text attributes:attrs];
    if([kind isEqual:@"keycap"]){
        part=[keycaps(text) mutableCopy];
        [part addAttribute:@"FBShortcut" value:text range:NSMakeRange(0,1)];
    }
    if([kind isEqual:@"task"])part=[taskBox([arg isEqual:@"yes"]) mutableCopy];
    if(language && !opening){
        NSString *label=languageTitle(arg);
        if(label.length>22)label=[[label substringToIndex:[label rangeOfComposedCharacterSequenceAtIndex:19].location] stringByAppendingString:@"…"];
        [part replaceCharactersInRange:NSMakeRange(0,part.length) withString:[NSString stringWithFormat:@"  %@  ",label]];
        NSImage *chevron=symbol(@"chevron.up.chevron.down",@"Change language");
        [part appendAttributedString:picture(chevron,8*zoom,11*zoom,-1*zoom)];
        [part insertAttributedString:picture(badge(arg),14*zoom,14*zoom,-2*zoom) atIndex:0];
        [part addAttribute:NSParagraphStyleAttributeName value:attrs[NSParagraphStyleAttributeName] range:NSMakeRange(0,part.length)];
    }
    if(code){
        highlightCode(src,range,arg);highlightCode(part,NSMakeRange(0,part.length),arg);
        if(!text.length || [text hasSuffix:@"\n"])
            [part appendAttributedString:[[NSAttributedString alloc] initWithString:@"\u200B" attributes:attrs]];
    }
    if(image||diagram||math){
        NSImage *im=image?documentPicture(arg):figureImage(run[@"rendered"]);
        if(im && im.size.width>0 && im.size.height>0){
            CGFloat width=pageScroll.contentSize.width-2*pageText.textContainerInset.width;
            CGFloat scale=fullbleed_figure_scale(im.size.width,im.size.height,width,zoom,diagram,math);
            part=[picture(im,im.size.width*scale,im.size.height*scale,math?-3:0) mutableCopy];
        }else if(image){
            NSString *label=text.length?text:@"Image";
            if(webPicture(arg)){
                NSString *status=[pendingImages containsObject:arg]?@"Loading…":[failedImages containsObject:arg]?@"Retry":@"Load image";
                label=[NSString stringWithFormat:@"%@ · %@ (%@)",label,status,webPicture(arg).host];
                attrs[NSForegroundColorAttributeName]=ink(@"blue");
            }else label=[NSString stringWithFormat:@"%@ · Image unavailable",label];
            part=[[NSMutableAttributedString alloc] initWithString:label attributes:attrs];
        }else if(diagram){
            part=[[NSMutableAttributedString alloc] initWithString:text
                attributes:@{NSFontAttributeName:mono(13),NSForegroundColorAttributeName:ink(@"ink")}];
            highlightCode(part,NSMakeRange(0,part.length),@"mermaid");
        }else if(math){
            part=[[NSMutableAttributedString alloc] initWithString:[src.string substringWithRange:range] attributes:attrs];
        }
        if(diagram)highlightCode(src,range,@"mermaid");
    }
    return part;
}
// Each instruction covers a half-open range of runs, including hidden
// delimiters. Resolve only after TextKit has installed all attachments.
static NSRange shownRange(NSDictionary *item,const TextSpan *spans) {
    NSUInteger start=spans[[item[@"first"] unsignedIntegerValue]].shown.location;
    NSUInteger end=NSMaxRange(spans[[item[@"end"] unsignedIntegerValue]-1].shown);
    return NSMakeRange(start,end-start);
}
static void applyLayout(NSMutableAttributedString *shown,NSDictionary *layout,NSUInteger draft){
    const TextSpan *spans=ranges.bytes;
    for(NSDictionary *action in layout[@"actions"]){
        NSUInteger i=[action[@"run"] unsignedIntegerValue];
        if(i==draft || ([action[@"kind"] isEqual:@"language"] && spans[i].source.location==visualDraft[HeaderOffset]))continue;
        [shown addAttributes:@{@"FBAction":action,NSCursorAttributeName:NSCursor.pointingHandCursor} range:spans[i].shown];
    }
    NSParagraphStyle *base=baseStyle(NO)[NSParagraphStyleAttributeName];
    BOOL numbered=[preferences[@"code_numbers"] boolValue];
    for(NSDictionary *p in layout[@"paragraphs"]){
        NSRange range=shownRange(p,spans);
        if(!range.length)continue;
        NSMutableParagraphStyle *style=[base mutableCopy];
        if([p[@"centered"] boolValue] && [p[@"first"] unsignedIntegerValue]!=draft){
            if(![shown attribute:NSAttachmentAttributeName atIndex:range.location effectiveRange:nil])continue;
            style.alignment=NSTextAlignmentCenter;
            style.paragraphSpacingBefore=6*zoom;style.paragraphSpacing=9*zoom;
        }else{
            CGFloat n=numbered?[p[@"numbered"] doubleValue]:0;
            style.firstLineHeadIndent=(n?:[p[@"head"] doubleValue])*zoom;
            style.headIndent=(n?:[p[@"hanging"] doubleValue])*zoom;
            style.tailIndent=-[p[@"tail"] doubleValue]*zoom;
            style.paragraphSpacingBefore=[p[@"before"] doubleValue]*zoom;
            style.paragraphSpacing=[p[@"after"] doubleValue]*zoom;
        }
        [shown addAttribute:NSParagraphStyleAttributeName value:style range:range];
    }
    NSTextTable *table=nil;
    for(NSDictionary *cell in layout[@"cells"]){
        NSUInteger row=[cell[@"row"] unsignedIntegerValue],col=[cell[@"col"] unsignedIntegerValue];
        if(row==0 && col==0){
            table=[NSTextTable new];table.numberOfColumns=[cell[@"columns"] unsignedIntegerValue];table.collapsesBorders=YES;
            [table setContentWidth:100 type:NSTextBlockValueTypePercentage];
        }
        NSTextTableBlock *block=[[NSTextTableBlock alloc] initWithTable:table startingRow:row rowSpan:1 startingColumn:col columnSpan:1];
        [block setWidth:8*zoom type:NSTextBlockValueTypeAbsolute forLayer:NSTextBlockLayerPadding];
        [block setWidth:1 type:NSTextBlockValueTypeAbsolute forLayer:NSTextBlockLayerBorder];
        [block setBorderColor:ink(@"line")];block.backgroundColor=ink(cell[@"tone"]);
        NSMutableParagraphStyle *style=[NSMutableParagraphStyle new];
        style.textBlocks=@[block];style.lineSpacing=2*zoom;
        NSString *align=cell[@"align"];
        style.alignment=[align isEqual:@"c"]?NSTextAlignmentCenter:[align isEqual:@"r"]?NSTextAlignmentRight:NSTextAlignmentLeft;
        [shown addAttribute:NSParagraphStyleAttributeName value:style range:shownRange(cell,spans)];
    }
}
static NSArray *resolveCards(NSDictionary *layout,NSUInteger draft){
    const TextSpan *spans=ranges.bytes;
    NSMutableArray *cards=[NSMutableArray array];
    for(NSDictionary *item in layout[@"cards"]){
        NSRange range=shownRange(item,spans);
        if(!range.length)continue;
        NSMutableDictionary *card=[@{@"range":[NSValue valueWithRange:range],@"tone":item[@"tone"],
            @"top":item[@"top"],@"bottom":item[@"bottom"]} mutableCopy];
        if([item[@"alert"] length]){
            card[@"alert"]=item[@"alert"];
            card[@"icon"]=calloutSymbol(item[@"symbol"],item[@"alert"],item[@"tone"]);
        }else if([item[@"code"] boolValue]){
            NSUInteger i=[item[@"end"] unsignedIntegerValue]-1,fence=[item[@"fence"] unsignedIntegerValue];
            TextSpan span=spans[i];
            BOOL diagram=[item[@"diagram"] boolValue] && i!=draft;
            Key block[]={span.source.location,span.source.length,span.shown.location,span.shown.length,fence,diagram};
            [fences appendBytes:block length:sizeof(block)];
            NSString *body=page[@"runs"][i][@"text"];
            [card addEntriesFromDictionary:@{@"copy":body,@"lines":lineOffsets(textUnits(body)),@"gutter":item[@"gutter"],
                @"source":[NSValue valueWithRange:span.source],@"diagram":@(diagram),@"fence":@(fence),@"opening":@(fence==visualDraft[HeaderOffset]),
                @"body":[NSValue valueWithRange:span.shown]}];
        }
        [cards addObject:card];
    }
    return cards;
}
static void setEditorInsets(NSAttributedString *shown){
    CGFloat top=26*zoom,previewTop=top;
    if([mode isEqual:@"split"] && shown.length){
        // Equal text-container insets leave extra space above a large heading.
        // Align the tops of the letters, keeping the source gutter untouched.
        NSFont *first=[shown attribute:NSFontAttributeName atIndex:0 effectiveRange:NULL];
        if(first.pointSize>16*zoom){
            NSFont *source=mono(14);
            CGFloat sourceGap=[sourceText.layoutManager defaultBaselineOffsetForFont:source]-source.capHeight;
            CGFloat previewGap=[pageText.layoutManager defaultBaselineOffsetForFont:first]-first.capHeight;
            previewTop+=round(sourceGap-previewGap);
        }
    }
    NSSize editorInset=NSMakeSize(gutterWidth(),top),pageInset=NSMakeSize(24*zoom,previewTop);
    if(!NSEqualSizes(sourceText.textContainerInset,editorInset))sourceText.textContainerInset=editorInset;
    if(!NSEqualSizes(pageText.textContainerInset,pageInset))pageText.textContainerInset=pageInset;
}
static void drawPage(void){
    if(!page || ![generation isEqual:page[@"generation"]] || sourceText.hasMarkedText || pageText.hasMarkedText)return;
    if([page[@"length"] unsignedIntegerValue]!=sourceText.string.length)return;
    updating=YES;
    NSMutableAttributedString *src=[[NSMutableAttributedString alloc] initWithString:sourceText.string attributes:baseStyle(YES)];
    NSMutableAttributedString *shown=[NSMutableAttributedString new];
    NSDictionary *layout=page[@"layout"];
    NSUInteger draft=NSNotFound;
    if(visualDraft[HeaderOffset]!=NSNotFound || visualDraft[DiagramOffset]!=NSNotFound)for(NSDictionary *card in layout[@"cards"]){
        NSUInteger fence=[card[@"fence"] unsignedIntegerValue];
        if([card[@"diagram"] boolValue] && (fence==visualDraft[HeaderOffset] || fence==visualDraft[DiagramOffset]))
            draft=[card[@"end"] unsignedIntegerValue]-1;
    }
    NSArray *runs=page[@"runs"];
    ranges=[NSMutableData dataWithLength:runs.count*sizeof(TextSpan)];
    fences=[NSMutableData data];
    TextSpan *spans=ranges.mutableBytes;
    NSUInteger offset=0;
    for(NSUInteger i=0;i<runs.count;i++){
        NSDictionary *run=runs[i];
        NSRange raw=NSMakeRange(offset,[run[@"n"] unsignedIntegerValue]);
        if(i==draft){
            NSMutableDictionary *body=run.mutableCopy;
            body[@"kind"]=@"code";body[@"size"]=@14;
            run=body;
        }
        NSUInteger start=shown.length;
        BOOL folded=[run[@"folded"] boolValue];
        if(!folded || (raw.length && ![run[@"kind"] isEqual:@"image"] && ![run[@"kind"] isEqual:@"diagram"])){
            NSAttributedString *part=paintRun(run,raw,src);
            if(!folded)[shown appendAttributedString:part];
        }
        spans[i]=(TextSpan){raw,NSMakeRange(start,shown.length-start)};
        offset+=raw.length;
    }
    applyLayout(shown,layout,draft);
    NSRange selection=sourceText.selectedRange;
    [sourceText.textStorage beginEditing];
    [src enumerateAttributesInRange:NSMakeRange(0,src.length) options:0 usingBlock:^(NSDictionary *attrs,NSRange r,BOOL *stop){
        [sourceText.textStorage setAttributes:attrs range:r];
    }];
    [sourceText.textStorage endEditing];
    BOOL keepTop=[mode isEqual:@"split"] && pageScroll.contentView.bounds.origin.y==0;
    pageText.cards=resolveCards(layout,draft);
    setEditorInsets(shown);
    [pageText.textStorage setAttributedString:shown];
    sourceText.selectedRange=safeRange(selection,src.length);
    if(visual())pageText.selectedRange=safeRange(mapped(selection,NO),shown.length);
    sourceText.typingAttributes=baseStyle(YES);
    pageText.typingAttributes=baseStyle(NO);
    if(keepTop && pageScroll.contentView.bounds.origin.y!=0)
        [pageScroll.contentView scrollToPoint:NSZeroPoint];
    [sourceText setNeedsDisplay:YES];
    updating=NO;
    updatePickerAnchor();
}
