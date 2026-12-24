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

Key fullbleed_menu(STR(names),Key checked,STR(anchor)) {
    extern NSMenu *fullbleed_build_context(STR(labels),id,Key);
    NSMenu *menu=fullbleed_build_context(names,namesLen,bridge,checked);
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
id fullbleed_json_value(STR(bytes)){return json([NSData dataWithBytes:bytes length:bytesLen]);}
NSString *fullbleed_json_text(id value){
    if(!value || ![NSJSONSerialization isValidJSONObject:value])return @"null";
    return [[NSString alloc] initWithData:[NSJSONSerialization dataWithJSONObject:value options:0 error:nil] encoding:NSUTF8StringEncoding];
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
void fullbleed_start(Key host) {
    queue=[NSMutableArray array];
    window=(__bridge NSWindow *)blood_mac_nswindow(host);
    oldDelegate=window.delegate;window.delegate=bridge;NSApp.delegate=bridge;
    resources=NSBundle.mainBundle.resourceURL;
    testing=getenv("FULLBLEED_TEST")!=NULL;
    if (testing) {testHost=host;[window setFrameOrigin:NSMakePoint(-4000,-4000)];}
    defaults=NSUserDefaults.standardUserDefaults;
    extern NSMutableDictionary *fullbleed_startup(id,id,id,id,bool,bool);
    NSMutableDictionary *setup=fullbleed_startup(defaults,resources,[NSURL fileURLWithPath:NSHomeDirectory()],
        launchPaths,testing,[NSBundle.mainBundle.bundleIdentifier isEqual:@"app.fullbleed"]);
    NSInteger access=[setup[@"access"] integerValue];
    if(access)setAgentAccess(access);
    themeFolder=setup[@"folder"];
    [setup removeObjectsForKeys:@[@"access",@"folder"]];
    [NSFileManager.defaultManager createDirectoryAtURL:themeFolder withIntermediateDirectories:YES attributes:nil error:nil];
    loadLocations();
    installShortcuts();
    extern NSDictionary *fullbleed_mouse(id,double,double,double,double,double);
    [NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskRightMouseDown|NSEventMaskLeftMouseDown|NSEventMaskOtherMouseDown handler:^NSEvent *(NSEvent *event) {
        if(event.window!=window)return event;
        NSPoint pt=[window.contentView convertPoint:event.locationInWindow fromView:nil];
        NSDictionary *command=fullbleed_mouse(event,pt.x,pt.y,NSHeight(window.contentView.bounds),leftInset,topInset);
        if(!command)return event;
        contextPoint=pt;
        enqueue(command);
        return nil;
    }];
    preferences=setup[@"prefs"];
    appearance=setup[@"text"];
    systemDark=dark();
    [setup addEntriesFromDictionary:@{@"op":@"setup",@"themes":themes(),@"dark":@(systemDark),@"roots":locations}];
    enqueue(setup);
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
    extern void fullbleed_caption(id,id,STR(name),bool,bool,bool,bool);
    fullbleed_caption(window,floating,title,titleLen,dirty,night,[mode isEqual:@"start"],[detached isEqual:@"write"]);
}
Key fullbleed_choose(bool save,STR(name)) {
    extern NSURL *fullbleed_panel(bool,STR(name));
    NSURL *url=fullbleed_panel(save,name,nameLen);
    if(!url)return 0;
    if(!save && url.hasDirectoryPath){browseFolder(url);return 0;}
    buffer=data(url.path);return buffer.length;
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
void fullbleed_width(STR(key),Key points){
    if(!testing)[defaults setInteger:points forKey:READ(key)];
    drawPage();
}
static void storeEditor(NSDictionary *prefs){
    preferences=prefs;
    if(!testing)[defaults setObject:prefs forKey:@"Editor"];
}
void fullbleed_store_editor(STR(payload)){
    storeEditor(fullbleed_json_value(payload,payloadLen));
    drawPage();
}
void fullbleed_focus_editor(void){focusEditor();}
void fullbleed_error(STR(text)){error(READ(text));}
void fullbleed_configure(STR(payload)){
    NSDictionary *cmd=fullbleed_json_value(payload,payloadLen);
    appearance=cmd[@"text"];
    if(!testing)[defaults setObject:appearance forKey:@"Appearance"];
    storeEditor(cmd[@"prefs"]);
    configureEditor(cmd);
}
void fullbleed_flush(STR(op),STR(path),Key index){
    enqueue(@{@"op":@"flushed",@"text":READ(op),@"path":READ(path),@"line":@(index),@"column":@(agentAccess)});
}
void fullbleed_finish(void) {
    setAgentAccess(0);
    if (floating) setPane(@"");
    window.delegate=oldDelegate;
    objc_autoreleasePoolPop(pool);
}
NSString *fullbleed_string(STR(value)) NS_RETURNS_NOT_RETAINED;
NSString *fullbleed_string(STR(value)){return READ(value);}
Key fullbleed_string_size(NSString *s){return [s lengthOfBytesUsingEncoding:NSUTF8StringEncoding];}
void fullbleed_string_copy(NSString *s,void *out,size_t n){[s getBytes:out maxLength:n usedLength:NULL encoding:NSUTF8StringEncoding options:0 range:NSMakeRange(0,s.length) remainingRange:NULL];}
void fullbleed_enqueue(id event){enqueue(event);}
