// Immutable grammar table and owned byte buffers for the Blood interpreter.
#include <stdint.h>
#include <stdlib.h>
#include <stdio.h>
#include <string.h>
#include <compression.h>
#include "rules.h"

typedef uint64_t U;
typedef const unsigned char *Bytes;
static uint32_t table[RAW_SIZE/4+1];
static const uint32_t *const offsets=table+INDEX_START;
static int ready;

// Called serially by the main-thread TextKit renderer.
static int prepare(void) {
    if(ready)return 1;
    if(compression_decode_buffer((uint8_t *)table,sizeof table,packed,sizeof packed,
                                 NULL,COMPRESSION_LZMA)!=RAW_SIZE)return 0;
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
U fb_rx_count(void){return RX_COUNT;}
U fb_rx_pattern(U id,unsigned char *target,size_t capacity){
    if(id>=RX_COUNT)return 0;
    size_t n=offsets[id+1]-offsets[id]-1;
    if(n && capacity>=n)memcpy(target,(Bytes)table+offsets[id],n);
    return n;
}
