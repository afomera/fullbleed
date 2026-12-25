// The Metal window and its view hierarchy belong to Blood UI. This adapter
// supplies macOS file services, menus, and native TextKit drawing and input.
#import <AppKit/AppKit.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

// AppKit swaps these two enum values between arm64 and x86_64.
uint64_t fullbleed_align_center(void) { return NSTextAlignmentCenter; }
uint64_t fullbleed_align_right(void) { return NSTextAlignmentRight; }

typedef uint64_t Key;
extern void *blood_mac_nswindow(Key);
static NSWindow *window;
static NSWindow *floating;
static NSString *detached=@"", *mode=@"split";
static NSPoint contextPoint;
static NSMutableDictionary *sessionState;
// Main-thread callbacks can ask for control state before a window exists.
id fullbleed_session(void){
    if(!sessionState)sessionState=[NSMutableDictionary dictionary];
    return sessionState;
}
static NSString *appearance;
static id oldDelegate;
static BOOL testing;

static void enqueue(NSDictionary *event) {
    [sessionState[@"events"] addObject:event];
    [NSApp postEvent:[NSEvent otherEventWithType:NSEventTypeApplicationDefined location:NSZeroPoint
        modifierFlags:0 timestamp:0 windowNumber:0 context:nil subtype:0 data1:0 data2:0] atStart:NO];
}
extern void fullbleed_report_error(NSString *message);
@interface Bridge : NSObject <NSApplicationDelegate,NSWindowDelegate,NSDraggingDestination>
@end
static Bridge *bridge;
static NSDictionary *preferences;
static NSWindow *settingsWindow;
extern void fullbleed_receive_link(NSString *);
extern void fullbleed_open_documents(id);
extern void fullbleed_open_file(id);
extern void fullbleed_menu_route(id);
extern bool fullbleed_drop_files(id,bool);
static BOOL fileDrag(id<NSDraggingInfo> drag) {
    return [drag.draggingPasteboard.types containsObject:NSPasteboardTypeFileURL];
}
static BOOL acceptFiles(id<NSDraggingInfo> drag,bool commit) {
    if(!(drag.draggingSourceOperationMask & NSDragOperationCopy))return NO;
    NSArray *urls=[drag.draggingPasteboard readObjectsForClasses:@[NSURL.class]
        options:@{NSPasteboardURLReadingFileURLsOnlyKey:@YES}];
    return urls.count && fullbleed_drop_files(urls,commit);
}

@implementation Bridge
- (NSDragOperation)draggingEntered:(id<NSDraggingInfo>)drag {
    return acceptFiles(drag,false)?NSDragOperationCopy:NSDragOperationNone;
}
- (BOOL)performDragOperation:(id<NSDraggingInfo>)drag {return acceptFiles(drag,true);}
- (void)openTheme:(NSAppleEventDescriptor *)event reply:(NSAppleEventDescriptor *)reply {
    fullbleed_receive_link([event paramDescriptorForKeyword:keyDirectObject].stringValue);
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
    fullbleed_open_documents([event paramDescriptorForKeyword:keyDirectObject]);
}
- (BOOL)application:(NSApplication *)app openFile:(NSString *)path {
    fullbleed_open_file(path);
    return YES;
}
- (void)invoke:(NSMenuItem *)item {fullbleed_menu_route(item.representedObject);}
- (void)pickContextItem:(NSMenuItem *)item {sessionState[@"choice"]=@(item.tag);}
@end

typedef struct {__unsafe_unretained id target, main, pane, mode, side; NSPoint click; __unsafe_unretained id settings, appearance;} FBDesktop;
FBDesktop fullbleed_desktop(void){return (FBDesktop){bridge,window,floating,mode,detached,contextPoint,settingsWindow,appearance};}
#ifndef FULLBLEED_UI_TESTS
void fullbleed_begin_menu(NSMenu *menu){}
#endif
bool fullbleed_testing(void){return testing;}
NSURL *fullbleed_theme_folder(void){return sessionState[@"folder"];}
extern NSColor *fullbleed_rgb(NSString *);
#include "gallery.m"
#include "shortcuts.m"
#include "settings.m"
#include "native.m"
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

void fullbleed_prepare(Bridge *handler,BOOL test){
    testing=test;
    bridge=handler;
}
extern bool fullbleed_mouse(id);
void fullbleed_click(NSPoint pt){contextPoint=pt;}
void fullbleed_start(Key host,NSDictionary *setup){
    window=(__bridge NSWindow *)blood_mac_nswindow(host);
    oldDelegate=window.delegate;
    window.delegate=bridge;
    [window registerForDraggedTypes:@[NSPasteboardTypeFileURL]];
    NSApp.delegate=bridge;
#ifdef FULLBLEED_UI_TESTS
    if(testing)testInactive(host);
#endif
    preferences=setup[@"prefs"];
    appearance=setup[@"text"];
    [NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskRightMouseDown|NSEventMaskLeftMouseDown|NSEventMaskOtherMouseDown handler:^NSEvent *(NSEvent *event) {
        return fullbleed_mouse(event)?nil:event;
    }];
    startEditor();
}
#ifndef FULLBLEED_UI_TESTS
void fullbleed_test_shown(void){fprintf(stderr,"WINDOW %ld\n",(long)window.windowNumber);}
#endif
void fullbleed_preferences(NSDictionary *prefs){preferences=prefs;}
void fullbleed_focus_editor(void){focusEditor();}
void fullbleed_finish(void) {
    if (floating) setPane(@"");
    window.delegate=oldDelegate;
}
void fullbleed_enqueue(id event){enqueue(event);}
