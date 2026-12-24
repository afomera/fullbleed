// Appearance is a sidebar preference. Never touch the folder on disk.
static void saveFolderAppearance(NSDictionary *choice){
    NSString *path=choice[@"path"];
    NSDictionary *style=choice[@"style"];
    if(!path.length)return;
    if([style[@"symbol"] length] || [style[@"tint"] length])folderStyles[path]=style;
    else [folderStyles removeObjectForKey:path];
    saveLocations();
    refreshFolder(NO);
}
static void showFolderStyle(NSString *path){
    dismissQuick();
    NSPoint p=[window.contentView convertPoint:window.mouseLocationOutsideOfEventStream fromView:nil];
    if(testing)p.y=NSHeight(window.contentView.bounds)-256;
    enqueue(@{@"op":@"popover",@"popup":@{@"kind":@"folder",@"path":path,@"style":folderStyles[path]?:@{},
        @"root":@([locations containsObject:path]),@"x":@(leftInset+5),@"y":@(NSHeight(window.contentView.bounds)-p.y-156)}});
}
