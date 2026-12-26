// Shared by the Linux host's measurement and raster paths. Only ask
// Fontconfig for the coverage list when both fast-path faces lack a glyph.
// The ordering is immutable for the process lifetime: cached shaped runs
// keep the index, never a pointer into the evictable sized-font cache.
#pragma once
#include <pthread.h>
#include <fontconfig/fontconfig.h>

#define FB_EXTRA_SLOT (UI_FACE_SLOTS + 2u)
static pthread_once_t fb_fonts_once = PTHREAD_ONCE_INIT;
static FcFontSet *fb_fonts;

static void fb_load_fonts(void) {
    FcPattern *pat = FcPatternCreate();
    if (!pat) return;
    FcPatternAddString(pat, FC_FAMILY, (const FcChar8 *)"sans-serif");
    FcPatternAddInteger(pat, FC_WEIGHT, FC_WEIGHT_REGULAR);
    FcConfigSubstitute(NULL, pat, FcMatchPattern);
    FcDefaultSubstitute(pat);
    FcResult result;
    fb_fonts = FcFontSort(NULL, pat, FcTrue, NULL, &result);
    FcPatternDestroy(pat);
}

static uint32_t fb_symbol_slot(uint32_t scalar) {
    pthread_once(&fb_fonts_once, fb_load_fonts);
    if (!fb_fonts) return 0;
    for (int i = 0; i < fb_fonts->nfont && i < (int)(65536u - FB_EXTRA_SLOT); ++i) {
        FcCharSet *coverage;
        FcBool scalable;
        FcPattern *font = fb_fonts->fonts[i];
        if (FcPatternGetCharSet(font, FC_CHARSET, 0, &coverage) == FcResultMatch &&
            FcCharSetHasChar(coverage, scalar) &&
            FcPatternGetBool(font, FC_SCALABLE, 0, &scalable) == FcResultMatch && scalable)
            return FB_EXTRA_SLOT + (uint32_t)i;
    }
    return 0;
}

static bool fb_symbol_file(uint32_t slot, char *path, size_t cap, int *index) {
    uint32_t i = slot - FB_EXTRA_SLOT;
    if (!fb_fonts || i >= (uint32_t)fb_fonts->nfont) return false;
    FcPattern *font = fb_fonts->fonts[i];
    FcChar8 *file;
    if (FcPatternGetString(font, FC_FILE, 0, &file) != FcResultMatch || !file) return false;
    if (FcPatternGetInteger(font, FC_INDEX, 0, index) != FcResultMatch) *index = 0;
    int len = snprintf(path, cap, "%s", (const char *)file);
    return len > 0 && (size_t)len < cap;
}

// A proportional fallback must not push later source characters out of
// their cells. Arrows and technical symbols each occupy one editor column.
#include <hb.h>
static float fb_advance(hb_font_t *font, bool mono, uint32_t scalar, float advance) {
    hb_codepoint_t cell;
    if (mono && scalar >= 0x2190 && scalar <= 0x23ff &&
        hb_font_get_nominal_glyph(font, 'M', &cell))
        return (float)hb_font_get_glyph_h_advance(font, cell) / 64.0f;
    return advance;
}
