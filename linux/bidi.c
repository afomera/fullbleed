// Return resolved levels by UTF-8 byte for Blood's styled spans. Store the
// paragraph direction in the high bit so wrapped rows retain their base.
#include <stdint.h>
#include <string.h>
#include <glib.h>
#include <fribidi/fribidi.h>

uint64_t fb_desktop_levels(const uint8_t *text, uint64_t len, uint8_t *out, uint64_t cap) {
    if (!len || len > cap || len > INT32_MAX) return 0;
    glong n = 0;
    gunichar *chars = g_utf8_to_ucs4_fast((const char *)text,len,&n);
    if (!chars || !n) { g_free(chars); return 0; }
    FriBidiLevel *levels = g_new(FriBidiLevel,n);
    FriBidiParType base = FRIBIDI_PAR_ON;
    int ok = fribidi_log2vis(chars,(int)n,&base,NULL,NULL,NULL,levels);
    if (ok) {
        const char *p = (const char *)text;
        for (glong i = 0; i < n; ++i) {
            const char *next = g_utf8_next_char(p);
            memset(out,levels[i] | (FRIBIDI_IS_RTL(base) ? 128 : 0),next-p);
            out += next-p;
            p = next;
        }
    }
    g_free(levels); g_free(chars);
    return ok != 0;
}
