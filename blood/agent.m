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
static NSData *agentRequest;
static NSString *agentPath;
static NSDictionary *failure(NSString *reason) {return @{@"error":reason};}

static void replyBytes(int fd,NSData *bytes) {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY,0),^{
        NSUInteger at=0;
        while (at<bytes.length) {
            ssize_t n=send(fd,(const char *)bytes.bytes+at,bytes.length-at,0);
            if (n<=0) break;
            at+=n;
        }
        close(fd);
    });
}
static void replyTo(int fd,NSDictionary *result) {
    replyBytes(fd,[NSJSONSerialization dataWithJSONObject:result options:0 error:nil]);
}
static BOOL currentAgent(NSUInteger serial) {
    return serial==agentSerial && agentClient>=0;
}
static void answer(NSUInteger serial,NSDictionary *result) {
    if (!currentAgent(serial)) return;
    replyTo(agentClient,result);
    agentClient=-1;agentRequest=nil;
}
// Blood consumes the request after the editor event queue has drained.
// Changing access, timing out or closing the socket invalidates its serial.
Key fullbleed_agent_input(Key serial){
    if(!currentAgent(serial))return 0;
    buffer=agentRequest;return buffer.length;
}
void fullbleed_agent_reply(Key serial,STR(result)){
    if(!currentAgent(serial))return;
    replyBytes(agentClient,[NSData dataWithBytes:result length:resultLen]);
    agentClient=-1;agentRequest=nil;
}
Key fullbleed_agent_selection(Key tab,STR(body)){
    if(generation.unsignedLongLongValue!=tab || sourceText.hasMarkedText || pageText.hasMarkedText ||
        ![sourceText.string isEqual:READ(body)])return 0;
    NSRange r=sourceText.selectedRange;
    buffer=[NSJSONSerialization dataWithJSONObject:@{@"revision":revision,@"from":@(r.location),
        @"to":@(NSMaxRange(r)),@"text":[sourceText.string substringWithRange:r]} options:0 error:nil];
    return buffer.length;
}
Key fullbleed_agent_apply(STR(plan)){
    applyChange(json(data(READ(plan))));
    buffer=data(revision);return buffer.length;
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
        dispatch_async(dispatch_get_main_queue(),^{
            if(!currentAgent(serial))return;
            if(n!=0 || !input.length){answer(serial,failure(@"Invalid request."));return;}
            agentRequest=input;
            enqueue(@{@"op":@"agent",@"line":@(serial)});
        });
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
