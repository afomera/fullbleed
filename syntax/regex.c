// Byte-oriented FFI for the Blood interpreter. Only bounded regex searches,
// immutable table access and the last match's captured byte ranges live here.
#include "oniguruma.h"
#include <stdint.h>
#include <stdlib.h>
#include <stdio.h>
#include <string.h>
#include <compression.h>
#include "rules.h"

typedef uint64_t U;
typedef const unsigned char *Bytes;
typedef struct {
    OnigRegex regex;
    OnigRegion *region;
    U generation;
    int result;
} Cached;
static Cached cache[RX_COUNT];
static U generation;
static uint32_t table[RAW_SIZE/4+1];
static const uint32_t *const offsets=table+INDEX_START;
static OnigRegion *selected, *candidate;
static OnigMatchParam *limits;
static int ready;

// Called serially by the main-thread TextKit renderer.
static int prepare(void) {
    if(ready)return 1;
    if(compression_decode_buffer((uint8_t *)table,sizeof table,packed,sizeof packed,
                                 NULL,COMPRESSION_LZMA)!=RAW_SIZE)return 0;
    OnigEncoding encoding=ONIG_ENCODING_UTF8;
    if(onig_initialize(&encoding,1)!=ONIG_NORMAL)return 0;
    selected=onig_region_new();
    limits=onig_new_match_param();
    onig_set_retry_limit_in_search_of_match_param(limits,500000);
    onig_set_retry_limit_in_match_of_match_param(limits,100000);
    onig_set_match_stack_limit_size_of_match_param(limits,1<<20);
    ready=1;
    return 1;
}
U fb_rx_catalog(void){return (uintptr_t)strdup(catalog);}
U fb_rx_copy(Bytes s,size_t n){return (uintptr_t)strndup((const char*)s,n);}
U fb_rx_start(const char *key,size_t n){
    if(!prepare())return 0;
    for(size_t i=0;i<sizeof(tags)/sizeof(tags[0]);i++){
        if(strlen(tags[i].tag)==n && !memcmp(key,tags[i].tag,n))return tags[i].start;
    }
    return 0;
}
U fb_rx_word(U offset){return offset<offsets[0]/4?table[offset]:0;}
void fb_rx_next(void){generation++;}
void fb_rx_select(void){onig_region_copy(selected,candidate);}
U fb_rx_group(U n){
    if(n>=(U)selected->num_regs || selected->beg[n]<0)return 0;
    return ((U)selected->beg[n]+1)*1000000+selected->end[n];
}

U fb_rx_pattern(U id,unsigned char *target,size_t capacity){
    if(id>=RX_COUNT)return 0;
    size_t n=offsets[id+1]-offsets[id]-1;
    if(n && capacity>=n)memcpy(target,(Bytes)table+offsets[id],n);
    return n;
}
static OnigRegex compile(U id,_Bool custom,Bytes p,size_t n){
    if(!custom){p=(Bytes)table+offsets[id];n=offsets[id+1]-offsets[id]-1;}
    if(!n)p=(Bytes)"";
    Bytes end=p+n;
    OnigRegex rx=NULL;
    OnigErrorInfo error;
    int status=onig_new(&rx,p,end,ONIG_OPTION_CAPTURE_GROUP,ONIG_ENCODING_UTF8,ONIG_SYNTAX_DEFAULT,&error);
    return status==ONIG_NORMAL?rx:NULL;
}
U fb_rx_search(U id,Bytes source,size_t n,U origin,U end,U pos,_Bool custom,Bytes pattern,size_t length){
    if(id>=RX_COUNT || origin>end || end>n || pos>end-origin)return 0;
    Cached *c=&cache[id];
    if(!c->region)c->region=onig_region_new();
    candidate=c->region;
    if(custom || c->generation!=generation || (c->result>=0 && (U)c->result<pos)){
        OnigRegex rx=custom?compile(id,1,pattern,length):c->regex;
        if(!custom && !rx)rx=c->regex=compile(id,0,NULL,0);
        c->generation=custom?0:generation;
        c->result=rx?onig_search_with_param(rx,source+origin,source+end,source+origin+pos,
                        source+end,candidate,ONIG_OPTION_NONE,limits):ONIG_MISMATCH;
        if(custom && rx)onig_free(rx);
    }
    if(c->result<0 || candidate->beg[0]<0 || candidate->end[0]<candidate->beg[0])return 0;
    return ((U)candidate->beg[0]+1)*1000000+candidate->end[0];
}
