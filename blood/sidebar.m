static NSArray<NSString *> *locations;
static NSSet<NSString *> *expandedFolders;
static NSMutableDictionary *folderStyles;
static NSUInteger folderRevision;
static void loadLocations(void){
    locations=testing?@[]:[defaults stringArrayForKey:@"Locations"]?:@[];
    expandedFolders=[NSSet setWithArray:locations];
    folderStyles=[NSMutableDictionary dictionaryWithDictionary:testing?@{}:[defaults dictionaryForKey:@"FolderStyles"]?:@{}];
}
static void saveLocations(void){
    if(testing)return;
    [defaults setObject:locations forKey:@"Locations"];
    [defaults setObject:folderStyles forKey:@"FolderStyles"];
}
NSArray *fullbleed_item_keys(void){return @[NSURLIsHiddenKey,NSURLIsPackageKey,NSURLIsSymbolicLinkKey];}
NSArray *fullbleed_item_types(void){return @[UTTypeSourceCode,UTTypePlainText,UTTypeImage,UTTypeAudio,UTTypeMovie];}
static void refreshFolder(BOOL reveal){
    extern Key fullbleed_location_rows(STR(plan));
    NSDictionary *snapshot=@{@"roots":locations,@"expanded":expandedFolders.allObjects};
    NSUInteger revision=++folderRevision;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^{
        NSData *bytes=[NSJSONSerialization dataWithJSONObject:snapshot options:0 error:nil];
        NSArray *rows=bloodJSON(fullbleed_location_rows(bytes.bytes,bytes.length));
        dispatch_async(dispatch_get_main_queue(),^{
            if(revision!=folderRevision || !rows)return;
            enqueue(@{@"op":reveal?@"folderOpened":@"folderUpdated",@"entries":rows,@"styles":folderStyles.copy});
        });
    });
}
void fullbleed_scan_locations(STR(snapshot),bool reveal,bool persist){
    NSDictionary *plan=json(data(READ(snapshot)));
    if(!plan)return;
    locations=plan[@"roots"];
    expandedFolders=[NSSet setWithArray:plan[@"expanded"]];
    if(persist)saveLocations();
    refreshFolder(reveal);
}
static void browseFolder(NSURL *root){enqueue(@{@"op":@"pinFolder",@"path":root.path});}
void fullbleed_folder_command(STR(command),STR(file)){
    NSString *op=READ(command);
    if([op isEqual:@"refreshFolder"]){refreshFolder(NO);return;}
    extern Key fullbleed_folder_action(id,id,id,id,id,double,bool);
    NSDictionary *event=bloodJSON(fullbleed_folder_action(op,READ(file),folderStyles,locations,window,leftInset,testing));
    if(event){
        if([op isEqual:@"styleFolder"])dismissQuick();
        enqueue(event);
    }else if([op isEqual:@"folderAppearance"]){
        saveLocations();
        refreshFolder(NO);
    }
}
