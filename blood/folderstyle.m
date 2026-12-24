@interface FolderGrid : NSView @end
@implementation FolderGrid
- (BOOL)isFlipped {return YES;}
@end
// Folder appearance belongs to FullBleed. Nothing is written into the folder.
static NSPopover *folderPopover;
static NSArray *folderColors(void){
    return @[@"",@"#ed6561",@"#e58a36",@"#d8ab21",@"#57b863",@"#38aeae",@"#548cde",@"#9762dc",@"#d3669b"];
}
static NSArray *folderIcons(void){
    return @[@"folder",@"tray",@"star",@"archivebox",@"briefcase",
        @"hammer",@"pencil.line",@"lightbulb",@"magnifyingglass",@"chevron.left.forwardslash.chevron.right",
        @"paintbrush",@"graduationcap",@"house",@"airplane",@"heart",
        @"music.note",@"photo",@"person",@"book",@"globe",
        @"tag",@"bookmark",@"clock",@"bubble.left",@"link"];
}
@interface FolderStyleController:NSViewController
@property NSString *path;
@end
@implementation FolderStyleController
- (void)choose:(NSButton *)button {
    NSMutableDictionary *style=[folderStyles[self.path] mutableCopy]?:[NSMutableDictionary dictionary];
    if(button.tag==-2){
        removeLocation(self.path);
        [folderPopover close];return;
    }else{
        if(button.tag==-1)[style removeAllObjects];
        else if(button.tag>=10)style[@"symbol"]=folderIcons()[button.tag-10];
        else if(button.tag)style[@"tint"]=folderColors()[button.tag];
        else [style removeObjectForKey:@"tint"];
        if(style.count)folderStyles[self.path]=style;
        else [folderStyles removeObjectForKey:self.path];
        [self renderChoices];
    }
    saveLocations();
    refreshFolder(NO);
}
- (void)renderChoices {
    self.view.subviews=@[];
    NSDictionary *style=folderStyles[self.path];
    NSString *tint=style[@"tint"]?:@"";
    NSColor *inkColor=tint.length?rgb(tint):NSColor.labelColor;
    NSString *selected=style[@"symbol"]?:([locations containsObject:self.path]?@"bookmark":@"folder");
    for(NSString *title in @[@"Color",@"Icon"]){
        NSTextField *label=[NSTextField labelWithString:title];
        label.font=[NSFont systemFontOfSize:12 weight:NSFontWeightSemibold];
        label.textColor=NSColor.secondaryLabelColor;
        label.frame=NSMakeRect(14,[title isEqual:@"Color"]?10:68,160,18);
        [self.view addSubview:label];
    }
    for(NSInteger i=0;i<folderColors().count;i++){
        NSString *value=folderColors()[i];
        NSButton *button=[NSButton buttonWithTitle:@"" target:self action:@selector(choose:)];
        button.bordered=NO;button.tag=i;button.wantsLayer=YES;
        button.frame=NSMakeRect(15+30*i,33,21,21);
        button.layer.cornerRadius=10.5;
        if(i)button.layer.backgroundColor=rgb(value).CGColor;
        else {button.layer.borderWidth=1;button.layer.borderColor=NSColor.tertiaryLabelColor.CGColor;}
        button.toolTip=@[@"Default",@"Red",@"Orange",@"Yellow",@"Green",@"Teal",@"Blue",@"Purple",@"Pink"][i];
        if([value isEqual:tint]){
            button.image=[NSImage imageWithSystemSymbolName:@"checkmark" accessibilityDescription:@"Selected"];
            button.contentTintColor=i?NSColor.whiteColor:NSColor.labelColor;
        }
        [self.view addSubview:button];
    }
    for(NSInteger i=0;i<folderIcons().count;i++){
        NSString *name=folderIcons()[i];
        NSImage *image=[NSImage imageWithSystemSymbolName:name accessibilityDescription:name];
        if(!image)continue;
        NSButton *button=[NSButton buttonWithImage:image target:self action:@selector(choose:)];
        button.frame=NSMakeRect(19+i%5*52,90+i/5*36,38,34);
        button.tag=10+i;button.bordered=NO;button.contentTintColor=inkColor;
        if([name isEqual:selected]){
            button.wantsLayer=YES;button.layer.cornerRadius=7;
            button.layer.backgroundColor=[inkColor colorWithAlphaComponent:.16].CGColor;
        }
        [self.view addSubview:button];
    }
    BOOL root=[locations containsObject:self.path];
    for(NSInteger i=0;i<=(root?1:0);i++){
        NSButton *button=[NSButton buttonWithTitle:i?@"Remove from Sidebar":@"Reset" target:self action:@selector(choose:)];
        button.tag=-1-i;button.bordered=NO;
        button.frame=NSMakeRect(i?102:10,276,i?178:root?80:270,28);
        [self.view addSubview:button];
    }
}
@end
static void showFolderStyle(NSString *path){
    [folderPopover close];
    FolderStyleController *controller=[FolderStyleController new];
    controller.path=path;
    controller.view=[[FolderGrid alloc] initWithFrame:NSMakeRect(0,0,291,312)];
    [controller renderChoices];
    folderPopover=[NSPopover new];folderPopover.behavior=NSPopoverBehaviorTransient;
    folderPopover.contentViewController=controller;
    NSPoint p=[window.contentView convertPoint:window.mouseLocationOutsideOfEventStream fromView:nil];
    [folderPopover showRelativeToRect:NSMakeRect(leftInset-4,p.y-8,4,16) ofView:window.contentView preferredEdge:NSMaxXEdge];
}
