// Borrowed TextKit objects are consumed synchronously by Blood.
#include "images.m"
static NSData *figurePalette;
typedef struct {__unsafe_unretained NSString *font,*foreground,*background,*paragraph,*tip,*under,*strike,*script,*cursor,*attachment,*kern;} AttributeKeys;
AttributeKeys fullbleed_attribute_keys(void){
    return (AttributeKeys){NSFontAttributeName,NSForegroundColorAttributeName,NSBackgroundColorAttributeName,NSParagraphStyleAttributeName,
        NSToolTipAttributeName,NSUnderlineStyleAttributeName,NSStrikethroughStyleAttributeName,NSSuperscriptAttributeName,
        NSCursorAttributeName,NSAttachmentAttributeName,NSKernAttributeName};
}
NSImage *fullbleed_keycap(NSString *label,NSDictionary *attrs,double width,double y){
    return [NSImage imageWithSize:NSMakeSize(width,23) flipped:YES drawingHandler:^BOOL(NSRect rect){
        extern void fullbleed_draw_keycap(NSString *,NSDictionary *,double,double);
        fullbleed_draw_keycap(label,attrs,width,y);
        return YES;
    }];
}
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
