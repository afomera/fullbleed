NSArray *fullbleed_item_keys(void){return @[NSURLIsHiddenKey,NSURLIsPackageKey,NSURLIsSymbolicLinkKey];}
NSArray *fullbleed_item_types(void){return @[UTTypeSourceCode,UTTypePlainText,UTTypeImage,UTTypeAudio,UTTypeMovie];}
extern NSArray *fullbleed_location_rows(NSDictionary *);
extern void fullbleed_publish_rows(Key,NSArray *,bool);
void fullbleed_scan_folder(NSDictionary *snapshot,Key revision,bool reveal){
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^{
        NSArray *rows=fullbleed_location_rows(snapshot);
        dispatch_async(dispatch_get_main_queue(),^{fullbleed_publish_rows(revision,rows,reveal);});
    });
}
