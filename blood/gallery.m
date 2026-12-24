// Deep links only select keys in the bundled gallery. No URL supplies file paths or colors.
static NSDictionary *galleryCatalog(void) {
    static NSDictionary *catalog;
    if(!catalog){
        NSData *packed=[NSData dataWithContentsOfURL:[resources URLByAppendingPathComponent:@"Themes.xz"]];
        catalog=json([packed decompressedDataUsingAlgorithm:NSDataCompressionAlgorithmLZMA error:nil]);
    }
    return catalog;
}
Key fullbleed_copy_json(STR(bytes)){return (Key)strndup(bytes,bytesLen);}
extern Key fullbleed_gallery_offer(STR(url),const void *,size_t);
static NSDictionary *galleryOffer(NSString *url){
    NSData *raw=[NSJSONSerialization dataWithJSONObject:galleryCatalog() options:0 error:nil];
    return bloodJSON(fullbleed_gallery_offer(FB_TEXT(url),raw.bytes,raw.length));
}
Key fullbleed_theme_snapshot(void){
    NSDictionary *catalog=galleryCatalog();
    buffer=[NSJSONSerialization dataWithJSONObject:@{@"local":themes(),@"stock":[catalog[@"palettes"] allValues]?:@[],
        @"rules":catalog[@"contrast"]?:@[]} options:0 error:nil];
    return buffer.length;
}
void fullbleed_theme_pair(STR(day),STR(night)){
    enqueue(@{@"op":@"pair",@"text":@"System",@"prefs":@{@"light_theme":READ(day),@"dark_theme":READ(night)},
              @"themes":themes(),@"dark":@(dark())});
}
static void offerTheme(NSString *url){
    if(window.attachedSheet)return;
    NSDictionary *offer=galleryOffer(url);
    if(!offer)return;
    NSAlert *alert=[NSAlert new];
    alert.messageText=offer[@"message"];
    alert.informativeText=offer[@"info"];
    [alert addButtonWithTitle:offer[@"button"]];
    [alert addButtonWithTitle:@"Cancel"];
    NSImageView *sample=[[NSImageView alloc] initWithFrame:NSMakeRect(0,0,170,78)];
    sample.image=[[NSImage alloc] initWithData:data(offer[@"image"])];
    sample.wantsLayer=YES;sample.layer.cornerRadius=8;sample.layer.masksToBounds=YES;
    alert.accessoryView=sample;
    [alert beginSheetModalForWindow:window completionHandler:^(NSModalResponse response){
        if(response!=NSAlertFirstButtonReturn)return;
        enqueue(@{@"op":@"installThemes",@"themes":offer[@"palettes"]});
    }];
}
