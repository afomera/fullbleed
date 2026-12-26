// Keep the binary transfer separate from pkg/ui's plain-text clipboard.
// The host reads once, then Blood takes exactly that many bytes.
#define FB_IMAGE_LIMIT (24u * 1024u * 1024u)
#define FB_HTML_LIMIT (1024u * 1024u)
static const char *const fb_types[] = {
    "image/png", "image/jpeg", "image/webp", "image/gif", "image/bmp",
    "text/html", "text/html;charset=utf-8", "text/html;charset=UTF-8", NULL
};
typedef struct { uint8_t *data; size_t size; bool html; } FbPaste;
static _Thread_local FbPaste fb_paste;

static void fb_choose_mime(const char **best, const char *mime) {
    for (unsigned i = 0; fb_types[i] && fb_types[i] != *best; i++) {
        if (!strcmp(fb_types[i],mime)) { *best = fb_types[i]; break; }
    }
}

static size_t fb_limit(const char *mime) {
    return !strncmp(mime,"image/",6) ? FB_IMAGE_LIMIT : FB_HTML_LIMIT;
}

// Text may have an HTML alternative. An image-only selection has no
// text prefix. Never expose a file path or treat PNG bytes as UTF-8.
static void fb_local_image(const uint8_t *data, size_t text_len, size_t extra_len) {
    if (!text_len && data && extra_len) {
        uint8_t *copy = malloc(extra_len);
        if (copy) fb_paste = (FbPaste){memcpy(copy,data,extra_len),extra_len,false};
    }
}
