// The Metal window and its view hierarchy belong to Blood UI. This adapter
// supplies macOS file services, menus, and native TextKit drawing and input.
#import <AppKit/AppKit.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

typedef uint64_t Key;
#define STR(x) const char *x, size_t x##Len
#define READ(x) ([[NSString alloc] initWithBytes:x length:x##Len encoding:NSUTF8StringEncoding] ?: @"")
extern void *blood_mac_nswindow(Key);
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
static NSMutableArray<NSString *> *launchPaths;
static NSURL *resources, *themeFolder;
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
extern void fullbleed_report_error(NSString *message);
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
static NSWindow *settingsWindow;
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
    extern void fullbleed_open_documents(id,id);
    fullbleed_open_documents([event paramDescriptorForKeyword:keyDirectObject],launchPaths);
}
- (BOOL)application:(NSApplication *)app openFile:(NSString *)path {
    extern void fullbleed_open_file(id,id);
    fullbleed_open_file(path,launchPaths);
    return YES;
}
- (void)invoke:(NSMenuItem *)item {
    extern NSString *fullbleed_menu_route(id,bool,bool);
    NSString *op=fullbleed_menu_route(item.representedObject,settingsWindow.isKeyWindow,floating.isKeyWindow);
    enqueue(@{@"op":op});
}
- (void)pickContextItem:(NSMenuItem *)item {contextChoice=item.tag;}
@end

typedef struct {__unsafe_unretained id target, main, pane, mode, side; NSPoint click;} FBDesktop;
FBDesktop fullbleed_desktop(void){return (FBDesktop){bridge,window,floating,mode,detached,contextPoint};}
Key fullbleed_context_choice(void){return contextChoice;}
void fullbleed_begin_menu(NSMenu *menu){
    contextChoice=0;
#ifdef FULLBLEED_UI_TESTS
    if(testContextChoice){
        NSInteger index=[menu indexOfItemWithTitle:testContextChoice];
        testContextChoice=nil;
        if(index>=0)[menu performActionForItemAtIndex:index];
    }
#endif
}
extern NSArray *fullbleed_local_themes(void);
bool fullbleed_testing(void){return testing;}
NSURL *fullbleed_theme_folder(void){return themeFolder;}
static NSInteger agentAccess;
bool fullbleed_set_agent_access(Key);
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

id fullbleed_prepare(Bridge *handler,BOOL test){
    testing=test;
    bridge=handler;
    launchPaths=[NSMutableArray array];
    return launchPaths;
}
id fullbleed_start(Key host,NSDictionary *setup,NSURL *folder){
    queue=[NSMutableArray array];
    window=(__bridge NSWindow *)blood_mac_nswindow(host);
    oldDelegate=window.delegate;window.delegate=bridge;NSApp.delegate=bridge;
    resources=NSBundle.mainBundle.resourceURL;
    if(testing)testHost=host;
#ifdef FULLBLEED_UI_TESTS
    if(testing)testInactive();
#endif
    defaults=NSUserDefaults.standardUserDefaults;
    themeFolder=folder;
    preferences=setup[@"prefs"];
    appearance=setup[@"text"];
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
    launchPaths=nil;
    startEditor();
    return locations;
}
NSMutableArray *fullbleed_queue(void){return queue;}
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
void fullbleed_read(void *dst,size_t len) {if (len==buffer.length && len) memcpy(dst,buffer.bytes,len);}
void fullbleed_place(double x,double y,double bottom,double right,double splitRatio) {
    if(ratio==splitRatio && leftInset==x && rightInset==right && topInset==y && bottomInset==bottom && !NSEqualRects(slot,NSZeroRect))return;
    ratio=splitRatio;leftInset=x;rightInset=right;topInset=y;bottomInset=bottom;
    placePanes();
}
Key fullbleed_access_level(void){return agentAccess;}
// Let Foundation preserve macOS save semantics, including permissions and
// metadata handling. Blood checks the saved bytes before authorizing this write.
bool fullbleed_write(STR(file),STR(text)) {
    NSError *err=nil;
    NSData *bytes=[NSData dataWithBytes:text length:textLen];
    if (![bytes writeToFile:READ(file) options:NSDataWritingAtomic error:&err]) {fullbleed_report_error(err.localizedDescription);return false;}
    if(locations.count)refreshFolder(NO);
    return true;
}
void fullbleed_preferences(NSDictionary *prefs){preferences=prefs;}
void fullbleed_focus_editor(void){focusEditor();}
void fullbleed_configure(NSDictionary *cmd){
    appearance=cmd[@"text"];
    preferences=cmd[@"prefs"];
    configureEditor(cmd);
}
void fullbleed_finish(void) {
    fullbleed_set_agent_access(0);
    if (floating) setPane(@"");
    window.delegate=oldDelegate;
}
NSString *fullbleed_string(STR(value)) NS_RETURNS_NOT_RETAINED;
NSString *fullbleed_string(STR(value)){return READ(value);}
Key fullbleed_string_size(NSString *s){return [s lengthOfBytesUsingEncoding:NSUTF8StringEncoding];}
void fullbleed_string_copy(NSString *s,void *out,size_t n){[s getBytes:out maxLength:n usedLength:NULL encoding:NSUTF8StringEncoding options:0 range:NSMakeRange(0,s.length) remainingRange:NULL];}
void fullbleed_enqueue(id event){enqueue(event);}
