// Repeatable main-thread cost of stepping both native clip views, including
// painting. This measures CPU work, not trackpad latency or display frame rate.
static void scrollBenchmark(void){
    CGFloat extent=pageText.frame.size.height-pageScroll.contentSize.height;
    if(!pageReady || extent<=0){fprintf(stderr,"TEST FAIL no scrollable preview\n");return;}
    fprintf(stderr,"SCROLL %lu blocks, %.0f pt, responsive=%d layers=%d\n",(unsigned long)pageText.cards.count,extent,NativeText.isCompatibleWithResponsiveScrolling,pageText.wantsLayer);
    NSBitmapImageRep *preview=[pageText bitmapImageRepForCachingDisplayInRect:pageText.visibleRect];
    NSBitmapImageRep *editor=[sourceText bitmapImageRepForCachingDisplayInRect:sourceText.visibleRect];
    for(int sync=0;sync<=1;sync++){
        NSMutableDictionary *prefs=preferences.mutableCopy;prefs[@"sync"]=@(sync);preferences=prefs;
        [pageScroll.contentView scrollToPoint:NSZeroPoint];
        [sourceScroll.contentView scrollToPoint:NSZeroPoint];
        NSMutableArray *times=[NSMutableArray array];
        int drift=0;
        for(int i=0;i<120;i++)@autoreleasepool{
            CGFloat y=round((i<60?i:119-i)*MIN(98,extent/60));
            CFTimeInterval start=CACurrentMediaTime();
            [pageScroll.contentView scrollToPoint:NSMakePoint(0,y)];
            [pageText cacheDisplayInRect:pageText.visibleRect toBitmapImageRep:preview];
            if(sync)[sourceText cacheDisplayInRect:sourceText.visibleRect toBitmapImageRep:editor];
            [times addObject:@((CACurrentMediaTime()-start)*1000)];
            if(fabs(pageScroll.contentView.bounds.origin.y-y)>1)drift++;
        }
        [times sortUsingSelector:@selector(compare:)];
        fprintf(stderr,"SCROLL sync=%d median=%.2fms p95=%.2fms max=%.2fms drift=%d\n",sync,[times[60] doubleValue],[times[114] doubleValue],[times.lastObject doubleValue],drift);
        if(drift || sourceScroll.contentView.bounds.origin.y>1){fprintf(stderr,"TEST FAIL drift\n");return;}
    }
    fprintf(stderr,"TEST PASS\n");
}
