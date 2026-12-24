// The Metal window and its view hierarchy belong to Blood UI. This adapter
// supplies macOS file services, menus, and native TextKit drawing and input.
#import <AppKit/AppKit.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

typedef uint64_t Key;
#define STR(x) const char *x, size_t x##Len
#define READ(x) ([[NSString alloc] initWithBytes:x length:x##Len encoding:NSUTF8StringEncoding] ?: @"")
extern void *blood_mac_nswindow(Key);
extern Key blood_ui_image(Key,Key,const uint8_t *,Key,Key,Key);
extern void *objc_autoreleasePoolPush(void);
extern void objc_autoreleasePoolPop(void *);
static void *pool;
static NSWindow *window;
static NSWindow *floating;
static NSString *detached=@"", *mode=@"split";
static NSRect slot;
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
static void external(NSURL *url) {
    if ([@[@"https",@"http",@"mailto"] containsObject:url.scheme.lowercaseString])
        [NSWorkspace.sharedWorkspace openURL:url];
}

@interface Bridge : NSObject <NSApplicationDelegate,NSWindowDelegate>
@end
static Bridge *bridge;
static NSDictionary *preferences;
static void showSettings(void);
static void updateSettings(void);
static BOOL closeSettings(void);
static BOOL searchSettings(void);
static void testSettings(NSString *);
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
- (void)theme:(NSMenuItem *)item {
    if (!item.representedObject) {[NSWorkspace.sharedWorkspace openURL:themeFolder];return;}
    enqueue(@{@"op":@"theme",@"text":item.representedObject,@"dark":@(dark())});
}
@end

static NSMenu *menu(NSString *name,NSArray *items) {
    NSMenu *m=[[NSMenu alloc] initWithTitle:name];
    [NSApp.mainMenu addItemWithTitle:name action:nil keyEquivalent:@""].submenu=m;
    for (NSArray *spec in items) {
        if (!spec.count) {[m addItem:NSMenuItem.separatorItem];continue;}
        NSMenuItem *item=[m addItemWithTitle:spec[0] action:@selector(invoke:) keyEquivalent:spec.count>3?[spec[1] uppercaseString]:spec[1]];
        item.target=bridge;item.representedObject=spec[2];
        if (spec.count>3) item.keyEquivalentModifierMask=NSEventModifierFlagCommand|NSEventModifierFlagShift;
    }
    return m;
}
static void menus(void) {
    NSApp.mainMenu=[NSMenu new];
    NSMenu *app=menu(@"FullBleed",@[]);
    [app addItemWithTitle:@"About FullBleed" action:@selector(orderFrontStandardAboutPanel:) keyEquivalent:@""];
    [app addItem:NSMenuItem.separatorItem];
    NSMenuItem *settingsItem=[app addItemWithTitle:@"Settings…" action:@selector(invoke:) keyEquivalent:@","];
    settingsItem.target=bridge;settingsItem.representedObject=@"settings";
    [app addItem:NSMenuItem.separatorItem];
    [app addItemWithTitle:@"Hide FullBleed" action:@selector(hide:) keyEquivalent:@"h"];
    [app addItemWithTitle:@"Quit FullBleed" action:@selector(terminate:) keyEquivalent:@"q"];
    menu(@"File",@[@[@"New",@"n",@"new"],@[@"Open…",@"o",@"open"],@[@"Open Folder…",@"o",@"openFolder",@1],@[],
        @[@"Save",@"s",@"save"],@[@"Save As…",@"s",@"saveAs",@1],@[@"Export HTML…",@"e",@"export",@1],
        @[@"Print Preview / PDF…",@"p",@"print"],@[],@[@"Close Tab or Window",@"w",@"close"]]);
    NSMenu *edit=menu(@"Edit",@[@[@"Undo",@"z",@"undo"],@[@"Redo",@"z",@"redo",@1],@[],@[@"Find and Replace…",@"f",@"find"],@[]]);
    [edit addItemWithTitle:@"Cut" action:@selector(cut:) keyEquivalent:@"x"];
    [edit addItemWithTitle:@"Copy" action:@selector(copy:) keyEquivalent:@"c"];
    [edit addItemWithTitle:@"Paste" action:@selector(paste:) keyEquivalent:@"v"];
    [edit addItemWithTitle:@"Select All" action:@selector(selectAll:) keyEquivalent:@"a"];
    NSMenu *format=menu(@"Format",@[@[@"Bold",@"b",@"bold"],@[@"Italic",@"i",@"italic"],@[@"Strikethrough",@"x",@"strike",@1],
        @[@"Highlight",@"",@"highlight"],@[@"Link",@"k",@"link"],@[@"Inline Code",@"e",@"code"],@[@"Code Block / Language…",@"l",@"fence",@1],
        @[@"Mermaid Diagram",@"",@"diagram"],@[@"Equation",@"",@"math"],@[@"Table",@"",@"table"]]);
    NSMenu *callouts=[[NSMenu alloc] initWithTitle:@"Callout"];
    [format addItemWithTitle:@"Callout" action:nil keyEquivalent:@""].submenu=callouts;
    for (NSString *kind in @[@"Note",@"Tip",@"Important",@"Warning",@"Caution"]) {
        BOOL note=[kind isEqual:@"Note"];
        NSMenuItem *item=[callouts addItemWithTitle:kind action:@selector(invoke:) keyEquivalent:note?@"A":@""];
        item.target=bridge;
        item.representedObject=[@"callout:" stringByAppendingString:kind.uppercaseString];
        if (note) item.keyEquivalentModifierMask=NSEventModifierFlagCommand|NSEventModifierFlagShift;
    }
    menu(@"View",@[@[@"Source",@"1",@"write"],@[@"Split",@"2",@"split"],@[@"Preview",@"3",@"read"],@[@"Visual",@"4",@"visual"],
        @[@"Switch Editor",@"",@"flipEditor"],@[],@[@"Toggle Sidebar",@"b",@"sidebar",@1],@[@"Toggle Outline",@"",@"outline"],@[@"Formatting Toolbar",@"f",@"format",@1],@[@"Status Bar",@"/",@"stats"],@[@"Synchronize Scrolling",@"",@"sync"],
        @[@"Theme…",@"",@"themes"],@[],@[@"Side by Side",@"",@"horizontal"],@[@"Stack Vertically",@"",@"vertical"],
        @[@"Swap Panes",@"r",@"swap",@1],@[@"Balance Panes",@"",@"balance"],@[],
        @[@"Pop Out Preview",@"p",@"detachRead",@1],@[@"Pop Out Editor",@"",@"detachWrite"],@[@"Dock Panes",@"",@"dock"],@[],@[@"Zoom In",@"=",@"larger"],@[@"Zoom Out",@"-",@"smaller"],@[@"Actual Size",@"0",@"reset"]]);
    NSMenu *tabs=menu(@"Tabs",@[@[@"New Tab",@"t",@"newTab"],@[@"Reopen Closed Tab",@"t",@"reopen",@1],
        @[@"Previous Tab",@"[",@"prevTab",@1],@[@"Next Tab",@"]",@"nextTab",@1]]);
    for (NSString *op in @[@"nextTab",@"prevTab"]) {
        NSMenuItem *item=[tabs addItemWithTitle:[op isEqual:@"nextTab"]?@"Next Tab":@"Previous Tab" action:@selector(invoke:) keyEquivalent:@"\t"];
        item.keyEquivalentModifierMask=NSEventModifierFlagControl|([op isEqual:@"prevTab"]?NSEventModifierFlagShift:0);
        item.alternate=YES;
        item.representedObject=op;item.target=bridge;
    }
}
void fullbleed_menu(STR(names)) {
    NSMenu *m=[NSMenu new];
    for (NSString *name in json(data(READ(names)))) {
        NSMenuItem *item=[m addItemWithTitle:name action:@selector(theme:) keyEquivalent:@""];
        item.target=bridge;item.representedObject=name;
        if ([name isEqual:appearance]) item.state=NSControlStateValueOn;
    }
    [m addItem:NSMenuItem.separatorItem];
    [m addItemWithTitle:@"Open Themes Folder…" action:@selector(theme:) keyEquivalent:@""].target=bridge;
    [m popUpMenuPositioningItem:nil atLocation:NSMakePoint(window.contentView.bounds.size.width-165,window.contentView.bounds.size.height-45) inView:window.contentView];
}
static BOOL themeHex(id value);
static NSArray *themes(void) {
    NSMutableArray *out=[NSMutableArray array];
    NSMutableArray *urls=[NSMutableArray array];
    for (NSString *key in @[@"Light.json",@"Dark.json"])
        [urls addObject:[resources URLByAppendingPathComponent:key]];
    [urls addObjectsFromArray:[NSFileManager.defaultManager contentsOfDirectoryAtURL:themeFolder includingPropertiesForKeys:nil options:0 error:nil]?:@[]];
    NSMutableSet *names=[NSMutableSet setWithObject:@"System"];
    for (NSURL *file in urls) {
        if (![file.pathExtension.lowercaseString isEqual:@"json"]) continue;
        NSDictionary *t=json([NSData dataWithContentsOfURL:file]);
        if (![t isKindOfClass:NSDictionary.class] || ![t[@"name"] isKindOfClass:NSString.class] ||
            [names containsObject:t[@"name"]] || CFGetTypeID((__bridge CFTypeRef)(t[@"dark"]?:NSNull.null))!=CFBooleanGetTypeID()) continue;
        BOOL ok=YES;
        for (NSString *key in [@"bar panel editor paper ink muted line hover selected accent button buttonText violet blue green gold code" componentsSeparatedByString:@" "])
            if (!themeHex(t[key])) ok=NO;
        if (ok) {
            [names addObject:t[@"name"]];
            [out addObject:[t dictionaryWithValuesForKeys:[@"name dark bar panel editor paper ink muted line hover selected accent button buttonText violet blue green gold code" componentsSeparatedByString:@" "]]];
        }
    }
    return out;
}
static NSInteger agentAccess;
static BOOL setAgentAccess(NSInteger);
#include "settings.m"
#include "gallery.m"
#include "native.m"
#include "agent.m"
#ifdef FULLBLEED_UI_TESTS
#include "../tests/native.m"
#endif

// Offscreen tests must never steal focus from the user's current application.
@interface OffscreenApplication : NSApplication @end
@implementation OffscreenApplication
- (void)activateIgnoringOtherApps:(BOOL)flag {}
- (void)activate {}
@end

// Catch Finder and theme links during Blood's finishLaunching.
void fullbleed_prepare(void) {
    pool=objc_autoreleasePoolPush();
    if(getenv("FULLBLEED_TEST"))[OffscreenApplication sharedApplication];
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
    const int n=224;
    NSBitmapImageRep *rep=[[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:n pixelsHigh:n
        bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace
        bytesPerRow:4*n bitsPerPixel:32];
    if(!rep)return 0;
    [NSGraphicsContext saveGraphicsState];
    NSGraphicsContext.currentContext=[NSGraphicsContext graphicsContextWithBitmapImageRep:rep];
    [NSApp.applicationIconImage drawInRect:NSMakeRect(0,0,n,n)];
    [NSGraphicsContext restoreGraphicsState];
    return blood_ui_image(host,0,rep.bitmapData,n*n*4,n,n);
}
void fullbleed_start(Key host) {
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
    menus();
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
        @"recent":recent});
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
void fullbleed_place(double x,double y,double bottom,double right) {
    if(leftInset==x && rightInset==right && topInset==y && bottomInset==bottom && !NSEqualRects(slot,NSZeroRect))return;
    leftInset=x;rightInset=right;topInset=y;bottomInset=bottom;
    placePanes();
}
void fullbleed_title(STR(title),STR(path),bool dirty,bool night) {
    NSString *next=READ(path);
    if (![document isEqual:next]) {
        document=next;
        if (document.length && !testing) {
            NSMutableArray *items=[[defaults stringArrayForKey:@"Recent"] mutableCopy]?:[NSMutableArray array];
            [items removeObject:document];[items insertObject:document atIndex:0];
            while (items.count>6) [items removeLastObject];
            [defaults setObject:items forKey:@"Recent"];
        }
    }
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
    if (settings && ![settings.window.appearance.name isEqual:name]) settings.window.appearance=window.appearance;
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
Key fullbleed_load(STR(file)) {
    NSString *path=READ(file);
    NSData *bytes=[NSData dataWithContentsOfFile:path];
    if (!bytes || ![[NSString alloc] initWithData:bytes encoding:NSUTF8StringEncoding]) {
        error(@"Couldn’t read this file as UTF-8 text.");return 0;
    }
    buffer=bytes;return buffer.length+1;
}
bool fullbleed_write(STR(file),STR(text),STR(previous),bool compare) {
    NSString *path=READ(file);
    if (compare && ![data(READ(previous)) isEqual:[NSData dataWithContentsOfFile:path]]) {
        NSAlert *a=[NSAlert new];a.messageText=@"This file changed on disk. Replace it?";
        [a addButtonWithTitle:@"Cancel"];[a addButtonWithTitle:@"Replace"];
        if (a.runModal!=NSAlertSecondButtonReturn) return false;
    }
    NSError *err=nil;
    NSData *bytes=data(READ(text));
    if (![bytes writeToFile:path options:NSDataWritingAtomic error:&err]) {error(err.localizedDescription);return false;}
    if(locations.count)refreshFolder(NO);
    return true;
}
void fullbleed_send(STR(payload)) {
    NSDictionary *cmd=json(data(READ(payload)));
    NSString *op=cmd[@"op"];

    if([op hasSuffix:@"Folder"] || [op isEqual:@"revealFile"] || [op isEqual:@"contextFile"]){folderCommand(op,cmd[@"text"]);return;}
    if ([op isEqual:@"settings"]) {showSettings();return;}
    if ([op hasPrefix:@"agent"]) {agentResponse(cmd);return;}
    if ([op isEqual:@"duplicate"]) {error(@"That file is already open in another tab.");return;}
    if ([op isEqual:@"configure"]) {
        appearance=cmd[@"text"];
        preferences=cmd[@"prefs"];
        if (!testing) {
            [defaults setObject:appearance forKey:@"Appearance"];
            [defaults setObject:preferences forKey:@"Editor"];
        }
        editorCommand(cmd);
        updateSettings();
        return;
    }
    if ([op hasPrefix:@"flush:"]) {
        if ([op isEqual:@"flush:agent"] && !currentAgent([cmd[@"index"] unsignedIntegerValue])) {enqueue(@{@"op":@"cancel"});return;}
        enqueue(@{@"op":@"flushed",@"text":[op substringFromIndex:6],@"path":cmd[@"text"],@"line":cmd[@"index"]});
    } else editorCommand(cmd);
}
void fullbleed_finish(void) {
    setAgentAccess(0);
    if (floating) setPane(@"");
    window.delegate=oldDelegate;
    objc_autoreleasePoolPop(pool);
}
