// One keycap per shortcut, including multi-modifier combinations like ⇧⌘S.
static NSAttributedString *keycaps(NSString *shortcut){
    NSString *label=[shortcut stringByReplacingOccurrencesOfString:@" " withString:@""];
    NSDictionary *style=@{NSFontAttributeName:[NSFont systemFontOfSize:13 weight:NSFontWeightMedium],
        NSKernAttributeName:@1,NSForegroundColorAttributeName:ink(@"ink")};
    NSColor *fill=ink(@"hover"),*border=[ink(@"muted") colorWithAlphaComponent:.46];
    NSSize size=[label sizeWithAttributes:style];
    CGFloat width=ceil(size.width)+16;
    NSImage *image=[NSImage imageWithSize:NSMakeSize(width,23) flipped:YES drawingHandler:^BOOL(NSRect rect){
        NSBezierPath *cap=[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(1,1,width-2,20) xRadius:5 yRadius:5];
        [fill setFill];[cap fill];[border setStroke];[cap stroke];
        [label drawAtPoint:NSMakePoint(8,round(11-size.height/2)) withAttributes:style];
        return YES;
    }];
    image.accessibilityDescription=shortcut;
    return picture(image,width*zoom,23*zoom,-5.5*zoom);
}
