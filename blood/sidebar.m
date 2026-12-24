// A scan captures an immutable plan. Only the newest result may reach the UI.
static NSMutableDictionary *folderState;
static NSUInteger folderRevision;
extern NSMutableDictionary *fullbleed_load_locations(void);
static void loadLocations(void){folderState=fullbleed_load_locations();}
static NSArray *locations(void){return folderState[@"plan"][@"roots"];}
NSMutableDictionary *fullbleed_folder_state(void){return folderState;}
double fullbleed_folder_inset(void){return leftInset;}
NSArray *fullbleed_item_keys(void){return @[NSURLIsHiddenKey,NSURLIsPackageKey,NSURLIsSymbolicLinkKey];}
NSArray *fullbleed_item_types(void){return @[UTTypeSourceCode,UTTypePlainText,UTTypeImage,UTTypeAudio,UTTypeMovie];}
void refreshFolder(bool reveal){
    extern Key fullbleed_location_rows(STR(plan));
    NSDictionary *snapshot=folderState[@"plan"];
    NSUInteger revision=++folderRevision;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^{
        NSData *bytes=[NSJSONSerialization dataWithJSONObject:snapshot options:0 error:nil];
        NSArray *rows=bloodJSON(fullbleed_location_rows(bytes.bytes,bytes.length));
        dispatch_async(dispatch_get_main_queue(),^{
            if(revision!=folderRevision || !rows)return;
            enqueue(@{@"op":reveal?@"folderOpened":@"folderUpdated",@"entries":rows,@"styles":[folderState[@"styles"] copy]});
        });
    });
}
