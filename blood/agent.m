// One local request per connection. Only the main thread owns the editor,
// access level and pending request. Blocking socket I/O runs off that thread.
#import <sys/socket.h>
#import <sys/un.h>
#import <sys/stat.h>
#import <sys/file.h>
#import <unistd.h>
#import <fcntl.h>

// Blood's socket address currently represents IP endpoints. Return an owned
// descriptor for a Darwin Unix-domain connection and let Blood handle all I/O.
int fullbleed_cli_connect(STR(path)){
    struct sockaddr_un addr={.sun_family=AF_UNIX,.sun_len=sizeof(addr)};
    if(!pathLen || pathLen>=sizeof(addr.sun_path) || memchr(path,0,pathLen))return -1;
    memcpy(addr.sun_path,path,pathLen);
    int fd=socket(AF_UNIX,SOCK_STREAM,0);
    if(fd<0)return -1;
    int one=1;
    struct timeval timeout={10,0};
    setsockopt(fd,SOL_SOCKET,SO_NOSIGPIPE,&one,sizeof(one));
    setsockopt(fd,SOL_SOCKET,SO_RCVTIMEO,&timeout,sizeof(timeout));
    setsockopt(fd,SOL_SOCKET,SO_SNDTIMEO,&timeout,sizeof(timeout));
    if(connect(fd,(struct sockaddr *)&addr,sizeof(addr))<0){close(fd);return -1;}
    return fd;
}
bool fullbleed_cli_open(STR(files)){
    @autoreleasepool {
        NSMutableArray *args=[NSMutableArray arrayWithObjects:@"-a",NSBundle.mainBundle.bundlePath,nil];
        for(NSString *file in json(data(READ(files)))){
            NSURL *url=[NSURL fileURLWithPath:file].URLByResolvingSymlinksInPath;
            NSNumber *regular=nil;
            [url getResourceValue:&regular forKey:NSURLIsRegularFileKey error:nil];
            if(!regular.boolValue)return false;
            [args addObject:url.path];
        }
        NSTask *task=[NSTask launchedTaskWithExecutableURL:[NSURL fileURLWithPath:@"/usr/bin/open"] arguments:args error:nil terminationHandler:nil];
        [task waitUntilExit];return task && task.terminationStatus==0;
    }
}

static dispatch_source_t listener;

static NSUInteger agentSerial;
static int agentClient=-1;
static NSDictionary *agentRequest;
static NSString *agentPath;
static NSDictionary *failure(NSString *reason) {return @{@"error":reason};}

static void replyTo(int fd,NSDictionary *result) {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY,0),^{
        NSData *bytes=[NSJSONSerialization dataWithJSONObject:result options:0 error:nil];
        NSUInteger at=0;
        while (at<bytes.length) {
            ssize_t n=send(fd,(const char *)bytes.bytes+at,bytes.length-at,0);
            if (n<=0) break;
            at+=n;
        }
        close(fd);
    });
}
static BOOL currentAgent(NSUInteger serial) {
    return serial==agentSerial && agentClient>=0;
}
static void answer(NSUInteger serial,NSDictionary *result) {
    if (!currentAgent(serial)) return;
    replyTo(agentClient,result);
    agentClient=-1;agentRequest=nil;
}
static void agentResponse(NSDictionary *cmd) {
    NSUInteger serial=[cmd[@"index"] unsignedIntegerValue];
    if (!currentAgent(serial)) return;
    NSString *op=cmd[@"op"];
    if ([op isEqual:@"agentMissing"]) {answer(serial,failure(@"Tab not found. List the open tabs again."));return;}
    if ([op isEqual:@"agentBusy"]) {answer(serial,failure(@"Editor busy. Try again."));return;}
    NSDictionary *tabs=@{@"tabs":cmd[@"tabs"],@"active":cmd[@"active"]};
    if ([agentRequest[@"op"] isEqual:@"list"]) {answer(serial,tabs);return;}
    NSDictionary *active=nil;
    for (NSDictionary *tab in cmd[@"tabs"]) if ([tab[@"id"] isEqual:cmd[@"active"]]) active=tab;
    answer(serial,nativeAgent(agentRequest,active));
}
static NSDictionary *themeAgent(NSDictionary *request) {
    NSArray *local=themes(),*library=availableThemes(local);
    NSString *op=request[@"op"];
    if([op isEqual:@"themes"]){
        NSMutableArray *items=[NSMutableArray array];
        for(NSDictionary *t in library)
            [items addObject:@{@"name":t[@"name"],@"dark":t[@"dark"],@"installed":@([local containsObject:t])}];
        return @{@"themes":items,@"appearance":appearance,@"active":palette[@"name"]?:@"",
                 @"light":preferences[@"light_theme"]?:@"Light",@"dark":preferences[@"dark_theme"]?:@"Dark"};
    }
    if([op isEqual:@"theme_pair"]){
        NSDictionary *day=namedTheme(library,request[@"light"]),*night=namedTheme(library,request[@"dark"]);
        if(!day || !night || [day[@"dark"] boolValue] || ![night[@"dark"] boolValue])
            return failure(@"Choose one light theme and one dark theme from themes.");
        NSArray *names=installPalettes(@[day,night]);
        if(!names)return failure(@"Could not install the pair.");
        useThemePair(names[0],names[1]);
        return @{@"appearance":@"System",@"light":names[0],@"dark":names[1]};
    }
    NSString *name=request[@"name"];
    if([op isEqual:@"theme_use"]){
        if(![@"System" isEqual:name]){
            NSDictionary *theme=namedTheme(library,name);
            if(!theme)return failure(@"Unknown theme. Use themes to list names.");
            name=installPalettes(@[theme]).firstObject;
            if(!name)return failure(@"Could not install the theme.");
        }
        enqueue(@{@"op":@"theme",@"text":name,@"themes":themes(),@"dark":@(dark())});
        return @{@"appearance":name};
    }
    NSDictionary *base=namedTheme(library,request[@"base"]),*colors=request[@"colors"];
    if(!base)return failure(@"Choose a base from themes.");
    if(![colors isKindOfClass:NSDictionary.class])return failure(@"Expected color overrides.");
    extern Key fullbleed_override_theme(const void *,size_t,const void *,size_t);
    NSData *input=[NSJSONSerialization dataWithJSONObject:base options:0 error:nil];
    NSData *changes=[NSJSONSerialization dataWithJSONObject:colors options:0 error:nil];
    NSMutableDictionary *draft=[bloodJSON(fullbleed_override_theme(input.bytes,input.length,changes.bytes,changes.length)) mutableCopy];
    if(!draft)return failure(@"Use palette color keys and #RRGGBB values.");
    if([op isEqual:@"theme_create"]){
        if(![name isKindOfClass:NSString.class])return failure(@"Expected a theme name.");
        name=[name stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        NSString *problem=saveTheme(draft,name);
        if(problem)return failure(problem);
        draft[@"name"]=name;
        enqueue(@{@"op":@"theme",@"text":appearance,@"themes":themes(),@"dark":@(dark())});
    }
    return @{@"palette":draft,@"contrast":themeContrast(draft)};
}
extern Key fullbleed_command_access(const char *,size_t);
static void processAgent(NSUInteger serial,id request) {
    if (!currentAgent(serial)) return;
    if (![request isKindOfClass:NSDictionary.class]) {answer(serial,failure(@"Invalid request."));return;}
    NSString *op=request[@"op"];
    Key required=[op isKindOfClass:NSString.class]?fullbleed_command_access(op.UTF8String,[op lengthOfBytesUsingEncoding:NSUTF8StringEncoding]):0;
    if(!required){answer(serial,failure(@"Unknown command."));return;}
    if(agentAccess<required){
        answer(serial,failure(@"Read only. Choose Read & Edit in Settings → General."));return;
    }
    if([op hasPrefix:@"theme"]){answer(serial,themeAgent(request));return;}
    NSNumber *target=request[@"id"]?:@0;
    if (![target isKindOfClass:NSNumber.class] || target.doubleValue!=target.unsignedIntValue) {
        answer(serial,failure(@"Invalid tab ID."));return;
    }
    agentRequest=request;
    enqueue(@{@"op":@"agent",@"text":op,@"line":@(serial),@"generation":target});
}
static void acceptAgent(int fd) {
    int client=accept(fd,NULL,NULL);
    if (client<0) return;
    int one=1;
    setsockopt(client,SOL_SOCKET,SO_NOSIGPIPE,&one,sizeof(one));
    struct timeval timeout={3,0};
    setsockopt(client,SOL_SOCKET,SO_RCVTIMEO,&timeout,sizeof(timeout));
    setsockopt(client,SOL_SOCKET,SO_SNDTIMEO,&timeout,sizeof(timeout));
    fcntl(client,F_SETFL,0);
    uid_t uid;gid_t gid;
    if (getpeereid(client,&uid,&gid) || uid!=geteuid()) {close(client);return;}
    if (agentClient>=0) {replyTo(client,failure(@"Another request is in progress."));return;}
    agentClient=client;
    NSUInteger serial=++agentSerial;
    int reader=dup(client);
    if (reader<0) {answer(serial,failure(@"Unable to read request."));return;}
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY,0),^{
        NSMutableData *input=[NSMutableData data];
        char buf[16384];ssize_t n;
        do {
            n=recv(reader,buf,sizeof(buf),0);
            if (n>0) [input appendBytes:buf length:n];
        } while (n>0 && input.length<=4*1024*1024);
        close(reader);
        id request=n==0?json(input):nil;
        dispatch_async(dispatch_get_main_queue(),^{processAgent(serial,request);});
    });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,8*NSEC_PER_SEC),dispatch_get_main_queue(),^{
        answer(serial,failure(@"Timed out. Read the document again before retrying."));
    });
}
static BOOL setAgentAccess(NSInteger level) {
    answer(agentSerial,failure(@"Access changed."));
    agentAccess=0;
    if (listener && !level) {
        unlink(agentPath.fileSystemRepresentation);
        dispatch_source_cancel(listener);listener=nil;
    }
    if (level && !listener) {
        NSString *folder=[NSHomeDirectory() stringByAppendingPathComponent:@"Library/Caches/app.fullbleed"];
        agentPath=[folder stringByAppendingPathComponent:@"agent.sock"];
        if (testing) {
            agentPath=NSProcessInfo.processInfo.environment[@"FULLBLEED_SOCKET"];
            if (!agentPath.length) return NO;
            folder=agentPath.stringByDeletingLastPathComponent;
        }
        const char *dir=folder.fileSystemRepresentation;
        struct stat info;
        if (mkdir(dir,0700) && errno!=EEXIST) return NO;
        if (lstat(dir,&info) || !S_ISDIR(info.st_mode) || info.st_uid!=geteuid() || (info.st_mode&077)) return NO;
        struct sockaddr_un addr={.sun_family=AF_UNIX,.sun_len=sizeof(addr)};
        if (strlcpy(addr.sun_path,agentPath.fileSystemRepresentation,sizeof(addr.sun_path))>=sizeof(addr.sun_path)) return NO;
        int lock=open(dir,O_RDONLY|O_DIRECTORY|O_NOFOLLOW);
        if (lock<0 || flock(lock,LOCK_EX|LOCK_NB)) {if(lock>=0) close(lock);return NO;}
        int fd=socket(AF_UNIX,SOCK_STREAM,0);
        if (!lstat(addr.sun_path,&info) && S_ISSOCK(info.st_mode)) unlink(addr.sun_path);
        if (fd<0 || bind(fd,(struct sockaddr *)&addr,sizeof(addr)) || listen(fd,4) || fcntl(fd,F_SETFL,O_NONBLOCK)) {
            if (fd>=0) close(fd);close(lock);return NO;
        }
        listener=dispatch_source_create(DISPATCH_SOURCE_TYPE_READ,fd,0,dispatch_get_main_queue());
        dispatch_source_set_event_handler(listener,^{acceptAgent(fd);});
        dispatch_source_set_cancel_handler(listener,^{close(fd);close(lock);});
        dispatch_resume(listener);
    }
    agentAccess=level;
    return YES;
}
