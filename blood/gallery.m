// Deep links only select keys in the bundled gallery. No URL supplies file paths or colors.
static NSDictionary *galleryCatalog(void) {
    static NSDictionary *catalog;
    if(!catalog){
        NSData *packed=[NSData dataWithContentsOfURL:[resources URLByAppendingPathComponent:@"Themes.xz"]];
        catalog=json([packed decompressedDataUsingAlgorithm:NSDataCompressionAlgorithmLZMA error:nil]);
    }
    return catalog;
}
static NSDictionary *galleryTheme(NSString *url){
    NSString *prefix=@"fullbleed://theme/";
    if(![url hasPrefix:prefix])return nil;
    return galleryCatalog()[@"palettes"][[url substringFromIndex:prefix.length]];
}

static NSArray *installPalettes(NSArray *palettes){
    NSMutableArray *library=[themes() mutableCopy],*added=[NSMutableArray array],*names=[NSMutableArray array];
    for(NSDictionary *palette in palettes){
        NSMutableDictionary *entry=palette.mutableCopy;
        // Reuse an identical install. Leave any locally edited namesake alone.
        for(int suffix=2;;suffix++){
            NSDictionary *match=nil;
            for(NSDictionary *theme in library){
                if([theme[@"name"] caseInsensitiveCompare:entry[@"name"]]==NSOrderedSame){match=theme;break;}
            }
            if(!match){
                NSURL *file=[themeFolder URLByAppendingPathComponent:[NSUUID.UUID.UUIDString stringByAppendingString:@".json"]];
                NSError *err=nil;
                NSData *bytes=[NSJSONSerialization dataWithJSONObject:entry options:NSJSONWritingPrettyPrinted|NSJSONWritingSortedKeys error:&err];
                if(![bytes writeToURL:file options:NSDataWritingWithoutOverwriting error:&err]){
                    for(NSURL *created in added)[NSFileManager.defaultManager removeItemAtURL:created error:nil];
                    error(err.localizedDescription);return nil;
                }
                [added addObject:file];[library addObject:entry];
                break;
            }
            if([match isEqual:entry])break;
            entry[@"name"]=[NSString stringWithFormat:@"%@ %d",palette[@"name"],suffix];
        }
        [names addObject:entry[@"name"]];
    }
    return names;
}
static void useThemePair(NSString *light,NSString *night){
    enqueue(@{@"op":@"pair",@"text":@"System",@"prefs":@{@"light_theme":light,@"dark_theme":night},
              @"themes":themes(),@"dark":@(dark())});
}
static void applyGalleryTheme(NSDictionary *palette){
    NSString *name=installPalettes(@[palette]).firstObject;
    if(name)enqueue(@{@"op":@"theme",@"text":name,@"themes":themes(),@"dark":@(dark())});
}
static void offerTheme(NSString *url){
    if(window.attachedSheet)return;
    NSString *prefix=@"fullbleed://family/";
    NSDictionary *family=[url hasPrefix:prefix]?galleryCatalog()[@"families"][[url substringFromIndex:prefix.length]]:nil;
    NSDictionary *single=galleryTheme(url);
    if(!family && !single)return;
    NSAlert *alert=[NSAlert new];
    Sample *sample=[[Sample alloc] initWithFrame:NSMakeRect(0,0,170,78)];
    sample.enabled=NO;
    if(family){
        NSDictionary *palettes=galleryCatalog()[@"palettes"];
        NSDictionary *day=palettes[family[@"light"]],*night=palettes[family[@"dark"]];
        if(!day || !night || [day[@"dark"] boolValue] || ![night[@"dark"] boolValue])return;
        sample.pair=@[day,night];
        alert.messageText=[NSString stringWithFormat:@"Install the %@ family?",family[@"name"]];
        alert.informativeText=[NSString stringWithFormat:@"FullBleed will follow macOS, using %@ in light mode and %@ in dark mode. You can change either in Settings → Appearance.",day[@"name"],night[@"name"]];
        [alert addButtonWithTitle:@"Use Family"];
    }else{
        alert.messageText=[NSString stringWithFormat:@"Use %@?",single[@"name"]];
        alert.informativeText=@"This selects a fixed theme. Your System pair stays saved in Settings → Appearance.";
        sample.palette=single;
        [alert addButtonWithTitle:@"Use Theme"];
    }
    alert.accessoryView=sample;
    [alert addButtonWithTitle:@"Cancel"];
    [alert beginSheetModalForWindow:window completionHandler:^(NSModalResponse response){
        if(response!=NSAlertFirstButtonReturn)return;
        if(single){applyGalleryTheme(single);return;}
        NSArray *names=installPalettes(sample.pair);
        if(names)useThemePair(names[0],names[1]);
    }];
}
