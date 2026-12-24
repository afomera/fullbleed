extern bool fullbleed_agent_access(int *,size_t,bool,bool);
static int agentSockets[2]={-1,-1};
static Key accessEpoch;
static BOOL setAgentAccess(NSInteger level) {
    accessEpoch++;
    if(!fullbleed_agent_access(agentSockets,2,testing,level!=0))return NO;
    agentAccess=level;
    return YES;
}
int fullbleed_agent_listener(void){return agentSockets[0];}
Key fullbleed_agent_epoch(void){return accessEpoch;}
typedef struct {Key tab; __unsafe_unretained id source,shown,version;} FBAgentDraft;
FBAgentDraft fullbleed_agent_draft(void){return (FBAgentDraft){generation.unsignedLongLongValue,sourceText,pageText,revision};}
void fullbleed_agent_apply(NSRange range,NSString *text,NSRange selected){edit(range,text,selected);}
