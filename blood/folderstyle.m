@interface FolderGrid : NSView @end
@implementation FolderGrid
- (BOOL)isFlipped {return YES;}
@end
// Folder appearance belongs to FullBleed. Nothing is written into the folder.
static NSPopover *folderPopover;
extern Key fullbleed_folder_choices(const void *,size_t,bool,int64_t);
static id folderPlan(NSString *path,NSInteger tag){
    NSData *raw=[NSJSONSerialization dataWithJSONObject:folderStyles[path]?:@{} options:0 error:nil];
    return bloodJSON(fullbleed_folder_choices(raw.bytes,raw.length,[locations containsObject:path],tag));
}
#ifdef FULLBLEED_UI_TESTS
static NSArray *folderColors(void){return [folderPlan(@"",-3) valueForKey:@"color"];}
#endif
@interface FolderStyleController:NSViewController
@property NSString *path;
@end
@implementation FolderStyleController
- (void)choose:(NSButton *)button {
    if(button.tag==-2){removeLocation(self.path);[folderPopover close];return;}
    NSMutableDictionary *style=[folderPlan(self.path,button.tag) mutableCopy];
    if(!style)return;
    for(NSString *key in style.allKeys)if(![style[key] length])[style removeObjectForKey:key];
    if(style.count)folderStyles[self.path]=style;
    else [folderStyles removeObjectForKey:self.path];
    [self renderChoices];
    saveLocations();
    refreshFolder(NO);
}
- (void)renderChoices {
    self.view.subviews=@[];
    NSString *tint=folderStyles[self.path][@"tint"];
    NSColor *inkColor=tint.length?rgb(tint):NSColor.labelColor;
    for(NSString *title in @[@"Color",@"Icon"]){
        NSTextField *label=[NSTextField labelWithString:title];
        label.font=[NSFont systemFontOfSize:12 weight:NSFontWeightSemibold];
        label.textColor=NSColor.secondaryLabelColor;
        label.frame=NSMakeRect(14,[title isEqual:@"Color"]?10:68,160,18);
        [self.view addSubview:label];
    }
    for(NSDictionary *choice in folderPlan(self.path,-3)){
        NSString *name=choice[@"icon"],*value=choice[@"color"],*title=choice[@"title"];
        BOOL selected=[choice[@"selected"] boolValue];
        NSButton *button=[NSButton buttonWithTitle:@"" target:self action:@selector(choose:)];
        button.tag=[choice[@"tag"] integerValue];button.bordered=NO;
        button.frame=NSMakeRect([choice[@"x"] doubleValue],[choice[@"y"] doubleValue],
                                [choice[@"w"] doubleValue],[choice[@"h"] doubleValue]);
        if(name.length){
            button.image=[NSImage imageWithSystemSymbolName:name accessibilityDescription:name];
            if(!button.image)continue;
            button.contentTintColor=inkColor;
            if(selected){
                button.wantsLayer=YES;button.layer.cornerRadius=7;
                button.layer.backgroundColor=[inkColor colorWithAlphaComponent:.16].CGColor;
            }
        }else if(button.tag>=0){
            button.toolTip=title;button.wantsLayer=YES;button.layer.cornerRadius=button.frame.size.width/2;
            if(value.length)button.layer.backgroundColor=rgb(value).CGColor;
            else {button.layer.borderWidth=1;button.layer.borderColor=NSColor.tertiaryLabelColor.CGColor;}
            if(selected){
                button.image=[NSImage imageWithSystemSymbolName:@"checkmark" accessibilityDescription:@"Selected"];
                button.contentTintColor=value.length?NSColor.whiteColor:NSColor.labelColor;
            }
        }else button.title=title;
        if(button.image)button.imagePosition=NSImageOnly;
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
