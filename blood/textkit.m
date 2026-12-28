// Borrowed TextKit objects are consumed synchronously by Blood.
#include "images.m"
typedef struct {__unsafe_unretained NSString *font,*foreground,*background,*paragraph,*tip,*under,*strike,*script,*cursor,*attachment,*kern,*writing;} AttributeKeys;
AttributeKeys fullbleed_attribute_keys(void){
    return (AttributeKeys){NSFontAttributeName,NSForegroundColorAttributeName,NSBackgroundColorAttributeName,NSParagraphStyleAttributeName,
        NSToolTipAttributeName,NSUnderlineStyleAttributeName,NSStrikethroughStyleAttributeName,NSSuperscriptAttributeName,
        NSCursorAttributeName,NSAttachmentAttributeName,NSKernAttributeName,NSWritingDirectionAttributeName};
}
// TextKit normally places each block after the previous glyph run, even
// if the starting column is reversed. Pin it to its equal-width column.
@interface FullBleedTable : NSTextTable
@end
@implementation FullBleedTable
- (NSRect)rectForBlock:(NSTextTableBlock *)block layoutAtPoint:(NSPoint)point inRect:(NSRect)bounds textContainer:(NSTextContainer *)container characterRange:(NSRange)range {
    NSRect box=[super rectForBlock:block layoutAtPoint:point inRect:bounds textContainer:container characterRange:range];
    if(self.numberOfColumns) box.origin.x=NSMinX(bounds)+(block.startingColumn+0.5)*NSWidth(bounds)/self.numberOfColumns-NSWidth(box)*0.5;
    return box;
}
@end
NSImage *fullbleed_keycap(NSString *label,NSDictionary *attrs,double width,double y){
    return [NSImage imageWithSize:NSMakeSize(width,23) flipped:YES drawingHandler:^BOOL(NSRect rect){
        extern void fullbleed_draw_keycap(NSString *,NSDictionary *,double,double);
        fullbleed_draw_keycap(label,attrs,width,y);
        return YES;
    }];
}
void fullbleed_mapping(NSData *runs,NSData *blocks){ranges=runs;fences=blocks;}
extern NSRange fullbleed_map_range(const Key *,size_t,const Key *,size_t,NSRange);
NSRange fullbleed_preview_range(NSRange source){return fullbleed_map_range(DISPLAY_SPANS,source);}
