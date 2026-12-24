// Borrowed TextKit objects are consumed synchronously by Blood.
#include "images.m"
static NSDictionary *icons;
static NSData *figurePalette;
static NSImage *badge(NSString *key){
    NSString *name=key.lowercaseString;
    if([@[@"text",@"txt",@"plaintext"] containsObject:name])return fullbleed_symbol(@"text.alignleft",@"Plain Text");
    if([name isEqual:@"blood"])return fullbleed_icon(@"drop.fill",@"Blood",@"accent");
    if([name isEqual:@"mermaid"] && !icons[name])return fullbleed_icon(@"point.3.connected.trianglepath.dotted",@"Mermaid",@"accent");
    NSImage *icon=icons[name]?[[NSImage alloc] initWithData:data(icons[name])]:nil;
    return icon?:fullbleed_symbol(@"chevron.left.forwardslash.chevron.right",name);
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
typedef struct {__unsafe_unretained NSString *font,*foreground,*background,*paragraph,*tip,*under,*strike,*script;} AttributeKeys;
AttributeKeys fullbleed_attribute_keys(void){
    return (AttributeKeys){NSFontAttributeName,NSForegroundColorAttributeName,NSBackgroundColorAttributeName,NSParagraphStyleAttributeName,
        NSToolTipAttributeName,NSUnderlineStyleAttributeName,NSStrikethroughStyleAttributeName,NSSuperscriptAttributeName};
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
NSArray *fullbleed_tokens(NSString *lang,NSString *text){return json(data(syntaxRuns(lang,text)));}
NSMutableParagraphStyle *fullbleed_paragraph(void){
    NSMutableParagraphStyle *style=[NSMutableParagraphStyle new];
    style.tabStops=@[];
    return style;
}
NSTextTable *fullbleed_table(void){return [NSTextTable new];}
NSTextTableBlock *fullbleed_block(NSTextTable *table,Key row,Key col){
    return [[NSTextTableBlock alloc] initWithTable:table startingRow:row rowSpan:1 startingColumn:col columnSpan:1];
}
void fullbleed_action(NSMutableAttributedString *target,NSRange range,STR(payload)){
    [target addAttributes:@{@"FBAction":json(data(READ(payload))),NSCursorAttributeName:NSCursor.pointingHandCursor} range:range];
}
NSMutableDictionary *fullbleed_record(STR(payload)){return [json(data(READ(payload))) mutableCopy];}
void fullbleed_mapping(const Key *runs,size_t n,const Key *blocks,size_t count){
    ranges=[NSMutableData dataWithBytes:runs length:n*sizeof(Key)];
    fences=[NSMutableData dataWithBytes:blocks length:count*sizeof(Key)];
}
NSRange fullbleed_preview_range(NSRange source){return mapped(source,NO);}
static void setEditorInsets(NSAttributedString *shown){
    extern void fullbleed_editor_insets(NativeText *,NativeText *,double,double,NSFont *);
    NSFont *first=shown.length && [mode isEqual:@"split"]?[shown attribute:NSFontAttributeName atIndex:0 effectiveRange:NULL]:nil;
    fullbleed_editor_insets(sourceText,pageText,gutterWidth(),zoom,first);
}
void fullbleed_insets(NSAttributedString *shown){setEditorInsets(shown);}
static void drawPage(void){
    if(!page || sourceText.hasMarkedText || pageText.hasMarkedText)return;
    if(!figurePalette)figurePalette=[NSJSONSerialization dataWithJSONObject:palette options:0 error:nil];
    updating=YES;
    extern void fullbleed_typeset(STR(input),STR(colors),NSMutableAttributedString *,NSMutableArray *,Key,Key,double,bool,bool,bool);
    fullbleed_typeset(page.bytes,page.length,figurePalette.bytes,figurePalette.length,[NSMutableAttributedString new],[NSMutableArray array],
        visualDraft[HeaderOffset],visualDraft[DiagramOffset],zoom,[preferences[@"code_numbers"] boolValue],[mode isEqual:@"split"],visual());
    updating=NO;
    updatePickerAnchor();
}
