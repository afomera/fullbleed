// Borrowed TextKit objects are consumed synchronously by Blood.
#include "images.m"
static NSDictionary *icons;
static NSData *figurePalette;
static NSImage *badge(NSString *key){
    NSString *name=key.lowercaseString;
    if([@[@"text",@"txt",@"plaintext"] containsObject:name])return symbol(@"text.alignleft",@"Plain Text");
    if([name isEqual:@"blood"])return calloutSymbol(@"drop.fill",@"Blood",@"accent");
    if([name isEqual:@"mermaid"] && !icons[name])return calloutSymbol(@"point.3.connected.trianglepath.dotted",@"Mermaid",@"accent");
    NSImage *icon=icons[name]?[[NSImage alloc] initWithData:data(icons[name])]:nil;
    return icon?:symbol(@"chevron.left.forwardslash.chevron.right",name);
}
static NSDictionary *languageIndex(void){
    static NSDictionary *catalog;
    extern Key fullbleed_language_catalog(STR(input));
    if(!catalog)catalog=bloodJSON(fullbleed_language_catalog(FB_TEXT(syntaxRuns(@":languages",@""))));
    return catalog;
}
static NSArray *languageCatalog(void){return languageIndex()[@"rows"];}
static NSString *languageTitle(NSString *key){return languageIndex()[@"titles"][key.lowercaseString]?:key.capitalizedString;}
NSString *fullbleed_language_title(NSString *key){return languageTitle(key);}
NSImage *fullbleed_badge(NSString *key){return badge(key);}
NSColor *fullbleed_rgb(NSString *hex){return rgb(hex);}
NSFont *fullbleed_font(double size,double weight,bool fixed,bool italic){
    NSFont *font=fixed?[NSFont monospacedSystemFontOfSize:size weight:weight]:[NSFont systemFontOfSize:size weight:weight];
    return italic?[NSFontManager.sharedFontManager convertFont:font toHaveTrait:NSItalicFontMask]:font;
}
NSMutableDictionary *fullbleed_attrs(NSFont *font,NSColor *color,NSColor *bg,NSParagraphStyle *style,NSString *tip,bool under,bool strike,int64_t script){
    NSMutableDictionary *attrs=[NSMutableDictionary dictionary];
    if(font)attrs[NSFontAttributeName]=font;
    if(color)attrs[NSForegroundColorAttributeName]=color;
    if(bg)attrs[NSBackgroundColorAttributeName]=bg;
    if(style)attrs[NSParagraphStyleAttributeName]=style;
    if(tip)attrs[NSToolTipAttributeName]=tip;
    if(under)attrs[NSUnderlineStyleAttributeName]=@1;
    if(strike)attrs[NSStrikethroughStyleAttributeName]=@1;
    if(script)attrs[NSSuperscriptAttributeName]=@(script);
    return attrs;
}
void fullbleed_append(NSMutableAttributedString *target,NSString *text,NSDictionary *attrs){
    [target appendAttributedString:[[NSAttributedString alloc] initWithString:text attributes:attrs]];
}
void fullbleed_attach(NSMutableAttributedString *target,NSImage *image,double width,double height,double y,NSString *shortcut){
    NSTextAttachment *a=[NSTextAttachment new];
    a.image=image;
    a.bounds=NSMakeRect(0,y,width,height);
    [target appendAttributedString:[NSAttributedString attributedStringWithAttachment:a]];
    if(shortcut)[target addAttribute:@"FBShortcut" value:shortcut range:NSMakeRange(target.length-1,1)];
}
NSImage *fullbleed_keycap(NSString *label,NSDictionary *attrs,double width,double y){
    return [NSImage imageWithSize:NSMakeSize(width,23) flipped:YES drawingHandler:^BOOL(NSRect rect){
        extern void fullbleed_draw_keycap(NSString *,NSDictionary *,double,double);
        fullbleed_draw_keycap(label,attrs,width,y);
        return YES;
    }];
}
NSImage *fullbleed_svg(STR(bytes)){return [[NSImage alloc] initWithData:[NSData dataWithBytes:bytes length:bytesLen]];}
NSImage *fullbleed_photo(NSMutableAttributedString *target,NSString *src,NSString *alt,NSMutableDictionary *attrs){
    FBPictureSlot result={0};
    documentPicture(&result,src,alt,NO);
    if(result.remote)attrs[NSForegroundColorAttributeName]=ink(@"blue");
    if(!result.image)fullbleed_append(target,result.label?:alt,attrs);
    return result.image;
}
void fullbleed_highlight(NSMutableAttributedString *target,NSRange range,NSString *lang,bool diff){
    NSString *text=[target.string substringWithRange:range];
    for(NSArray *r in json(data(syntaxRuns(lang,text)))){
        NSRange part=NSMakeRange([r[0] unsignedIntegerValue],[r[1] unsignedIntegerValue]);
        if(NSMaxRange(part)>range.length)continue;
        part.location+=range.location;
        NSColor *color=ink(r[2]);
        [target addAttribute:NSForegroundColorAttributeName value:color range:part];
        if(diff && ([r[2] isEqual:@"green"] || [r[2] isEqual:@"accent"]))
            [target addAttribute:NSBackgroundColorAttributeName value:[color colorWithAlphaComponent:.13] range:part];
    }
}
NSMutableParagraphStyle *fullbleed_paragraph(void){
    NSMutableParagraphStyle *style=[NSMutableParagraphStyle new];
    style.tabStops=@[];
    return style;
}
void fullbleed_set_paragraph(NSMutableAttributedString *target,NSParagraphStyle *style,NSRange range){
    [target addAttribute:NSParagraphStyleAttributeName value:style range:range];
}
NSMutableParagraphStyle *fullbleed_cell(Key row,Key col,Key columns,NSColor *color){
    static NSTextTable *table;
    if(!row && !col){
        table=[NSTextTable new];
        table.numberOfColumns=columns;
        table.collapsesBorders=YES;
        [table setContentWidth:100 type:NSTextBlockValueTypePercentage];
    }
    NSTextTableBlock *block=[[NSTextTableBlock alloc] initWithTable:table startingRow:row rowSpan:1 startingColumn:col columnSpan:1];
    [block setWidth:8*zoom type:NSTextBlockValueTypeAbsolute forLayer:NSTextBlockLayerPadding];
    [block setWidth:1 type:NSTextBlockValueTypeAbsolute forLayer:NSTextBlockLayerBorder];
    [block setBorderColor:ink(@"line")];
    block.backgroundColor=color;
    NSMutableParagraphStyle *style=[NSMutableParagraphStyle new];
    style.textBlocks=@[block];
    return style;
}
void fullbleed_action(NSMutableAttributedString *target,NSRange range,STR(payload)){
    [target addAttributes:@{@"FBAction":json(data(READ(payload))),NSCursorAttributeName:NSCursor.pointingHandCursor} range:range];
}
void fullbleed_card(NSMutableArray *cards,STR(payload),NSRange r,NSRange source,NSRange body,NSString *code,bool opening){
    NSMutableDictionary *card=[json(data(READ(payload))) mutableCopy];
    card[@"range"]=[NSValue valueWithRange:r];
    if([card[@"alert"] length])card[@"icon"]=calloutSymbol(card[@"symbol"],card[@"alert"],card[@"tone"]);
    else [card removeObjectForKey:@"alert"];
    if(code){
        card[@"copy"]=code;
        card[@"lines"]=lineOffsets(textUnits(code));
        card[@"source"]=[NSValue valueWithRange:source];
        card[@"body"]=[NSValue valueWithRange:body];
        card[@"opening"]=@(opening);
    }else [card removeObjectForKey:@"fence"];
    [cards addObject:card];
}
void fullbleed_mapping(const Key *runs,size_t n,const Key *blocks,size_t count){
    ranges=[NSMutableData dataWithBytes:runs length:n*sizeof(Key)];
    fences=[NSMutableData dataWithBytes:blocks length:count*sizeof(Key)];
}
void fullbleed_typing(NSDictionary *source,NSDictionary *preview){
    sourceText.typingAttributes=source;
    pageText.typingAttributes=preview;
}
static void setEditorInsets(NSAttributedString *shown){
    extern void fullbleed_editor_insets(NativeText *,NativeText *,double,double,NSFont *);
    NSFont *first=shown.length && [mode isEqual:@"split"]?[shown attribute:NSFontAttributeName atIndex:0 effectiveRange:NULL]:nil;
    fullbleed_editor_insets(sourceText,pageText,gutterWidth(),zoom,first);
}
static void drawPage(void){
    if(!page || sourceText.hasMarkedText || pageText.hasMarkedText)return;
    if(!figurePalette)figurePalette=[NSJSONSerialization dataWithJSONObject:palette options:0 error:nil];
    updating=YES;
    NSRange selection=sourceText.selectedRange;
    BOOL keepTop=[mode isEqual:@"split"] && pageScroll.contentView.bounds.origin.y==0;
    NSMutableAttributedString *shown=[NSMutableAttributedString new];
    NSMutableArray *cards=[NSMutableArray array];
    extern bool fullbleed_typeset(STR(input),STR(colors),Key,NSTextStorage *,NSMutableAttributedString *,NSMutableArray *,Key,Key,double,double,bool);
    [sourceText.textStorage beginEditing];
    bool drawn=fullbleed_typeset(page.bytes,page.length,figurePalette.bytes,figurePalette.length,generation.unsignedLongLongValue,
        sourceText.textStorage,shown,cards,visualDraft[HeaderOffset],visualDraft[DiagramOffset],
        pageScroll.contentSize.width-2*pageText.textContainerInset.width,zoom,[preferences[@"code_numbers"] boolValue]);
    [sourceText.textStorage endEditing];
    if(drawn){
        pageText.cards=cards;
        setEditorInsets(shown);
        [pageText.textStorage setAttributedString:shown];
        sourceText.selectedRange=safeRange(selection,sourceText.string.length);
        if(visual())pageText.selectedRange=safeRange(mapped(selection,NO),shown.length);
        if(keepTop && pageScroll.contentView.bounds.origin.y!=0)[pageScroll.contentView scrollToPoint:NSZeroPoint];
        [sourceText setNeedsDisplay:YES];
    }
    updating=NO;
    updatePickerAnchor();
}
