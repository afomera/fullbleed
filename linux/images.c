// GdkPixbuf and curl do blocking work on a worker. Blood owns the document
// cache, transfer budget, local file reads, GPU uploads and view lifecycle.
#include <curl/curl.h>
#include <gdk-pixbuf/gdk-pixbuf.h>
#include <stdint.h>
#include <string.h>

typedef struct {
    GByteArray *input;
    GdkPixbuf *result;
    char *url;
    guint limit;
    gint done, cancelled, invalid;
} Picture;

static size_t receive(void *data, size_t unit, size_t count, void *userdata) {
    Picture *p = userdata;
    if (unit != 1 || count > p->limit - p->input->len || g_atomic_int_get(&p->cancelled)) return 0;
    g_byte_array_append(p->input, data, count);
    return count;
}

static gboolean fetch(Picture *p) {
    CURL *c = curl_easy_init();
    if (!c) return FALSE;
    long code = 0;
    gboolean ok = !curl_easy_setopt(c, CURLOPT_URL, p->url) &&
        !curl_easy_setopt(c, CURLOPT_PROTOCOLS_STR, "http,https") &&
        !curl_easy_setopt(c, CURLOPT_REDIR_PROTOCOLS_STR, "http,https") &&
        !curl_easy_setopt(c, CURLOPT_DISALLOW_USERNAME_IN_URL, 1L) &&
        !curl_easy_setopt(c, CURLOPT_FOLLOWLOCATION, 1L) &&
        !curl_easy_setopt(c, CURLOPT_MAXREDIRS, 5L) &&
        !curl_easy_setopt(c, CURLOPT_NOSIGNAL, 1L) &&
        !curl_easy_setopt(c, CURLOPT_TIMEOUT, 25L) &&
        !curl_easy_setopt(c, CURLOPT_MAXFILESIZE_LARGE, (curl_off_t)p->limit) &&
        !curl_easy_setopt(c, CURLOPT_WRITEFUNCTION, receive) &&
        !curl_easy_setopt(c, CURLOPT_WRITEDATA, p) &&
        !curl_easy_perform(c) && !curl_easy_getinfo(c, CURLINFO_RESPONSE_CODE, &code) &&
        code >= 200 && code < 300;
    curl_easy_cleanup(c);
    return ok;
}

static void bounds(GdkPixbufLoader *loader, int w, int h, Picture *p) {
    if (w < 1 || h < 1 || w > 32768 || h > 32768 || (long)w*h > 32000000) {
        p->invalid = 1;
        gdk_pixbuf_loader_set_size(loader, 1, 1);
    } else if (MAX(w,h) > 2048) {
        gdk_pixbuf_loader_set_size(loader, MAX(1,w*2048/MAX(w,h)), MAX(1,h*2048/MAX(w,h)));
    }
}

// Explicit raster codecs only. Never hand arbitrary markup to SVG loaders.
static void decode(Picture *p) {
    const guint8 *data = p->input->data;
    guint len = p->input->len;
    if (len < 12) return;
    const char *type =
        !memcmp(data,"\x89PNG\r\n\x1a\n",8) ? "png" :
        !memcmp(data,"\xff\xd8\xff",3) ? "jpeg" :
        !memcmp(data,"RIFF",4) && !memcmp(data+8,"WEBP",4) ? "webp" :
        !memcmp(data,"GIF8",4) ? "gif" :
        !memcmp(data,"BM",2) ? "bmp" : NULL;
    if (!type) return;
    GdkPixbufLoader *loader = gdk_pixbuf_loader_new_with_type(type,NULL);
    if (!loader) return;
    g_signal_connect(loader,"size-prepared",G_CALLBACK(bounds),p);
    gboolean ok = gdk_pixbuf_loader_write(loader,data,len,NULL);
    if (gdk_pixbuf_loader_close(loader,NULL) && ok && !p->invalid) {
        GdkPixbuf *buf = gdk_pixbuf_loader_get_pixbuf(loader);
        if (buf && gdk_pixbuf_get_width(buf) <= 2048 && gdk_pixbuf_get_height(buf) <= 2048)
            p->result = gdk_pixbuf_get_has_alpha(buf) ? g_object_ref(buf) : gdk_pixbuf_add_alpha(buf,FALSE,0,0,0);
    }
    g_object_unref(loader);
}

static gpointer worker(gpointer arg) {
    Picture *p = arg;
    if ((!p->url || fetch(p)) && !g_atomic_int_get(&p->cancelled)) decode(p);
    g_byte_array_unref(p->input);
    g_free(p->url);
    g_atomic_int_set(&p->done,1);
    return NULL;
}

uint64_t fb_picture_start(const guint8 *data, uint64_t len, uint64_t remote, uint64_t limit) {
    if (!len || len > limit || limit > G_MAXUINT) return 0;
    Picture *p = g_new0(Picture,1);
    p->limit = limit;
    p->input = g_byte_array_new();
    if (remote) p->url = g_strndup((const char *)data,len);
    else g_byte_array_append(p->input,data,len);
    GThread *thread = g_thread_try_new("image",worker,p,NULL);
    if (!thread) {g_byte_array_unref(p->input);g_free(p->url);g_free(p);return 0;}
    g_thread_unref(thread);
    return (uintptr_t)p;
}

uint64_t fb_picture_poll(Picture *p, uint64_t cancel, uint64_t *size, uint64_t n) {
    if (cancel) g_atomic_int_set(&p->cancelled,1);
    if (!g_atomic_int_get(&p->done)) return 0;
    if (p->result && n==2) {
        size[0] = gdk_pixbuf_get_width(p->result);
        size[1] = gdk_pixbuf_get_height(p->result);
    }
    return 1;
}

// Exactly one take follows a completed poll, even for discarded work.
void fb_picture_take(Picture *p, guint8 *rgba, uint64_t capacity) {
    if (p->result) {
        int stride = gdk_pixbuf_get_rowstride(p->result), row = gdk_pixbuf_get_width(p->result)*4;
        int h = gdk_pixbuf_get_height(p->result);
        const guint8 *pixels = gdk_pixbuf_read_pixels(p->result);
        if (capacity == (uint64_t)row*h) {
            for (int i=0;i<h;i++) memcpy(rgba+row*i,pixels+stride*i,row);
        }
        g_object_unref(p->result);
    }
    g_free(p);
}
