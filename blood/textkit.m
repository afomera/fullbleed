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
        NSMutableArray *items=[NSMutableArray array];
        NSDictionary *shortNames=@{@"jcl":@"JCL",@"jsonnet":@"Jsonnet",@"Separated Values":@"CSV",
            @"Tab Separated Values":@"TSV",@"TypeScriptReact":@"TSX",@"HTTP Request and Response":@"HTTP",
            @"Bourne Again Shell (bash)":@"Bash",@"Java Server Page (JSP)":@"JSP"};
        for(NSArray *entry in json(data(syntaxRuns(@":languages",@"")))){
            NSString *title=shortNames[entry[0]]?:entry[0];
            [items addObject:@[title,entry[1]]];
        }
        catalog=items.copy;
    }
    return catalog;
}
static NSString *languageTitle(NSString *key){
    static NSDictionary *titles;
    if(!titles){
        NSMutableDictionary *names=[NSMutableDictionary dictionary];
        for(NSArray *entry in languageCatalog()){
            for(NSString *alias in entry[1])if(!names[alias.lowercaseString])names[alias.lowercaseString]=entry[0];
            names[[entry[0] lowercaseString]]=entry[0];
        }
        [names addEntriesFromDictionary:@{@"text":@"Plain Text",@"plaintext":@"Plain Text",@"csharp":@"C#",
            @"fsharp":@"F#",@"objc":@"Objective-C",@"jsx":@"JSX",@"mdx":@"MDX",@"sh":@"Shell",
            @"gql":@"GraphQL",@"svg":@"SVG",@"jsonc":@"JSONC",@"json5":@"JSON5",@"ndjson":@"NDJSON",
            @"http":@"HTTP",@"xml":@"XML",@"js":@"JavaScript",@"ts":@"TypeScript",@"vue":@"Vue",
            @"proto":@"Protocol Buffers",@"gdscript":@"GDScript",@"gd":@"GDScript",@"m":@"Objective-C"}];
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
static NSMutableAttributedString *paintRun(NSDictionary *run,NSRange range,NSMutableAttributedString *src){
    NSString *kind=run[@"kind"],*arg=run[@"arg"],*text=run[@"text"],*tone=run[@"tone"];
    CGFloat size=[run[@"size"] doubleValue];
    BOOL code=[kind isEqual:@"code"],inlineCode=[kind isEqual:@"inline"];
    BOOL alert=[kind isEqual:@"alert"];
    if(alert)text=text.capitalizedString;
    BOOL language=[kind isEqual:@"language"],bold=[run[@"bold"] boolValue];
    BOOL image=[kind isEqual:@"image"],diagram=[kind isEqual:@"diagram"],math=[kind isEqual:@"math"] || [kind isEqual:@"equation"];
    BOOL opening=language && range.location==openingFence;
    if(opening)text=[src.string substringWithRange:range];
    BOOL disclosure=[kind isEqual:@"details"];
    if(disclosure){
        BOOL open=arg.length>0;
        if([disclosures containsObject:@(range.location)])open=!open;
        text=[(open?@"▾  ":@"▸  ") stringByAppendingString:text];
        bold=YES;
    }
    if([kind isEqual:@"comment"]){
        bold=NO;
        [src addAttribute:NSForegroundColorAttributeName value:ink(@"muted") range:range];
    }else if([kind isEqual:@"hide"] || language || diagram || [kind isEqual:@"alert"] || [kind isEqual:@"task"] || math || size>16 || bold || [run[@"italic"] boolValue] || ![tone isEqual:@"ink"]){
        NSString *key=alert?tone:size>16?@"accent":language||bold||[run[@"italic"] boolValue]?@"violet":diagram||math?@"blue":tone;
        [src addAttribute:NSForegroundColorAttributeName value:ink(key) range:range];
        if(bold)[src addAttribute:NSFontAttributeName value:[NSFont monospacedSystemFontOfSize:14*zoom weight:NSFontWeightSemibold] range:range];
    }
    if([kind isEqual:@"html"] || disclosure || [kind isEqual:@"detailsEnd"])highlightCode(src,range,@"html");
    NSFont *font=code||inlineCode?mono(size):[NSFont systemFontOfSize:size*zoom weight:bold?NSFontWeightBold:NSFontWeightRegular];
    if(opening)font=mono(14);
    if(alert)font=[NSFont systemFontOfSize:15*zoom weight:NSFontWeightSemibold];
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
    if([kind isEqual:@"definition"])attrs[NSForegroundColorAttributeName]=ink(@"accent");
    if(inlineCode)attrs[NSBackgroundColorAttributeName]=ink(@"selected");
    if(code||language){
        NSMutableParagraphStyle *style=[attrs[NSParagraphStyleAttributeName] mutableCopy];
        style.firstLineHeadIndent=style.headIndent=12*zoom;
        if(code && [preferences[@"code_numbers"] boolValue])
            style.firstLineHeadIndent=style.headIndent=(30+8*MAX(1,[@([text componentsSeparatedByString:@"\n"].count) stringValue].length))*zoom;
        if(language){style.firstLineHeadIndent=18*zoom;style.paragraphSpacing=17*zoom;style.paragraphSpacingBefore=6*zoom;}
        if(code)style.tailIndent=-12*zoom;
        attrs[NSParagraphStyleAttributeName]=style;
    }
    if([kind isEqual:@"link"]) attrs[NSUnderlineStyleAttributeName]=@1;
    if([kind isEqual:@"footnote"]) attrs[NSSuperscriptAttributeName]=@1;
    NSMutableAttributedString *part=[[NSMutableAttributedString alloc] initWithString:text attributes:attrs];
    if((inlineCode || [kind isEqual:@"text"]) && text.length<=16 &&
       [text rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"⌘⇧⌥⌃"]].location==0){
        part=[keycaps(text) mutableCopy];
        [part addAttribute:@"FBShortcut" value:text range:NSMakeRange(0,1)];
    }
    if([kind isEqual:@"task"]){
        part=[taskBox([arg isEqual:@"yes"]) mutableCopy];
        NSMutableParagraphStyle *style=[attrs[NSParagraphStyleAttributeName] mutableCopy];
        style.headIndent=27*zoom;
        style.paragraphSpacing=10*zoom;
        [part addAttribute:NSParagraphStyleAttributeName value:style range:NSMakeRange(0,1)];
    }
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
        NSString *svg=run[@"rendered"];
        if(svg.length){
            // Use the live palette so changing themes needs no reparse. Only
            // substitute generated attribute values, never document labels.
            NSDictionary *roles=@{@"#111111":@"ink",@"#777777":@"muted",@"#eeeeee":@"selected",@"#ff0000":@"accent",@"#0000ff":@"blue",@"#00ff00":@"green",@"#ffff00":@"gold",@"#ff00ff":@"violet"};
            for(NSString *attr in @[@"fill",@"stroke"])for(NSString *placeholder in roles){
                NSString *from=[NSString stringWithFormat:@"%@='%@'",attr,placeholder];
                NSString *to=[NSString stringWithFormat:@"%@='%@'",attr,palette[roles[placeholder]]];
                svg=[svg stringByReplacingOccurrencesOfString:from withString:to];
            }
        }
        NSImage *im=image?documentPicture(arg):(svg.length?[[NSImage alloc] initWithData:data(svg)]:nil);
        if(im && im.size.width>0 && im.size.height>0){
            CGFloat maxw=MAX(40,pageScroll.contentSize.width-2*pageText.textContainerInset.width-(diagram?32:2));
            CGFloat scale=MIN(maxw/im.size.width,MIN(440/im.size.height,diagram?1.15*zoom:math?1.2*zoom:1));
            part=[picture(im,im.size.width*scale,im.size.height*scale,math?-3:0) mutableCopy];
            if(diagram || [kind isEqual:@"equation"]){
                NSMutableParagraphStyle *style=[NSMutableParagraphStyle new];
                style.alignment=NSTextAlignmentCenter;
                style.paragraphSpacingBefore=6*zoom;style.paragraphSpacing=9*zoom;
                [part addAttribute:NSParagraphStyleAttributeName value:style range:NSMakeRange(0,1)];
            }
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
    if(disclosure||(language&&!opening)||[kind isEqual:@"task"]||[kind isEqual:@"link"]||diagram||image||math){
        [part addAttributes:@{@"FBAction":@{@"kind":kind,@"arg":arg,@"range":[NSValue valueWithRange:range]},NSCursorAttributeName:NSCursor.pointingHandCursor}
                      range:NSMakeRange(0,part.length)];
    }
    return part;
}
// Each table cell is a TextKit paragraph. Let the layout manager wrap the
// content and compute row heights while retaining editable source ranges.
static void styleCell(NSMutableAttributedString *shown,NSUInteger start,NSTextTable *table,
                      NSArray *columns,NSUInteger row,NSUInteger col){
    if(start>=shown.length || col>=columns.count)return;
    NSTextTableBlock *block=[[NSTextTableBlock alloc] initWithTable:table startingRow:row rowSpan:1 startingColumn:col columnSpan:1];
    [block setWidth:8*zoom type:NSTextBlockValueTypeAbsolute forLayer:NSTextBlockLayerPadding];
    [block setWidth:1 type:NSTextBlockValueTypeAbsolute forLayer:NSTextBlockLayerBorder];
    [block setBorderColor:ink(@"line")];
    block.backgroundColor=ink(row==0?@"hover":row%2?@"paper":@"code");
    NSMutableParagraphStyle *style=[NSMutableParagraphStyle new];
    style.textBlocks=@[block];
    style.lineSpacing=2*zoom;
    NSString *spec=columns[col];
    style.alignment=[spec hasSuffix:@":"]?([spec hasPrefix:@":"]?NSTextAlignmentCenter:NSTextAlignmentRight):NSTextAlignmentLeft;
    [shown addAttribute:NSParagraphStyleAttributeName value:style range:NSMakeRange(start,shown.length-start)];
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
    NSUInteger expected=0;
    for(NSDictionary *run in page[@"runs"]) expected+=[run[@"n"] unsignedIntegerValue];
    if(expected!=sourceText.string.length)return;
    updating=YES;
    NSMutableAttributedString *src=[[NSMutableAttributedString alloc] initWithString:sourceText.string attributes:baseStyle(YES)];
    NSMutableAttributedString *shown=[NSMutableAttributedString new];
    NSMutableArray *cards=[NSMutableArray array];
    NSMutableDictionary *definitions=[NSMutableDictionary dictionary];
    NSMutableArray *references=[NSMutableArray array];
    NSUInteger cardStart=NSNotFound,alertStart=NSNotFound,fence=0;
    NSString *alertTone=@"muted",*alertKind=nil;
    ranges=[NSMutableData data];
    NSUInteger offset=0;
    NSTextTable *table=nil,*currentTable=nil;
    NSMutableArray *columns=nil;
    NSUInteger row=0,col=0,start=0;
    NSUInteger folded=0;
    for(NSDictionary *run in page[@"runs"]){
        NSString *kind=run[@"kind"];
        if(folded){
            // Still color the source, but never fetch media or add table
            // paragraphs for hidden runs. Keep the exact UTF-16 mapping.
            NSRange raw=NSMakeRange(offset,[run[@"n"] unsignedIntegerValue]);
            if([kind isEqual:@"details"])folded++;
            if([kind isEqual:@"detailsEnd"])folded--;
            if(raw.length){
                if(![kind isEqual:@"image"] && ![kind isEqual:@"diagram"])
                    paintRun(run,raw,src);
                TextSpan hidden={raw,NSMakeRange(shown.length,0)};
                [ranges appendBytes:&hidden length:sizeof(hidden)];
                offset+=raw.length;
            }
            continue;
        }
        if([kind isEqual:@"details"] && ([run[@"arg"] length]>0)==[disclosures containsObject:@(offset)])folded=1;
        if([kind isEqual:@"table"]){
            columns=[NSMutableArray array];
            for(NSString *piece in [run[@"arg"] componentsSeparatedByString:@"|"]){
                NSString *spec=[piece stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
                if(spec.length)[columns addObject:spec];
            }
            table=currentTable=[NSTextTable new];table.numberOfColumns=columns.count;table.collapsesBorders=YES;
            [table setContentWidth:100 type:NSTextBlockValueTypePercentage];
            start=shown.length;row=col=0;
            continue;
        }
        if([kind isEqual:@"row"]){table=currentTable;start=shown.length;continue;}
        if([kind isEqual:@"language"]){cardStart=shown.length;fence=offset;}
        if([kind isEqual:@"alert"] || [kind isEqual:@"quote"]){
            if(alertStart==NSNotFound){
                alertStart=shown.length;
                alertKind=[kind isEqual:@"alert"]?run[@"arg"]:nil;
                alertTone=alertKind?run[@"tone"]:@"muted";
            }
        }
        if([kind isEqual:@"quoteEnd"]){
            if(alertStart!=NSNotFound && shown.length>alertStart){
                NSRange quote=NSMakeRange(alertStart,shown.length-alertStart);
                NSMutableParagraphStyle *style=[baseStyle(NO)[NSParagraphStyleAttributeName] mutableCopy];
                style.headIndent=style.firstLineHeadIndent=(alertKind?41:16)*zoom;
                style.paragraphSpacing=(alertKind?3:5)*zoom;
                if(alertKind)style.tailIndent=-15*zoom;
                [shown addAttribute:NSParagraphStyleAttributeName value:style range:quote];
                NSMutableDictionary *card=[@{@"range":[NSValue valueWithRange:quote],@"tone":alertTone} mutableCopy];
                if(alertKind){
                    card[@"alert"]=alertKind;
                    card[@"icon"]=calloutSymbol(alertKind,alertTone);
                    // Reserve the outer padding on the first and last paragraphs
                    // only, including when a callout is just a title.
                    NSRange first=NSIntersectionRange(quote,[shown.string lineRangeForRange:NSMakeRange(alertStart,0)]);
                    NSRange last=NSIntersectionRange(quote,[shown.string lineRangeForRange:NSMakeRange(shown.length-1,0)]);
                    NSMutableParagraphStyle *heading=style.mutableCopy;
                    heading.paragraphSpacingBefore=10*zoom;
                    heading.paragraphSpacing=5*zoom;
                    if(NSEqualRanges(first,last))heading.paragraphSpacing=14*zoom;
                    else{
                        NSMutableParagraphStyle *ending=style.mutableCopy;
                        ending.paragraphSpacing=14*zoom;
                        [shown addAttribute:NSParagraphStyleAttributeName value:ending range:last];
                    }
                    [shown addAttribute:NSParagraphStyleAttributeName value:heading range:first];
                }
                [cards addObject:card];
            }
            alertStart=NSNotFound;
            continue;
        }
        NSRange raw=NSMakeRange(offset,[run[@"n"] unsignedIntegerValue]);
        NSDictionary *displayRun=run;
        if([kind isEqual:@"diagram"] && (fence==openingFence || fence==diagramDraft)){
            NSMutableDictionary *draft=run.mutableCopy;
            draft[@"kind"]=kind=@"code";draft[@"size"]=@14;
            displayRun=draft;
        }
        NSMutableAttributedString *part=paintRun(displayRun,raw,src);
        if(alertStart!=NSNotFound && alertKind && [kind isEqual:@"link"])
            [part addAttribute:NSForegroundColorAttributeName value:ink(alertTone) range:NSMakeRange(0,part.length)];
        if(!table && [kind isEqual:@"break"] && [shown.string hasSuffix:@"\n"]){
            // Keep the empty paragraph addressable, with a smaller inter-block gap.
            [part addAttribute:NSFontAttributeName value:[NSFont systemFontOfSize:10*zoom] range:NSMakeRange(0,part.length)];
        }
        TextSpan span={raw,NSMakeRange(shown.length,part.length)};
        [ranges appendBytes:&span length:sizeof(span)];
        if([kind isEqual:@"definition"]){
            NSRange line=[src.string lineRangeForRange:raw];
            NSUInteger start=NSMaxRange(raw)+1;
            NSString *note=[src.string substringWithRange:NSMakeRange(start,NSMaxRange(line)-start)];
            definitions[run[@"arg"]]=[note stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        }
        if([kind isEqual:@"footnote"])[references addObject:@[run[@"arg"],[NSValue valueWithRange:span.shown]]];
        [shown appendAttributedString:part];
        if(table && part.length && ([kind isEqual:@"cell"] || [kind isEqual:@"break"])){
            styleCell(shown,start,table,columns,row,col++);
            start=shown.length;
            if([kind isEqual:@"break"]){row++;col=0;table=nil;}
        }
        if(([kind isEqual:@"code"]||[kind isEqual:@"diagram"]) && cardStart!=NSNotFound){
            [cards addObject:@{@"range":[NSValue valueWithRange:NSMakeRange(cardStart,shown.length-cardStart)],@"copy":run[@"text"],@"lines":lineOffsets(run[@"text"]),
                @"source":[NSValue valueWithRange:raw],@"diagram":@([kind isEqual:@"diagram"]),@"fence":@(fence),@"opening":@(fence==openingFence),
                @"body":[NSValue valueWithRange:span.shown]}];
            cardStart=NSNotFound;
        }
        offset+=raw.length;
    }
    for(NSArray *reference in references){
        NSString *note=definitions[reference[0]];
        if(note.length)[shown addAttribute:NSToolTipAttributeName value:note range:[reference[1] rangeValue]];
    }
    NSRange selection=sourceText.selectedRange;
    [sourceText.textStorage beginEditing];
    [src enumerateAttributesInRange:NSMakeRange(0,src.length) options:0 usingBlock:^(NSDictionary *attrs,NSRange r,BOOL *stop){
        [sourceText.textStorage setAttributes:attrs range:r];
    }];
    [sourceText.textStorage endEditing];
    BOOL keepTop=[mode isEqual:@"split"] && pageScroll.contentView.bounds.origin.y==0;
    pageText.cards=cards;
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
