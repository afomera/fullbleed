// GdkPixbuf and curl do blocking work on a worker. Blood owns the document
// cache, transfer budget, local file reads, GPU uploads and view lifecycle.
#include <curl/curl.h>
#include <dlfcn.h>
#include <gdk-pixbuf/gdk-pixbuf.h>
#include <stdint.h>
#include <string.h>

typedef struct {
    GByteArray *input;
    GdkPixbuf *result;
    GdkPixbufAnimationIter *frames;
    gint delay;
    char *url, *path;
    guint limit;
    gint done, cancelled, invalid;
    gboolean figure;
} Picture;

static size_t receive(void *data, size_t unit, size_t count, void *userdata) {
    Picture *p = userdata;
    if (unit != 1 || count > p->limit - p->input->len || g_atomic_int_get(&p->cancelled)) return 0;
    g_byte_array_append(p->input, data, count);
    return count;
}

// Debian versions its libcurl symbols by TLS backend. Fedora exports
// the same libcurl.so.4 ABI without those versions. Resolve once on the
// first remote request, keeping local images independent of the network stack.
static struct {
    __typeof__(&curl_easy_init) init;
    __typeof__(&curl_easy_setopt) option;
    __typeof__(&curl_easy_perform) perform;
    __typeof__(&curl_easy_getinfo) info;
    __typeof__(&curl_easy_cleanup) cleanup;
} http;

static gboolean load_http(void) {
    static gsize state;
    if (g_once_init_enter(&state)) {
        void *lib = dlopen("libcurl.so.4", RTLD_NOW | RTLD_LOCAL);
        if (lib) {
            http.init = dlsym(lib, "curl_easy_init");
            http.option = dlsym(lib, "curl_easy_setopt");
            http.perform = dlsym(lib, "curl_easy_perform");
            http.info = dlsym(lib, "curl_easy_getinfo");
            http.cleanup = dlsym(lib, "curl_easy_cleanup");
        }
        g_once_init_leave(&state, http.init && http.option && http.perform && http.info && http.cleanup ? 1 : 2);
    }
    return state == 1;
}

static gboolean fetch(Picture *p) {
    if (!load_http()) return FALSE;
    CURL *c = http.init();
    if (!c) return FALSE;
    long code = 0;
    gboolean ok = !http.option(c, CURLOPT_URL, p->url) &&
        !http.option(c, CURLOPT_PROTOCOLS_STR, "http,https") &&
        !http.option(c, CURLOPT_REDIR_PROTOCOLS_STR, "http,https") &&
        !http.option(c, CURLOPT_DISALLOW_USERNAME_IN_URL, 1L) &&
        !http.option(c, CURLOPT_FOLLOWLOCATION, 1L) &&
        !http.option(c, CURLOPT_MAXREDIRS, 5L) &&
        !http.option(c, CURLOPT_NOSIGNAL, 1L) &&
        !http.option(c, CURLOPT_TIMEOUT, 25L) &&
        !http.option(c, CURLOPT_MAXFILESIZE_LARGE, (curl_off_t)p->limit) &&
        !http.option(c, CURLOPT_WRITEFUNCTION, receive) &&
        !http.option(c, CURLOPT_WRITEDATA, p) &&
        !http.perform(c) && !http.info(c, CURLINFO_RESPONSE_CODE, &code) &&
        code >= 200 && code < 300;
    http.cleanup(c);
    return ok;
}

static void bounds(GdkPixbufLoader *loader, int w, int h, Picture *p) {
    if (w < 1 || h < 1 || w > 32768 || h > 32768 || (long)w*h > 32000000) {
        p->invalid = 1;
        gdk_pixbuf_loader_set_size(loader, 1, 1);
    } else if (MAX(w,h) > 2048) {
        gdk_pixbuf_loader_set_size(loader, MAX(1,w*2048/MAX(w,h)), MAX(1,h*2048/MAX(w,h)));
    } else if (p->figure) {
        // Keep small labels sharp on high-density displays and when zoomed.
        int side = MIN(2048, MAX(w,h)*2);
        gdk_pixbuf_loader_set_size(loader, MAX(1,w*side/MAX(w,h)), MAX(1,h*side/MAX(w,h)));
    }
}

// The GIF loader can ignore size-prepared. Normalize the composited
// frame before crossing the bridge, including when copying a still PNG.
static GdkPixbuf *raster(GdkPixbuf *buf, int limit) {
    if (!buf) return NULL;
    int w=gdk_pixbuf_get_width(buf), h=gdk_pixbuf_get_height(buf), side=MAX(w,h);
    if (w<1 || h<1 || side>32768 || (long)w*h>32000000) return NULL;
    GdkPixbuf *scaled=side>limit ? gdk_pixbuf_scale_simple(buf,MAX(1,w*limit/side),MAX(1,h*limit/side),
        GDK_INTERP_NEAREST) : g_object_ref(buf);
    if (!scaled || gdk_pixbuf_get_has_alpha(scaled)) return scaled;
    GdkPixbuf *rgba=gdk_pixbuf_add_alpha(scaled,FALSE,0,0,0);
    g_object_unref(scaled);
    return rgba;
}

// GdkPixbuf maintains disposal, transparency, timing and finite loop counts.
// The iterator owns the animation and is touched by one worker at a time.
static void sample(Picture *p) {
    p->result=raster(gdk_pixbuf_animation_iter_get_pixbuf(p->frames),1536);
    p->delay=gdk_pixbuf_animation_iter_get_delay_time(p->frames);
}

// Only FullBleed's own generated artwork can reach the SVG loader. Files
// and network responses always go through the explicit raster allowlist.
static const char *decode(Picture *p) {
    const guint8 *data = p->input->data;
    guint len = p->input->len;
    if (len < 12) return NULL;
    const char *type =
        p->figure ? "svg" :
        !memcmp(data,"\x89PNG\r\n\x1a\n",8) ? "png" :
        !memcmp(data,"\xff\xd8\xff",3) ? "jpeg" :
        !memcmp(data,"RIFF",4) && !memcmp(data+8,"WEBP",4) ? "webp" :
        !memcmp(data,"GIF8",4) ? "gif" :
        !memcmp(data,"BM",2) ? "bmp" : NULL;
    if (!type) return NULL;
    GdkPixbufLoader *loader = gdk_pixbuf_loader_new_with_type(type,NULL);
    if (!loader) return NULL;
    g_signal_connect(loader,"size-prepared",G_CALLBACK(bounds),p);
    gboolean ok = gdk_pixbuf_loader_write(loader,data,len,NULL);
    if (gdk_pixbuf_loader_close(loader,NULL) && ok && !p->invalid) {
        GdkPixbufAnimation *anim=!strcmp(type,"gif") ? gdk_pixbuf_loader_get_animation(loader) : NULL;
        if (p->limit && anim && !gdk_pixbuf_animation_is_static_image(anim))
            p->frames=gdk_pixbuf_animation_get_iter(anim,NULL);
        if (p->frames) sample(p);
        else p->result=raster(gdk_pixbuf_loader_get_pixbuf(loader),2048);
    }
    g_object_unref(loader);
    return p->result ? type : NULL;
}

// Validate the bytes using the same raster-only loader and pixel limits
// as Preview. The attachment itself retains its original resolution.
uint64_t fb_picture_validate(const guint8 *data, uint64_t len) {
    if (!data || !len || len > G_MAXUINT) return 0;
    GByteArray bytes = { (guint8 *)data, (guint)len };
    Picture p = { .input = &bytes };
    const char *type = decode(&p);
    if (!type) return 0;
    g_object_unref(p.result);
    return !strcmp(type,"png") ? 1 : !strcmp(type,"jpeg") ? 2 :
           !strcmp(type,"webp") ? 3 : !strcmp(type,"gif") ? 4 : 5;
}

extern void fb_picture_read(uint64_t, const guint8 *, uint64_t);

void fb_picture_supply(Picture *p, const guint8 *bytes, uint64_t len) {
    if (len<=p->limit && !g_atomic_int_get(&p->cancelled)) g_byte_array_append(p->input,bytes,len);
}

static void worker(gpointer arg, gpointer unused) {
    Picture *p = arg;
    (void)unused;
    if (p->path && !g_atomic_int_get(&p->cancelled)) fb_picture_read((uintptr_t)p,(guint8 *)p->path,strlen(p->path));
    g_free(p->path);
    if ((!p->url || fetch(p)) && !g_atomic_int_get(&p->cancelled)) decode(p);
    if (!p->result || p->figure) g_clear_pointer(&p->input,g_byte_array_unref);
    g_free(p->url);
    g_atomic_int_set(&p->done,1);
}

uint64_t fb_picture_start(const guint8 *data, uint64_t len, uint64_t source, uint64_t limit) {
    if (!len || len > limit || limit > G_MAXUINT) return 0;
    static GThreadPool *pool;
    if (!pool) pool=g_thread_pool_new(worker,NULL,2,FALSE,NULL);
    if (!pool) return 0;
    Picture *p = g_new0(Picture,1);
    p->limit = limit;
    p->input = g_byte_array_new();
    p->figure = source == 2;
    if (source == 1) p->url = g_strndup((const char *)data,len);
    else if (source == 3) p->path = g_strndup((const char *)data,len);
    else g_byte_array_append(p->input,data,len);
    g_thread_pool_push(pool,p,NULL);
    return (uintptr_t)p;
}

uint64_t fb_picture_poll(Picture *p, uint64_t cancel, uint64_t *size, uint64_t n) {
    if (cancel) g_atomic_int_set(&p->cancelled,1);
    if (!g_atomic_int_get(&p->done)) return 0;
    if (p->result && n>=2) {
        size[0] = gdk_pixbuf_get_width(p->result);
        size[1] = gdk_pixbuf_get_height(p->result);
        if (n>=3) size[2] = p->input ? p->input->len : 0;
        if (n>=4) size[3] = p->frames && p->delay>=0 ? MAX(33,p->delay) : 0;
    }
    return 1;
}

void fb_picture_source(Picture *p, guint8 *dst, uint64_t capacity) {
    if (p->input && p->input->len==capacity) memcpy(dst,p->input->data,capacity);
}

// Re-encode the exact raster we decoded earlier. Never copy arbitrary
// original bytes, metadata or animated frames into a shared document.
uint64_t fb_picture_png(const guint8 *src, uint64_t len, guint8 *dst, uint64_t cap, uint64_t generated) {
    if (!len || len>G_MAXUINT) return 0;
    GByteArray input = {(guint8 *)src,(guint)len};
    Picture p = {.input=&input, .figure=generated==1};
    decode(&p);
    if (!p.result) return 0;
    gchar *data = NULL;
    gsize n = 0;
    if (gdk_pixbuf_save_to_buffer(p.result,&data,&n,"png",NULL,"compression","2",NULL) && n<=cap)
        memcpy(dst,data,n);
    else n = 0;
    g_free(data);
    g_object_unref(p.result);
    return n;
}

static void consume(Picture *p, guint8 *rgba, uint64_t capacity) {
    g_clear_pointer(&p->input,g_byte_array_unref);
    if (p->result) {
        int stride = gdk_pixbuf_get_rowstride(p->result), row = gdk_pixbuf_get_width(p->result)*4;
        int h = gdk_pixbuf_get_height(p->result);
        const guint8 *pixels = gdk_pixbuf_read_pixels(p->result);
        if (capacity == (uint64_t)row*h) {
            for (int i=0;i<h;i++) memcpy(rgba+row*i,pixels+stride*i,row);
        }
        g_clear_object(&p->result);
    }
}

// A retained iterator stays idle until Blood schedules the next frame.
void fb_picture_frame(Picture *p, guint8 *rgba, uint64_t capacity) {
    consume(p,rgba,capacity);
}

static void advance(gpointer data, gpointer unused) {
    Picture *p=data;
    (void)unused;
    if (!g_atomic_int_get(&p->cancelled)) {
        gdk_pixbuf_animation_iter_advance(p->frames,NULL);
        sample(p);
    }
    g_atomic_int_set(&p->done,1);
}

void fb_picture_advance(Picture *p) {
    static GThreadPool *pool;
    if (!pool) pool=g_thread_pool_new(advance,NULL,2,FALSE,NULL);
    g_atomic_int_set(&p->done,0);
    if (pool) g_thread_pool_push(pool,p,NULL);
    else g_atomic_int_set(&p->done,1);
}

void fb_picture_take(Picture *p, guint8 *rgba, uint64_t capacity) {
    consume(p,rgba,capacity);
    g_clear_object(&p->frames);
    g_free(p);
}
