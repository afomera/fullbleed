// Borrowed TextKit objects are consumed synchronously by Blood.
#include "images.m"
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
