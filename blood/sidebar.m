// The edge overlays the Blood sidebar and the TextKit pane, so dragging
// continues to work as the pointer crosses between the two views.
@interface SidebarEdge : NSView
@property BOOL right;
@property CGFloat offset;
@property NSInteger width;
@end
static SidebarEdge *sidebarEdge,*outlineEdge;
@implementation SidebarEdge
- (void)resetCursorRects {[self addCursorRect:self.bounds cursor:NSCursor.resizeLeftRightCursor];}
- (void)resizeTo:(CGFloat)width {
    self.width=round(MAX(184,MIN(width,window.contentView.bounds.size.width-440-(self.right?leftInset:rightInset))));
    enqueue(@{@"op":self.right?@"outlineWidth":@"sidebarWidth",@"line":@(self.width)});
}
- (CGFloat)pointer:(NSEvent *)event {
    return self.right?window.contentView.bounds.size.width-event.locationInWindow.x:event.locationInWindow.x;
}
- (void)mouseDown:(NSEvent *)event {
    self.width=self.right?rightInset:leftInset;
    self.offset=[self pointer:event]-self.width;
    if(event.clickCount==2)[self resizeTo:240];
}
- (void)mouseDragged:(NSEvent *)event {
    [self resizeTo:[self pointer:event]-self.offset];
}
- (void)mouseUp:(NSEvent *)event {
    if(!testing)[defaults setInteger:self.width forKey:self.right?@"OutlineWidth":@"SidebarWidth"];
    drawPage();
}
@end

static NSMutableArray<NSString *> *locations;
static NSMutableSet<NSString *> *expandedFolders;
static NSMutableDictionary *folderStyles;
static NSUInteger folderRevision;
static void loadLocations(void){
    locations=[NSMutableArray arrayWithArray:testing?@[]:[defaults stringArrayForKey:@"Locations"]?:@[]];
    expandedFolders=[NSMutableSet setWithArray:locations];
    folderStyles=[NSMutableDictionary dictionaryWithDictionary:testing?@{}:[defaults dictionaryForKey:@"FolderStyles"]?:@{}];
}
static void saveLocations(void){
    if(testing)return;
    [defaults setObject:locations forKey:@"Locations"];
    [defaults setObject:folderStyles forKey:@"FolderStyles"];
}
static NSDictionary *fileRow(NSURL *url,NSUInteger depth,NSString *tint){
    NSString *ext=url.pathExtension.lowercaseString;
    UTType *type=ext.length?[UTType typeWithFilenameExtension:ext]:nil;
    BOOL markdown=[@[@"md",@"markdown",@"mdown",@"mkd",@"mkdn",@"mdx",@"mdwn",@"mdtxt",@"mdtext",@"qmd",@"rmd"] containsObject:ext];
    BOOL text=markdown || [type conformsToType:UTTypePlainText] || [type conformsToType:UTTypeSourceCode] ||
              [@[@"txt",@"text",@"json",@"csv",@"toml",@"yaml",@"yml",@"blood",@"rst",@"log"] containsObject:ext] ||
              [@[@"readme",@"license",@"changelog",@"makefile"] containsObject:url.lastPathComponent.lowercaseString];
    NSString *icon=markdown?@"doc.text":[type conformsToType:UTTypeImage]?@"photo":
        [type conformsToType:UTTypeSourceCode]?@"chevron.left.forwardslash.chevron.right":
        [type conformsToType:UTTypeAudio]?@"music.note":[type conformsToType:UTTypeMovie]?@"film":
        [ext isEqual:@"pdf"]?@"doc.richtext":text?@"doc.plaintext":@"doc";
    return @{@"path":url.path,@"depth":@(depth),@"tint":tint,@"symbol":icon,@"reveal":text?@NO:@YES};
}
// Enumerate expanded directories only. No document contents are needed.
static void listFolder(NSURL *folder,NSSet *expanded,NSDictionary *styles,NSString *inherited,NSUInteger depth,NSMutableArray *rows){
    BOOL open=[expanded containsObject:folder.path];
    NSDictionary *style=styles[folder.path];
    NSString *tint=style[@"tint"]?:inherited;
    NSMutableDictionary *row=[@{@"path":folder.path,@"depth":@(depth),@"folder":@YES,@"expanded":@(open),
        @"symbol":style[@"symbol"]?:(depth?@"folder":@"bookmark"),@"tint":tint} mutableCopy];
    [rows addObject:row];
    if(!open)return;
    NSArray *keys=@[NSURLIsDirectoryKey,NSURLIsSymbolicLinkKey,NSURLIsPackageKey,NSURLIsRegularFileKey];
    NSArray *children=[NSFileManager.defaultManager contentsOfDirectoryAtURL:folder includingPropertiesForKeys:keys options:NSDirectoryEnumerationSkipsHiddenFiles error:nil];
    if(!children){row[@"symbol"]=@"exclamationmark.triangle";return;}
    NSMutableArray *dirs=[NSMutableArray array],*files=[NSMutableArray array];
    for(NSURL *url in children){
        NSDictionary *info=[url resourceValuesForKeys:keys error:nil];
        if([info[NSURLIsDirectoryKey] boolValue] && ![info[NSURLIsSymbolicLinkKey] boolValue] && ![info[NSURLIsPackageKey] boolValue])
            [dirs addObject:url];
        else [files addObject:url];
    }
    for(NSMutableArray *group in @[dirs,files]){
        [group sortUsingComparator:^NSComparisonResult(NSURL *a,NSURL *b){
            return [a.lastPathComponent localizedStandardCompare:b.lastPathComponent];
        }];
        for(NSURL *url in group){
            if(group==dirs)listFolder(url,expanded,styles,tint,depth+1,rows);
            else [rows addObject:fileRow(url,depth+1,tint)];
        }
    }
}
static void refreshFolder(BOOL reveal){
    NSArray *roots=locations.copy;
    NSSet *expanded=expandedFolders.copy;
    NSDictionary *styles=folderStyles.copy;
    NSUInteger revision=++folderRevision;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^{
        NSMutableArray *rows=[NSMutableArray array];
        for(NSString *path in roots)listFolder([NSURL fileURLWithPath:path isDirectory:YES],expanded,styles,@"",0,rows);
        dispatch_async(dispatch_get_main_queue(),^{
            if(revision!=folderRevision)return;
            enqueue(@{@"op":reveal?@"folderOpened":@"folderUpdated",@"entries":rows});
        });
    });
}
static void browseFolder(NSURL *root){
    if(![locations containsObject:root.path])[locations addObject:root.path];
    [expandedFolders addObject:root.path];
    saveLocations();
    refreshFolder(YES);
}
static void removeLocation(NSString *path){
    [locations removeObject:path];
    [expandedFolders removeObject:path];
    saveLocations();refreshFolder(NO);
}
#include "folderstyle.m"

@interface FolderMenu : NSMenu
@end
@implementation FolderMenu
- (void)chooseItem:(NSMenuItem *)item {
    NSString *path=item.representedObject;
    if(item.tag==1)showFolderStyle(path);
    else if(item.tag==2)removeLocation(path);
    else [NSWorkspace.sharedWorkspace activateFileViewerSelectingURLs:@[[NSURL fileURLWithPath:path]]];
}
- (void)addChoice:(NSString *)title tag:(NSInteger)tag path:(NSString *)path {
    NSMenuItem *item=[self addItemWithTitle:title action:@selector(chooseItem:) keyEquivalent:@""];
    item.tag=tag;item.representedObject=path;item.target=self;
}
@end
static FolderMenu *sidebarMenu(NSString *path,BOOL directory){
    FolderMenu *menu=[FolderMenu new];
    if(directory)[menu addChoice:@"Color and Icon…" tag:1 path:path];
    [menu addChoice:@"Show in Finder" tag:0 path:path];
    if([locations containsObject:path]){
        [menu addItem:NSMenuItem.separatorItem];
        [menu addChoice:@"Remove from Sidebar" tag:2 path:path];
    }
    return menu;
}
static NSPoint contextPoint;
static void folderCommand(NSString *op,NSString *path){
    if([op isEqual:@"openFolder"]){
        NSOpenPanel *panel=NSOpenPanel.openPanel;
        panel.canChooseFiles=NO;panel.canChooseDirectories=YES;panel.prompt=@"Add Folder";
        if(panel.runModal==NSModalResponseOK)browseFolder(panel.URL);
    }else if([op isEqual:@"contextFolder"] || [op isEqual:@"contextFile"]){
        [sidebarMenu(path,[op isEqual:@"contextFolder"]) popUpMenuPositioningItem:nil atLocation:contextPoint inView:window.contentView];
    }else if([op isEqual:@"revealFile"]){
        [NSWorkspace.sharedWorkspace activateFileViewerSelectingURLs:@[[NSURL fileURLWithPath:path]]];
    }else if([op isEqual:@"styleFolder"]){
        showFolderStyle(path);
    }else{
        if([op isEqual:@"toggleFolder"]){
            if([expandedFolders containsObject:path])[expandedFolders removeObject:path];
            else [expandedFolders addObject:path];
        }
        refreshFolder(NO);
    }
}
