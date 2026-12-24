// The Metal window and its view hierarchy belong to Blood UI. This adapter
// supplies macOS file services, menus, and native TextKit drawing and input.
#import <AppKit/AppKit.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

typedef uint64_t Key;
#define STR(x) const char *x, size_t x##Len
#define READ(x) ([[NSString alloc] initWithBytes:x length:x##Len encoding:NSUTF8StringEncoding] ?: @"")
extern void *blood_mac_nswindow(Key);
static Key uploadImage(Key,NSImage *,int);
extern Key blood_ui_image(Key,Key,const uint8_t *,Key,Key,Key);
extern void *objc_autoreleasePoolPush(void);
extern void objc_autoreleasePoolPop(void *);
static void *pool;
static NSWindow *window;
static NSWindow *floating;
static NSString *detached=@"", *mode=@"split";
static NSRect slot;
static NSPoint contextPoint;
static Key contextChoice;
#ifdef FULLBLEED_UI_TESTS
static NSString *testContextChoice;
#endif
static NSMutableArray *queue;
static NSData *buffer;
static NSString *document;
static NSMutableArray<NSString *> *launchPaths;
static NSURL *resources, *themeFolder;
static BOOL systemDark;
static NSString *appearance;
static id oldDelegate;
static NSUserDefaults *defaults;
static BOOL testing;
static Key testHost;
extern Key blood_ui_post_event(Key,Key,Key,int64_t,int64_t);

static void enqueue(NSDictionary *event) {
    [queue addObject:event];
    [NSApp postEvent:[NSEvent otherEventWithType:NSEventTypeApplicationDefined location:NSZeroPoint
        modifierFlags:0 timestamp:0 windowNumber:0 context:nil subtype:0 data1:0 data2:0] atStart:NO];
}
static BOOL dark(void) {
    return [[NSApp.effectiveAppearance bestMatchFromAppearancesWithNames:@[NSAppearanceNameAqua,NSAppearanceNameDarkAqua]]
            isEqual:NSAppearanceNameDarkAqua];
}
static void error(NSString *message) {
    NSAlert *a=[NSAlert new];
    a.messageText=@"FullBleed";
    a.informativeText=message;
    [a runModal];
}
static NSData *data(NSString *s) {return [s dataUsingEncoding:NSUTF8StringEncoding];}
static id json(NSData *bytes) {
    return bytes ? [NSJSONSerialization JSONObjectWithData:bytes options:0 error:nil] : nil;
}
// Exported Blood functions return owned UTF-8 JSON via fullbleed_copy_json.
#define FB_TEXT(s) [(s) UTF8String],[(s) lengthOfBytesUsingEncoding:NSUTF8StringEncoding]
static id bloodJSON(Key result){
    char *bytes=(char *)result;
    return bytes?json([NSData dataWithBytesNoCopy:bytes length:strlen(bytes) freeWhenDone:YES]):nil;
}
static void external(NSURL *url) {
    if ([@[@"https",@"http",@"mailto"] containsObject:url.scheme.lowercaseString])
        [NSWorkspace.sharedWorkspace openURL:url];
}

@interface Bridge : NSObject <NSApplicationDelegate,NSWindowDelegate>
@end
static Bridge *bridge;
static NSDictionary *preferences;
static void showSettings(void);
static BOOL closeSettings(void);
static BOOL searchSettings(void);
#ifdef FULLBLEED_UI_TESTS
static void testSettings(NSString *);
#endif
static void offerTheme(NSString *);
static NSString *pendingTheme;
static BOOL windowShown;

@implementation Bridge
- (void)openTheme:(NSAppleEventDescriptor *)event reply:(NSAppleEventDescriptor *)reply {
    NSString *url=[event paramDescriptorForKeyword:keyDirectObject].stringValue;
    if(!url.length || url.length>128)return;
    if(!windowShown)pendingTheme=url;
    else offerTheme(url);
}
// Preserve Blood's resize, display and focus callbacks. Close runs through the
// document state machine first, including the red traffic-light button.
- (BOOL)respondsToSelector:(SEL)s {return [super respondsToSelector:s] || [oldDelegate respondsToSelector:s];}
- (id)forwardingTargetForSelector:(SEL)s {return [oldDelegate respondsToSelector:s]?oldDelegate:[super forwardingTargetForSelector:s];}
- (BOOL)windowShouldClose:(NSWindow *)sender {enqueue(@{@"op":@"quit"});return NO;}
- (NSApplicationTerminateReply)applicationShouldTerminate:(NSApplication *)app {
    enqueue(@{@"op":@"quit"});return NSTerminateCancel;
}
- (void)openDocuments:(NSAppleEventDescriptor *)event reply:(NSAppleEventDescriptor *)reply {
    NSAppleEventDescriptor *items=[event paramDescriptorForKeyword:keyDirectObject];
    for (NSInteger i=1;i<=items.numberOfItems;i++) {
        NSURL *url=[items descriptorAtIndex:i].fileURLValue;
        if (!url.isFileURL) continue;
        if (queue) enqueue(@{@"op":items.numberOfItems>1?@"openTab":@"open",@"path":url.path});
        else [launchPaths addObject:url.path];
    }
}
- (BOOL)application:(NSApplication *)app openFile:(NSString *)path {
    if (queue) enqueue(@{@"op":@"open",@"path":path});
    else [launchPaths addObject:path];
    return YES;
}
- (void)invoke:(NSMenuItem *)item {
    NSString *op=item.representedObject;
    if ([op isEqual:@"settings"]) {showSettings();return;}
    if ([op isEqual:@"find"] && searchSettings()) return;
    if ([op isEqual:@"close"]) {
        if (closeSettings()) return;
        if (floating && floating.isKeyWindow) op=@"dock";
    }
    enqueue(@{@"op":op});
}
- (void)pickContextItem:(NSMenuItem *)item {contextChoice=item.tag;}
@end

static void menus(NSArray *nodes) {
    NSApp.mainMenu=[NSMenu new];
    NSMenu *parent=NSApp.mainMenu;
    NSDictionary *system=@{@"about":@"orderFrontStandardAboutPanel:",@"hide":@"hide:",@"quit":@"terminate:",
        @"cut":@"cut:",@"copy":@"copy:",@"paste":@"paste:",@"selectAll":@"selectAll:"};
    for(NSDictionary *node in nodes){
        NSString *op=node[@"op"],*title=node[@"label"],*key=node[@"key"];
        if([op isEqual:@"menu"]){
            NSMenu *child=[[NSMenu alloc] initWithTitle:title];
            [parent addItemWithTitle:title action:nil keyEquivalent:@""].submenu=child;
            parent=child;
        }else if([op isEqual:@"end"])parent=parent.supermenu;
        else if([op isEqual:@"line"])[parent addItem:NSMenuItem.separatorItem];
        else {
            BOOL shift=[node[@"shift"] boolValue],alternate=[node[@"alternate"] boolValue];
            SEL action=system[op]?NSSelectorFromString(system[op]):@selector(invoke:);
            NSMenuItem *item=[parent addItemWithTitle:title action:action keyEquivalent:shift?key.uppercaseString:key];
            if(!system[op]){item.target=bridge;item.representedObject=op;}
            item.keyEquivalentModifierMask=(alternate?NSEventModifierFlagControl:NSEventModifierFlagCommand)|
                (shift?NSEventModifierFlagShift:0);
            item.alternate=alternate;
        }
    }
}
Key fullbleed_menu(STR(names),Key checked,STR(anchor)) {
    NSMenu *menu=[NSMenu new];
    for(NSString *name in json(data(READ(names)))){
        if(!name.length){[menu addItem:NSMenuItem.separatorItem];continue;}
        NSMenuItem *item=[menu addItemWithTitle:name action:@selector(pickContextItem:) keyEquivalent:@""];
        item.target=bridge;item.tag=menu.numberOfItems;
        if(item.tag==checked)item.state=NSControlStateValueOn;
    }
    contextChoice=0;
#ifdef FULLBLEED_UI_TESTS
    if(testContextChoice){
        NSInteger index=[menu indexOfItemWithTitle:testContextChoice];
        testContextChoice=nil;
        if(index>=0)[menu performActionForItemAtIndex:index];
        return contextChoice;
    }
#endif
    NSString *source=READ(anchor);
    NSPoint point=[window.contentView convertPoint:window.mouseLocationOutsideOfEventStream fromView:nil];
    if([source isEqual:@"sidebar"])point=contextPoint;
    if([source isEqual:@"themes"])point=NSMakePoint(NSWidth(window.contentView.bounds)-165,NSHeight(window.contentView.bounds)-45);
    [menu popUpMenuPositioningItem:nil atLocation:point inView:window.contentView];
    return contextChoice;
}
extern Key fullbleed_themes(STR(bundle),STR(library));
static NSArray *themes(void) {
    return bloodJSON(fullbleed_themes(FB_TEXT(resources.path),FB_TEXT(themeFolder.path)))?:@[];
}
Key fullbleed_theme_folder(void){buffer=data(themeFolder.path);return buffer.length;}
static NSInteger agentAccess;
static BOOL setAgentAccess(NSInteger);
static NSColor *rgb(NSString *hex) {
    unsigned int v=0;
    if (hex.length==7) [[NSScanner scannerWithString:[hex substringFromIndex:1]] scanHexInt:&v];
    return [NSColor colorWithSRGBRed:(v>>16)/255.0 green:(v>>8&255)/255.0 blue:(v&255)/255.0 alpha:1];
}
#include "gallery.m"
#include "shortcuts.m"
#include "settings.m"
#include "native.m"
#include "agent.m"
#ifdef FULLBLEED_UI_TESTS
#include "../tests/native.m"
#endif

// Offscreen tests must never steal focus from the user's current application.
@interface OffscreenApplication : NSApplication @end
@implementation OffscreenApplication
// pkg/ui requests Regular at startup, which can activate even before
// activateIgnoringOtherApps: is called. Keep capture processes in the background.
- (BOOL)setActivationPolicy:(NSApplicationActivationPolicy)policy {
    return [super setActivationPolicy:NSApplicationActivationPolicyProhibited];
}
- (void)activateIgnoringOtherApps:(BOOL)flag {}
- (void)activate {}
@end

// Catch Finder and theme links during Blood's finishLaunching.
void fullbleed_prepare(void) {
    pool=objc_autoreleasePoolPush();
    if(getenv("FULLBLEED_TEST")){
        [OffscreenApplication sharedApplication];
#ifdef FULLBLEED_UI_TESTS
        [NSNotificationCenter.defaultCenter addObserverForName:NSApplicationDidBecomeActiveNotification object:NSApp queue:nil
            usingBlock:^(NSNotification *note){
                fprintf(stderr,"TEST FAIL offscreen app activated\n");
                _exit(1);
            }];
#endif
    }
    else [NSApplication sharedApplication];
    launchPaths=[NSMutableArray array];
    bridge=[Bridge new];
    [NSAppleEventManager.sharedAppleEventManager setEventHandler:bridge andSelector:@selector(openDocuments:reply:)
       forEventClass:kCoreEventClass andEventID:kAEOpenDocuments];
    [NSAppleEventManager.sharedAppleEventManager setEventHandler:bridge andSelector:@selector(openTheme:reply:)
       forEventClass:kInternetEventClass andEventID:kAEGetURL];
}
// Reuse the installed app icon. Only a launch without a document needs it.
Key fullbleed_logo(Key host) {
    return uploadImage(host,NSApp.applicationIconImage,224);
}
static Key uploadImage(Key host,NSImage *image,int n) {
    if(!image)return 0;
    NSBitmapImageRep *rep=[[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:n pixelsHigh:n
        bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace
        bytesPerRow:4*n bitsPerPixel:32];
    if(!rep)return 0;
    [NSGraphicsContext saveGraphicsState];
    NSGraphicsContext.currentContext=[NSGraphicsContext graphicsContextWithBitmapImageRep:rep];
    [image drawInRect:NSMakeRect(0,0,n,n)];
    [NSGraphicsContext restoreGraphicsState];
    return blood_ui_image(host,0,rep.bitmapData,n*n*4,n,n);
}
void fullbleed_start(Key host,STR(nodes)) {
    queue=[NSMutableArray array];
    window=(__bridge NSWindow *)blood_mac_nswindow(host);
    oldDelegate=window.delegate;window.delegate=bridge;NSApp.delegate=bridge;
    resources=NSBundle.mainBundle.resourceURL;
    testing=getenv("FULLBLEED_TEST")!=NULL;
    if (testing) {testHost=host;[window setFrameOrigin:NSMakePoint(-4000,-4000)];}
    defaults=NSUserDefaults.standardUserDefaults;
    // One-time migration for pre-domain builds. Never overwrite a preference
    // created under the new ID or import global macOS defaults.
    if (!testing && [NSBundle.mainBundle.bundleIdentifier isEqual:@"app.fullbleed"]
        && ![defaults boolForKey:@"MigratedPreviewSettings"]) {
        NSDictionary *old=[defaults persistentDomainForName:@"dev.afomera.fullbleed"];
        for(NSString *key in @[@"Appearance",@"Editor",@"Locations",@"FolderStyles",@"Recent",
                              @"SidebarWidth",@"OutlineWidth",@"CommandShortcuts",@"AgentAccess"]){
            if(old[key] && ![defaults objectForKey:key])[defaults setObject:old[key] forKey:key];
        }
        [defaults setBool:YES forKey:@"MigratedPreviewSettings"];
    }
    NSInteger access=testing?[NSProcessInfo.processInfo.environment[@"FULLBLEED_TEST_ACCESS"] integerValue]:[defaults integerForKey:@"AgentAccess"];
    if (access==1 || access==2) setAgentAccess(access);
    themeFolder=[NSURL fileURLWithPath:[NSHomeDirectory() stringByAppendingPathComponent:@"Library/Application Support/FullBleed/Themes"]];
    if(testing) {
        NSString *socket=NSProcessInfo.processInfo.environment[@"FULLBLEED_SOCKET"];
        NSURL *root=socket.length?[NSURL fileURLWithPath:socket.stringByDeletingLastPathComponent]:resources.URLByDeletingLastPathComponent.URLByDeletingLastPathComponent.URLByDeletingLastPathComponent;
        themeFolder=[root URLByAppendingPathComponent:@"TestThemes"];
    }
    [NSFileManager.defaultManager createDirectoryAtURL:themeFolder withIntermediateDirectories:YES attributes:nil error:nil];
    menus(json(data(READ(nodes))));
    loadLocations();
    installShortcuts();
    [NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskRightMouseDown|NSEventMaskLeftMouseDown handler:^NSEvent *(NSEvent *event) {
        if(event.window!=window || leftInset<=0 || (event.type!=NSEventTypeRightMouseDown && !(event.modifierFlags&NSEventModifierFlagControl)))return event;
        NSPoint point=[window.contentView convertPoint:event.locationInWindow fromView:nil];
        CGFloat y=window.contentView.bounds.size.height-point.y;
        if(point.x<10 || point.x>leftInset-10 || y<99 || point.y<42)return event;
        contextPoint=point;
        enqueue(@{@"op":@"contextSidebar",@"line":@((NSUInteger)y)});
        return nil;
    }];
    [NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskOtherMouseDown handler:^NSEvent *(NSEvent *event) {
        if (event.window==window && event.buttonNumber==2) {
            double y=window.contentView.bounds.size.height-event.locationInWindow.y;
            double top=topInset;
            if ((top==93 || top==138) && y>=top-38 && y<top) {
                enqueue(@{@"op":@"middle",@"line":@((Key)MAX(0,event.locationInWindow.x))});
                return nil;
            }
        }
        return event;
    }];
    preferences=testing?@{}:[defaults dictionaryForKey:@"Editor"]?:@{};
    if(testing && getenv("FULLBLEED_TEST_SKIP_START"))preferences=@{@"start_screen":@NO};
    systemDark=dark();
    appearance=testing?(NSProcessInfo.processInfo.environment[@"FULLBLEED_SITE_THEME"]?:@"Dark"):[defaults stringForKey:@"Appearance"]?:@"Dark";
    NSArray *args=NSProcessInfo.processInfo.arguments;
    NSString *path=launchPaths.firstObject?:@"";
    if (args.count>1 && ![args[1] hasPrefix:@"-"]) path=[NSURL fileURLWithPath:args[1]].path;
    NSInteger outlineWidth=testing?240:[defaults integerForKey:@"OutlineWidth"];
    NSInteger sidebarWidth=testing?240:[defaults integerForKey:@"SidebarWidth"];
    NSArray *recent=testing?@[]:[defaults stringArrayForKey:@"Recent"]?:@[];
#ifdef FULLBLEED_UI_TESTS
    if(testing && getenv("FULLBLEED_MANUAL_IMAGES"))preferences=@{@"remote_images":@NO};
    if(testing && getenv("FULLBLEED_START_TEST")){
        NSDictionary *env=NSProcessInfo.processInfo.environment;
        if([env[@"FULLBLEED_START_TEST"] isEqual:@"skip"])preferences=@{@"start_screen":@NO,@"initial":@"read"};
        if([env[@"FULLBLEED_START_TEST"] isEqual:@"recent"]){
            recent=[env[@"FULLBLEED_RECENTS"] componentsSeparatedByString:@"\n"];
            preferences=@{@"tabs":@YES};
        }
    }
#endif
    enqueue(@{@"op":@"setup",@"prefs":preferences,@"themes":themes(),@"dark":@(systemDark),@"text":appearance,@"path":path,@"column":@(outlineWidth>0?outlineWidth:240),@"line":@(sidebarWidth>0?sidebarWidth:240),
        @"recent":recent,@"roots":locations});
    for (NSUInteger i=1;i<launchPaths.count;i++) enqueue(@{@"op":@"openTab",@"path":launchPaths[i]});
    launchPaths=nil;
    startEditor();
    enqueue(@{@"op":@"ready"});
}
// Blood focuses its Metal view when showing the window. Return keyboard
// input to TextKit once the first frame and native panes are in place.
void fullbleed_shown(void) {
    if(![mode isEqual:@"start"])focusEditor();
    windowShown=YES;
    if(pendingTheme){offerTheme(pendingTheme);pendingTheme=nil;}
    if (testing) fprintf(stderr,"WINDOW %ld\n",(long)window.windowNumber);
#ifdef FULLBLEED_UI_TESTS
    if (testing && getenv("FULLBLEED_SMOKE")) dispatch_after(dispatch_time(DISPATCH_TIME_NOW,NSEC_PER_SEC),dispatch_get_main_queue(),^{smoke(0);});
#endif
}
Key fullbleed_next(void) {
    objc_autoreleasePoolPop(pool);pool=objc_autoreleasePoolPush();
    if (systemDark!=dark()) {
        systemDark=dark();
        enqueue(@{@"op":@"system",@"dark":@(systemDark)});
    }
    if (!queue.count) return 0;
    buffer=[NSJSONSerialization dataWithJSONObject:queue.firstObject options:0 error:nil];
    [queue removeObjectAtIndex:0];
    return buffer.length;
}
void fullbleed_read(void *dst,size_t len) {if (len==buffer.length && len) memcpy(dst,buffer.bytes,len);}
void fullbleed_place(double x,double y,double bottom,double right,double splitRatio) {
    if(ratio==splitRatio && leftInset==x && rightInset==right && topInset==y && bottomInset==bottom && !NSEqualRects(slot,NSZeroRect))return;
    ratio=splitRatio;leftInset=x;rightInset=right;topInset=y;bottomInset=bottom;
    placePanes();
}
void fullbleed_store_recents(STR(paths)) {
    if(!testing)[defaults setObject:json(data(READ(paths))) forKey:@"Recent"];
}
void fullbleed_title(STR(title),STR(path),bool dirty,bool night) {
    document=READ(path);
    NSString *caption=[mode isEqual:@"start"]?@"FullBleed":[READ(title) stringByAppendingString:@" — FullBleed"];
    if (![window.title isEqual:caption]) window.title=caption;
    if (floating) {
        floating.title=[NSString stringWithFormat:@"%@ — %@",READ(title),[detached isEqual:@"write"]?@"Editor":@"Preview"];
    }
    window.documentEdited=dirty;
    NSAppearanceName name=night?NSAppearanceNameDarkAqua:NSAppearanceNameAqua;
    // Blood can already have applied the new appearance to the main window.
    if (![window.appearance.name isEqual:name]) window.appearance=[NSAppearance appearanceNamed:name];
    if (floating && ![floating.appearance.name isEqual:name]) floating.appearance=window.appearance;
}
Key fullbleed_choose(bool save,STR(name)) {
    NSSavePanel *p=save?[NSSavePanel savePanel]:[NSOpenPanel openPanel];
    if (save) p.nameFieldStringValue=READ(name);
    else [(NSOpenPanel *)p setCanChooseDirectories:YES];
    if (p.runModal!=NSModalResponseOK) return 0;
    if(!save && p.URL.hasDirectoryPath){browseFolder(p.URL);return 0;}
    buffer=data(p.URL.path);return buffer.length;
}
Key fullbleed_confirm(STR(name),bool tab) {
    NSAlert *a=[NSAlert new];
    a.messageText=[NSString stringWithFormat:@"Save changes to “%@”?",READ(name)];
    a.informativeText=tab?@"You can recover this draft from Tabs → Reopen Closed Tab until you quit FullBleed.":@"Your changes will be lost if you don’t save them.";
    for (NSString *title in @[@"Save",@"Cancel",tab?@"Keep in Closed Tabs":@"Don’t Save"]) [a addButtonWithTitle:title];
    NSInteger result=a.runModal;
    return result==NSAlertFirstButtonReturn?1:result==NSAlertThirdButtonReturn?2:0;
}
bool fullbleed_confirm_replace(void) {
    NSAlert *a=[NSAlert new];a.messageText=@"This file changed on disk. Replace it?";
    [a addButtonWithTitle:@"Cancel"];[a addButtonWithTitle:@"Replace"];
    return a.runModal==NSAlertSecondButtonReturn;
}
// Let Foundation preserve macOS save semantics, including permissions and
// metadata handling. Blood checks the saved bytes before authorizing this write.
bool fullbleed_write(STR(file),STR(text)) {
    NSError *err=nil;
    NSData *bytes=[NSData dataWithBytes:text length:textLen];
    if (![bytes writeToFile:READ(file) options:NSDataWritingAtomic error:&err]) {error(err.localizedDescription);return false;}
    if(locations.count)refreshFolder(NO);
    return true;
}
void fullbleed_send(STR(payload)) {
    NSDictionary *cmd=json(data(READ(payload)));
    NSString *op=cmd[@"op"];

    if([op isEqual:@"storeRatio"]){
        NSMutableDictionary *updated=preferences.mutableCopy;
        updated[@"ratio"]=cmd[@"index"];preferences=updated;
        if(!testing)[defaults setObject:preferences forKey:@"Editor"];
        drawPage();return;
    }
    if([op isEqual:@"sidebarWidth"] || [op isEqual:@"outlineWidth"]){
        if(!testing)[defaults setObject:cmd[@"index"] forKey:[op isEqual:@"sidebarWidth"]?@"SidebarWidth":@"OutlineWidth"];
        drawPage();return;
    }
    if([op isEqual:@"folderAppearance"]){saveFolderAppearance(json(data(cmd[@"text"])));return;}
    if([op isEqual:@"quickPick"]){if(quick && !quick.cols)quickEvent(YES,0,NSMakePoint(10,18+29*[cmd[@"index"] integerValue]));return;}
    if([op isEqual:@"gridPick"] || [op isEqual:@"gridHover"]){
        NSInteger i=[cmd[@"index"] integerValue];
        if(quick.cols && quickEvent(YES,0,NSMakePoint(25+20*(i%10),44+20*(i/10))) && [op isEqual:@"gridPick"])acceptQuick();
        return;
    }
    if([op isEqual:@"focusEditor"]){focusEditor();return;}
    if(settingsCommand(op,cmd))return;
    if([op hasSuffix:@"Folder"] || [op isEqual:@"revealFile"]){folderCommand(op,cmd[@"text"]);return;}
    if ([op isEqual:@"settings"]) {showSettings();return;}
    if ([op isEqual:@"error"]) {error(cmd[@"text"]);return;}
    if ([op isEqual:@"configure"]) {
        appearance=cmd[@"text"];
        preferences=cmd[@"prefs"];
        if (!testing) {
            [defaults setObject:appearance forKey:@"Appearance"];
            [defaults setObject:preferences forKey:@"Editor"];
        }
        editorCommand(cmd);
        return;
    }
    if ([op hasPrefix:@"flush:"]) {
        if ([op isEqual:@"flush:agent"] && !currentAgent([cmd[@"index"] unsignedIntegerValue])) {enqueue(@{@"op":@"cancel"});return;}
        enqueue(@{@"op":@"flushed",@"text":[op substringFromIndex:6],@"path":cmd[@"text"],@"line":cmd[@"index"],@"column":@(agentAccess)});
    } else editorCommand(cmd);
}
void fullbleed_finish(void) {
    setAgentAccess(0);
    if (floating) setPane(@"");
    window.delegate=oldDelegate;
    objc_autoreleasePoolPop(pool);
}
