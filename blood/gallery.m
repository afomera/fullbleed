void fullbleed_gallery_sheet(NSAlert *alert,NSArray *palettes){
    [alert beginSheetModalForWindow:window completionHandler:^(NSModalResponse response){
        if(response==NSAlertFirstButtonReturn)enqueue(@{@"op":@"installThemes",@"themes":palettes});
    }];
}
