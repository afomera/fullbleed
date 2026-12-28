// Shared by pkg/ui's glyph atlas and its independent width measurer.
// Keep HarfBuzz clusters in logical UTF-8 offsets. FriBidi supplies levels,
// never presentation forms (HarfBuzz handles joining and mirroring).
#pragma once
#include <fribidi/fribidi.h>
#include <hb.h>

typedef struct {
    uint32_t offset, slot;
    hb_script_t script;
    FriBidiLevel level;
} FbChar;

typedef struct {
    uint32_t glyph, cluster, slot;
    float advance, dx, dy;
} FbGlyph;

typedef hb_font_t *(*FbLookup)(void *, uint32_t);
typedef void (*FbEmit)(void *, FbGlyph);

static bool fb_mixed(const uint8_t *s, uint32_t len) {
    // Avoid allocations for ordinary Latin text, symbols and CJK.
    for (uint32_t i = 0; i < len; ++i) {
        if (s[i] < 0xd6) continue;
        uint32_t c = ui_utf8_scalar_at(s, len, i);
        if ((c >= 0x590 && c <= 0x8ff) || (c >= 0x200e && c <= 0x200f) ||
            (c >= 0x202a && c <= 0x202e) || (c >= 0x2066 && c <= 0x2069) ||
            (c >= 0xfb1d && c <= 0xfdff) || (c >= 0xfe70 && c <= 0xfeff) ||
            (c >= 0x10800 && c <= 0x10fff) || (c >= 0x1e800 && c <= 0x1efff)) return true;
    }
    return false;
}

// A single run is homogeneous in embedding level, script and face.
// Reorder these runs, never the bytes or the scalars inside a grapheme.
static bool fb_shape_line(const uint8_t *s, uint32_t len, hb_buffer_t *buf,
                          hb_font_t *primary, hb_font_t *fallback, bool fixed, void *ctx,
                          FbLookup lookup, FbEmit emit, float *width) {
    if (len > 1048576 || !fb_mixed(s,len)) return false;
    FriBidiChar *chars = malloc(sizeof(*chars)*len);
    FriBidiCharType *types = malloc(sizeof(*types)*len);
    FriBidiBracketType *brackets = malloc(sizeof(*brackets)*len);
    FriBidiLevel *levels = malloc(sizeof(*levels)*len);
    FriBidiStrIndex *order = malloc(sizeof(*order)*len);
    FbChar *items = malloc(sizeof(*items)*(len+1));
    bool ok = false;
    if (!chars || !types || !brackets || !levels || !order || !items) goto done;
    int n = 0;
    for (uint32_t i = 0; i < len; ++i) {
        if ((s[i] & 0xc0) == 0x80) continue;
        chars[n] = ui_utf8_scalar_at(s,len,i);
        order[n] = n;
        items[n++].offset = i;
    }
    items[n].offset = len;
    FriBidiParType base = FRIBIDI_PAR_ON;
    // HarfBuzz positions nonspacing marks. FriBidi's default NSM reorder
    // would split a joining run at every marked letter.
    fribidi_get_bidi_types(chars,n,types);
    fribidi_get_bracket_types(chars,n,types,brackets);
    if (!fribidi_get_par_embedding_levels_ex(types,brackets,n,&base,levels) ||
        !fribidi_reorder_line(0,types,n,0,base,levels,NULL,order)) goto done;
    for (int i = 0; i < n; ++i) {
        hb_codepoint_t c = chars[i], glyph;
        hb_script_t script = hb_unicode_script(hb_unicode_funcs_get_default(),c);
        uint32_t slot = 0;
        if (!hb_font_get_nominal_glyph(primary,c,&glyph)) {
            slot = fallback && hb_font_get_nominal_glyph(fallback,c,&glyph) ? 1 : fb_symbol_slot(c);
        }
        if (i && (script == HB_SCRIPT_INHERITED || c == 0x640 || c == 0x200c || c == 0x200d)) {
            slot = items[i-1].slot;
            script = items[i-1].script;
        }
        items[i].slot = slot;
        items[i].script = script;
        items[i].level = levels[i];
    }
    *width = 0;
    for (int i = 0; i < n;) {
        int a = order[i++], b = a+1;
        FbChar run = items[a];
        while (i < n) {
            int next = order[i];
            if (items[next].level != run.level || items[next].slot != run.slot ||
                items[next].script != run.script || (next != a-1 && next != b)) break;
            if (next < a) --a; else ++b;
            ++i;
        }
        hb_font_t *font = run.slot == 0 ? primary : run.slot == 1 ? fallback : lookup(ctx,run.slot);
        if (!font) { font = primary; run.slot = 0; }
        // Match pkg/ui's fixed-width shaping and control handling on mixed
        // lines, retaining required ligatures such as Arabic lam-alef.
        static const hb_feature_t mono[] = {
            {HB_TAG('l','i','g','a'),0,HB_FEATURE_GLOBAL_START,HB_FEATURE_GLOBAL_END},
            {HB_TAG('c','l','i','g'),0,HB_FEATURE_GLOBAL_START,HB_FEATURE_GLOBAL_END},
        };
        hb_buffer_clear_contents(buf);
        hb_buffer_set_cluster_level(buf,HB_BUFFER_CLUSTER_LEVEL_MONOTONE_CHARACTERS);
        hb_buffer_add_utf8(buf,(const char *)s,(int)len,items[a].offset,(int)(items[b].offset-items[a].offset));
        hb_buffer_set_direction(buf,run.level & 1 ? HB_DIRECTION_RTL : HB_DIRECTION_LTR);
        hb_buffer_set_script(buf,run.script);
        hb_buffer_guess_segment_properties(buf);
        hb_shape(font,buf,fixed ? mono : NULL,fixed ? 2 : 0);
        unsigned count = 0;
        const hb_glyph_info_t *info = hb_buffer_get_glyph_infos(buf,&count);
        const hb_glyph_position_t *pos = hb_buffer_get_glyph_positions(buf,NULL);
        for (unsigned j = 0; j < count; ++j) {
            FbGlyph g = {info[j].codepoint,info[j].cluster,run.slot,
                         pos[j].x_advance/64.f,pos[j].x_offset/64.f,pos[j].y_offset/64.f};
            uint8_t ch = s[g.cluster];
            if (ch == '\t' || ch == '\r' || ch == '\n') {
                g.advance = 0;
                if (ch == '\t' && hb_font_get_nominal_glyph(primary,' ',&g.glyph))
                    g.advance = hb_font_get_glyph_h_advance(primary,g.glyph)/64.f;
                if (!g.advance) continue;
                g.slot = 0;
            }
            if (emit) emit(ctx,g);
            *width += g.advance;
        }
    }
    ok = true;
done:
    free(items); free(order); free(levels); free(brackets); free(types); free(chars);
    return ok;
}
