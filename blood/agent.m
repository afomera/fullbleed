// The Settings and startup callbacks share a listener and its directory lock.
// Blood owns their lifetime and all connection state.
extern bool fullbleed_agent_access(int *,size_t,STR(path),bool);
static int agentSockets[2]={-1,-1};
static Key accessEpoch;
static BOOL setAgentAccess(NSInteger level) {
    NSString *path=testing?NSProcessInfo.processInfo.environment[@"FULLBLEED_SOCKET"]:
        [NSHomeDirectory() stringByAppendingPathComponent:@"Library/Caches/app.fullbleed/agent.sock"];
    accessEpoch++;
    if(!fullbleed_agent_access(agentSockets,2,FB_TEXT(path?:@""),level!=0))return NO;
    agentAccess=level;
    return YES;
}
int fullbleed_agent_listener(void){return agentSockets[0];}
Key fullbleed_agent_epoch(void){return accessEpoch;}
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
