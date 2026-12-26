// Optional X11 input methods. Without a selected, running engine we leave
// events to XKB Compose. Wayland uses the compositor's text-input-v3.
#include <dlfcn.h>
#include <gio/gio.h>
#include <stdbool.h>
#include <stdint.h>
#include <string.h>

typedef void (*Emit)(void *host, const char *text, int cursor);
typedef struct {
    GObject *input;
    void *host;
    Emit emit;
    bool active;
    int x, y, w, h;
    char *surrounding;
    int cursor, anchor; // Unicode character offsets in surrounding
} Client;

extern void fb_desktop_ime_delete(void *host, int offset, int count);
extern void fb_desktop_ime_forward(void *host, uint32_t sym, uint32_t state);

// Both modules register process-wide GTypes. Load only the selected backend
// and keep it resident. Their public client methods share these signatures.
static struct {
    void (*focus_in)(GObject *);
    void (*focus_out)(GObject *);
    void (*reset)(GObject *);
    void (*cursor)(GObject *, int, int, int, int);
} im;
static struct {
    void (*init)(void);
    GObject *(*bus_new)(void);
    gboolean (*bus_is_connected)(GObject *);
    GObject *(*bus_create_input_context)(GObject *, const char *);
    void (*input_context_set_capabilities)(GObject *, guint);
    gboolean (*input_context_process_key_event)(GObject *, guint, guint, guint);
    const char *(*text_get_text)(void *);
    GObject *(*text_new_from_string)(const char *);
    void (*input_context_set_surrounding_text)(GObject *, GObject *, guint, guint);
    gboolean (*input_context_needs_surrounding_text)(GObject *);
} ibus;
static GObject *bus;
static GMainContext *loop;

static struct {
    GObject *(*new_client)(void);
    gboolean (*is_valid)(GObject *);
    void (*set_display)(GObject *, const char *);
    void (*set_program)(GObject *, const char *);
    void (*set_capability)(GObject *, guint64);
    void (*set_surrounding_text)(GObject *, char *, guint, guint);
    void (*set_use_batch_process_key_event)(GObject *, gboolean);
    gboolean (*process_key_sync)(GObject *, guint32, guint32, guint32, gboolean, guint32);
} fcitx;

static bool load_backend(void) {
    const char *module = g_getenv("GTK_IM_MODULE");
    const char *modifiers = g_getenv("XMODIFIERS");
    if (!g_strcmp0(module, "fcitx") || !g_strcmp0(module, "fcitx5") ||
        (g_strcmp0(module, "ibus") && (!g_strcmp0(modifiers, "@im=fcitx") ||
                                      !g_strcmp0(modifiers, "@im=fcitx5")))) {
        void *lib = dlopen("libFcitx5GClient.so.2", RTLD_NOW | RTLD_LOCAL);
        if (!lib) return false;
#define LOAD(slot, name) if (!(slot = dlsym(lib, "fcitx_g_client_" #name))) return false
        LOAD(im.focus_in, focus_in);
        LOAD(im.focus_out, focus_out);
        LOAD(im.reset, reset);
        LOAD(im.cursor, set_cursor_rect);
        LOAD(fcitx.new_client, new);
        LOAD(fcitx.is_valid, is_valid);
        LOAD(fcitx.set_display, set_display);
        LOAD(fcitx.set_program, set_program);
        LOAD(fcitx.set_capability, set_capability);
        LOAD(fcitx.set_surrounding_text, set_surrounding_text);
        LOAD(fcitx.process_key_sync, process_key_sync);
#undef LOAD
        fcitx.set_use_batch_process_key_event = dlsym(lib, "fcitx_g_client_set_use_batch_process_key_event");
        return true;
    }
    if (g_strcmp0(module, "ibus") && g_strcmp0(modifiers, "@im=ibus") && !g_getenv("IBUS_ADDRESS")) return false;
    void *lib = dlopen("libibus-1.0.so.5", RTLD_NOW | RTLD_LOCAL);
    if (!lib) return false;
#define LOAD(slot, name) if (!(slot = dlsym(lib, "ibus_" #name))) return false
    LOAD(im.focus_in, input_context_focus_in);
    LOAD(im.focus_out, input_context_focus_out);
    LOAD(im.reset, input_context_reset);
    LOAD(im.cursor, input_context_set_cursor_location);
    LOAD(ibus.init, init);
    LOAD(ibus.bus_new, bus_new);
    LOAD(ibus.bus_is_connected, bus_is_connected);
    LOAD(ibus.bus_create_input_context, bus_create_input_context);
    LOAD(ibus.input_context_set_capabilities, input_context_set_capabilities);
    LOAD(ibus.input_context_process_key_event, input_context_process_key_event);
    LOAD(ibus.text_get_text, text_get_text);
    LOAD(ibus.text_new_from_string, text_new_from_string);
    LOAD(ibus.input_context_set_surrounding_text, input_context_set_surrounding_text);
    LOAD(ibus.input_context_needs_surrounding_text, input_context_needs_surrounding_text);
#undef LOAD
    // Avoid dispatching unrelated application callbacks during key events.
    loop = g_main_context_new();
    g_main_context_push_thread_default(loop);
    ibus.init();
    bus = ibus.bus_new();
    g_main_context_pop_thread_default(loop);
    return bus != NULL;
}

static void send_surrounding(GObject *input, Client *c) {
    if (!c->active || !c->surrounding) return;
    if (fcitx.new_client) {
        if (fcitx.is_valid(input))
            fcitx.set_surrounding_text(input, c->surrounding, c->cursor, c->anchor);
    } else if (ibus.input_context_needs_surrounding_text(input)) {
        GObject *text = g_object_ref_sink(ibus.text_new_from_string(c->surrounding));
        ibus.input_context_set_surrounding_text(input, text, c->cursor, c->anchor);
        g_object_unref(text);
    }
}

void fb_desktop_ibus_surrounding(void *client, const char *text, int cursor, int anchor) {
    Client *c = client;
    if (!c || !c->active) return;
    if (!text || cursor < 0 || anchor < 0 || (size_t)MAX(cursor, anchor) > strlen(text) ||
        !g_utf8_validate(text, -1, NULL) || (text[cursor] & 0xc0) == 0x80 || (text[anchor] & 0xc0) == 0x80) {
        text = "";
        cursor = anchor = 0;
    }
    cursor = g_utf8_pointer_to_offset(text, text + cursor);
    anchor = g_utf8_pointer_to_offset(text, text + anchor);
    if (c->cursor == cursor && c->anchor == anchor && !g_strcmp0(c->surrounding, text)) return;
    g_free(c->surrounding);
    c->surrounding = g_strdup(text);
    c->cursor = cursor;
    c->anchor = anchor;
    send_surrounding(c->input, c);
}

static void delete_surrounding(GObject *input, gint offset, guint count, Client *c) {
    (void)input;
    if (!c->active || !c->surrounding || !count) return;
    gint64 start = (gint64)c->cursor + offset;
    if (start < 0 || start + count > g_utf8_strlen(c->surrounding, -1)) return;
    const char *cursor = g_utf8_offset_to_pointer(c->surrounding, c->cursor);
    const char *from = g_utf8_offset_to_pointer(c->surrounding, start);
    const char *to = g_utf8_offset_to_pointer(from, count);
    fb_desktop_ime_delete(c->host, from - cursor, to - from);
    // A repeat request must wait for a fresh snapshot from the editor.
    g_clear_pointer(&c->surrounding, g_free);
}

static void commit(GObject *input, void *text, Client *c) {
    (void)input;
    if (c->active) c->emit(c->host, fcitx.new_client ? text : ibus.text_get_text(text), -1);
}

static void hide(GObject *input, Client *c) {
    (void)input;
    if (c->active) c->emit(c->host, "", 0);
}

static void forward(GObject *input, guint sym, guint code_or_state, guint state_or_release, Client *c) {
    (void)input;
    bool release = fcitx.new_client ? state_or_release : (state_or_release & (1u << 30));
    if (c->active && !release)
        fb_desktop_ime_forward(c->host, sym, fcitx.new_client ? code_or_state : state_or_release);
}

static void preedit(GObject *input, void *text, guint cursor, gboolean visible, Client *c) {
    (void)input;
    if (!c->active) return;
    const char *str = visible ? ibus.text_get_text(text) : "";
    // IBus reports character indexes. Blood uses UTF-8 byte offsets.
    glong chars = g_utf8_strlen(str, -1);
    c->emit(c->host, str, g_utf8_offset_to_pointer(str, MIN(chars, cursor)) - str);
}

static void formatted_preedit(GObject *input, GPtrArray *items, gint cursor, Client *c) {
    (void)input;
    if (!c->active) return;
    // FcitxGPreeditItem splits preedit into style runs, with one byte cursor.
    typedef struct { char *string; gint32 type; } Item;
    GString *text = g_string_new(NULL);
    for (guint i = 0; i < items->len; i++) {
        Item *item = g_ptr_array_index(items, i);
        g_string_append(text, item->string);
    }
    if (cursor < 0 || (size_t)cursor > text->len) cursor = text->len;
    c->emit(c->host, text->str, cursor);
    g_string_free(text, TRUE);
}

static void connected(GObject *input, Client *c) {
    // Preedit | FormattedPreedit | SurroundingText | Multiline
    fcitx.set_capability(input, 2u | 16u | 64u | (1ULL << 35));
    if (!c->active) return;
    im.focus_in(input);
    if (c->h) im.cursor(input, c->x, c->y, c->w, c->h);
    send_surrounding(input, c);
}

static bool ready(Client *c) {
    return fcitx.new_client ? fcitx.is_valid(c->input) : ibus.bus_is_connected(bus);
}

void *fb_desktop_ibus_new(void *host, Emit emit) {
    static bool tried, loaded;
    if (!tried) {
        tried = true;
        loaded = load_backend();
    }
    if (!loaded) return NULL;
    GObject *input;
    if (fcitx.new_client) {
        // GClient connects asynchronously and watches for daemon restarts.
        input = fcitx.new_client();
        if (!input) return NULL;
        fcitx.set_program(input, "fullbleed");
        fcitx.set_display(input, "x11:");
        if (fcitx.set_use_batch_process_key_event)
            fcitx.set_use_batch_process_key_event(input, TRUE);
    } else {
        if (!ibus.bus_is_connected(bus)) return NULL;
        g_main_context_push_thread_default(loop);
        input = ibus.bus_create_input_context(bus, "FullBleed");
        g_main_context_pop_thread_default(loop);
        if (!input) return NULL;
        g_dbus_proxy_set_default_timeout(G_DBUS_PROXY(input), 1500);
    }
    Client *c = g_new0(Client, 1);
    c->input = input;
    c->host = host;
    c->emit = emit;
    g_signal_connect(input, "delete-surrounding-text", G_CALLBACK(delete_surrounding), c);
    g_signal_connect(input, fcitx.new_client ? "forward-key" : "forward-key-event", G_CALLBACK(forward), c);
    if (fcitx.new_client) {
        g_signal_connect(input, "connected", G_CALLBACK(connected), c);
        g_signal_connect(input, "commit-string", G_CALLBACK(commit), c);
        g_signal_connect(input, "update-formatted-preedit", G_CALLBACK(formatted_preedit), c);
    } else {
        g_signal_connect(input, "commit-text", G_CALLBACK(commit), c);
        g_signal_connect(input, "update-preedit-text", G_CALLBACK(preedit), c);
        g_signal_connect(input, "hide-preedit-text", G_CALLBACK(hide), c);
        g_signal_connect(input, "require-surrounding-text", G_CALLBACK(send_surrounding), c);
        // Preedit text | Focus | Surrounding text | Synchronous key processing
        ibus.input_context_set_capabilities(input, 1u | 8u | 32u | 128u);
    }
    return c;
}

void fb_desktop_ibus_reset(void *client) {
    Client *c = client;
    if (!c) return;
    if (ready(c)) im.reset(c->input);
    c->emit(c->host, "", 0);
}

void fb_desktop_ibus_focus(void *client, bool active) {
    Client *c = client;
    if (!c || c->active == active) return;
    c->active = active;
    if (active) {
        if (ready(c)) im.focus_in(c->input);
    } else {
        fb_desktop_ibus_reset(c);
        if (ready(c)) im.focus_out(c->input);
        g_clear_pointer(&c->surrounding, g_free);
    }
}

void fb_desktop_ibus_free(void *client) {
    Client *c = client;
    if (!c) return;
    g_signal_handlers_disconnect_by_data(c->input, c);
    g_object_unref(c->input);
    g_free(c->surrounding);
    g_free(c);
}

void fb_desktop_ibus_cursor(void *client, int x, int y, int w, int h) {
    Client *c = client;
    if (!c || !c->active) return;
    c->x = x; c->y = y; c->w = w; c->h = h;
    if (ready(c)) im.cursor(c->input, x, y, w, h);
}

void fb_desktop_ibus_pump(void) {
    if (loop) for (int i = 0; i < 16 && g_main_context_iteration(loop, FALSE); i++) {}
}

bool fb_desktop_ibus_key(void *client, uint32_t sym, uint32_t code, uint32_t state, uint32_t time) {
    Client *c = client;
    if (!c || !c->active || !ready(c)) return false;
    if (fcitx.new_client) {
        // The shell supplies evdev codes and the IBus release mask. Fcitx
        // expects X11 hardware keycodes and a separate release flag.
        return fcitx.process_key_sync(c->input, sym, code + 8, state & 0xffffu,
                                      (state >> 30) & 1u, time);
    }
    gboolean handled = ibus.input_context_process_key_event(c->input, sym, code, state);
    // Deliver commit and preedit in order, before processing the next X event.
    fb_desktop_ibus_pump();
    return handled;
}
