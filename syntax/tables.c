// Immutable grammar table and owned byte buffers for the Blood interpreter.
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#ifdef __linux__
#include <lzma.h>
#else
#include <compression.h>
#endif
#include "rules.h"

typedef uint64_t U;
typedef const unsigned char *Bytes;
static uint32_t table[RAW_SIZE/4+1];
static uint32_t offsets[RX_COUNT+1];
static int ready;

// Called serially by the UI thread.
static int prepare(void) {
    if(ready)return 1;
#ifdef __linux__
    uint64_t limit=64ULL<<20;
    size_t in=0,out=0;
    if(lzma_stream_buffer_decode(&limit,0,NULL,packed,&in,sizeof packed,(uint8_t*)table,&out,sizeof table)!=LZMA_OK
       || in!=sizeof packed || out!=RAW_SIZE)return 0;
#else
    if(compression_decode_buffer((uint8_t *)table,sizeof table,packed,sizeof packed,
                                 NULL,COMPRESSION_LZMA)!=RAW_SIZE)return 0;
#endif
    // Rebuild the byte index once instead of shipping 10k absolute offsets.
    Bytes data=(Bytes)table;
    offsets[0]=PATTERN_START;
    for(size_t i=0;i<RX_COUNT;i++){
        Bytes end=memchr(data+offsets[i],0,RAW_SIZE-offsets[i]);
        if(!end)return 0;
        offsets[i+1]=(uint32_t)(end-data)+1;
    }
    if(offsets[RX_COUNT]!=RAW_SIZE)return 0;
    ready=1;
    return 1;
}
U fb_rx_catalog(void){return prepare()?(uintptr_t)strdup((const char*)(table+WORD_COUNT)):0;}
#ifdef __linux__
// Move the FFI result into Blood's byte buffer. A zero-length probe
// leaves the allocation with the caller until the second call.
U fb_rx_read(U raw,unsigned char *target,size_t capacity){
    char *s=(char*)(uintptr_t)raw;
    size_t n=strlen(s);
    if(capacity>=n){memcpy(target,s,n);free(s);}
    return n;
}
#endif
U fb_rx_copy(Bytes s,size_t n){return (uintptr_t)strndup((const char*)s,n);}
U fb_rx_aliases(void){return prepare()?ALIAS_START:0;}
U fb_rx_word(U offset){return offset<WORD_COUNT?table[offset]:0;}
U fb_rx_count(void){return RX_COUNT;}
U fb_rx_pattern(U id,unsigned char *target,size_t capacity){
    if(!ready || id>=RX_COUNT)return 0;
    size_t n=offsets[id+1]-offsets[id]-1;
    if(n && capacity>=n)memcpy(target,(Bytes)table+offsets[id],n);
    return n;
}
