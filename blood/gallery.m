extern NSDictionary *fullbleed_gallery_catalog(NSURL *);
extern NSDictionary *fullbleed_gallery_offer(NSString *,NSDictionary *,NSWindow *);
static NSDictionary *galleryCatalog(void){
    static NSDictionary *catalog;
    if(!catalog)catalog=fullbleed_gallery_catalog(resources);
    return catalog;
}
static NSDictionary *galleryOffer(NSString *url){return fullbleed_gallery_offer(url,galleryCatalog(),nil);}
static void offerTheme(NSString *url){fullbleed_gallery_offer(url,galleryCatalog(),window);}
void fullbleed_gallery_sheet(NSAlert *alert,NSArray *palettes){
    [alert beginSheetModalForWindow:window completionHandler:^(NSModalResponse response){
        if(response==NSAlertFirstButtonReturn)enqueue(@{@"op":@"installThemes",@"themes":palettes});
    }];
}
Key fullbleed_copy_json(STR(bytes)){return (Key)strndup(bytes,bytesLen);}
NSArray *fullbleed_local_themes(void){return themes();}
NSDictionary *fullbleed_gallery(void){return galleryCatalog();}
bool fullbleed_is_dark(void){return dark();}
