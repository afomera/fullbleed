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
extern Key fullbleed_theme_model(STR(action),const void *,size_t);
static NSDictionary *themeModel(NSString *action,NSDictionary *request){
    NSData *raw=[NSJSONSerialization dataWithJSONObject:request options:0 error:nil];
    return raw?bloodJSON(fullbleed_theme_model(FB_TEXT(action),raw.bytes,raw.length)):nil;
}
static NSDictionary *galleryOffer(NSString *url){
    NSDictionary *catalog=galleryCatalog();
    return themeModel(@"offer",@{@"name":url,@"palettes":catalog[@"palettes"]?:@{},@"families":catalog[@"families"]?:@{}});
}
static NSDictionary *galleryTheme(NSString *url){
    NSArray *items=galleryOffer(url)[@"palettes"];
    return items.count==1?items.firstObject:nil;
}

static NSString *writePalette(NSDictionary *entry,NSMutableArray *created){
    NSURL *file=[themeFolder URLByAppendingPathComponent:[NSUUID.UUID.UUIDString stringByAppendingString:@".json"]];
    NSError *err=nil;
    NSData *bytes=[NSJSONSerialization dataWithJSONObject:entry options:NSJSONWritingPrettyPrinted|NSJSONWritingSortedKeys error:&err];
    if(![bytes writeToURL:file options:NSDataWritingWithoutOverwriting error:&err])return err.localizedDescription?:@"Could not save theme.";
    [created addObject:file];
    return nil;
}
static NSString *saveTheme(NSDictionary *draft,NSString *name){
    NSDictionary *plan=themeModel(@"save",@{@"draft":draft,@"name":name,@"local":themes(),@"stock":[galleryCatalog()[@"palettes"] allValues]?:@[]});
    return plan[@"draft"]?writePalette(plan[@"draft"],nil):plan[@"error"]?:@"Could not save theme.";
}
static NSArray *installPalettes(NSArray *palettes){
    NSDictionary *plan=themeModel(@"install",@{@"local":themes(),@"stock":palettes});
    NSMutableArray *added=[NSMutableArray array];
    for(NSDictionary *entry in plan[@"writes"]){
        NSString *issue=writePalette(entry,added);
        if(issue){
            for(NSURL *created in added)[NSFileManager.defaultManager removeItemAtURL:created error:nil];
            error(issue);return nil;
        }
    }
    return plan[@"names"];
}
static void useThemePair(NSString *light,NSString *night){
    enqueue(@{@"op":@"pair",@"text":@"System",@"prefs":@{@"light_theme":light,@"dark_theme":night},
              @"themes":themes(),@"dark":@(dark())});
}
static void applyGalleryTheme(NSDictionary *palette){
    NSString *name=installPalettes(@[palette]).firstObject;
    if(name)enqueue(@{@"op":@"theme",@"text":name,@"themes":themes(),@"dark":@(dark())});
}
static void themeAction(NSString *op,NSString *text,NSUInteger index){
    NSString *name=text;
    if(![op isEqual:@"useTheme"]){
        NSDictionary *draft=json(data(text));
        if(!draft[@"name"])return;
        if([op isEqual:@"saveTheme"]){
            name=draft[@"name"];
            NSString *issue=saveTheme(draft,name);
            if(issue){error(issue);return;}
        }else{
            name=installPalettes(@[draft]).firstObject;
            if(!name)return;
        }
        if([op isEqual:@"useVariant"] || index){
            BOOL night=[draft[@"dark"] boolValue];
            useThemePair(night?preferences[@"light_theme"]?:@"Light":name,night?name:preferences[@"dark_theme"]?:@"Dark");
            return;
        }
    }
    enqueue(@{@"op":@"theme",@"text":name,@"themes":themes(),@"dark":@(dark())});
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
        NSArray *palettes=offer[@"palettes"];
        if(palettes.count==1){applyGalleryTheme(palettes.firstObject);return;}
        NSArray *names=installPalettes(palettes);
        if(names.count==2)useThemePair(names[0],names[1]);
    }];
}
