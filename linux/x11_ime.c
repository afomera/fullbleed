// Optional X11 input method. Keep XKB Compose when IBus isn't selected or
// installed. Wayland clients already use the compositor's text-input-v3.
#include <dlfcn.h>
#include <gio/gio.h>
#include <stdbool.h>
#include <stdint.h>

typedef void (*Emit)(void *host, const char *text, int cursor);
typedef struct {
    GDBusProxy *input;
    void *host;
    Emit emit;
    bool active;
} Client;

// IBus registers process-wide GTypes, so keep its module and connection alive.
static struct {
    void (*init)(void);
    GObject *(*bus_new)(void);
    gboolean (*bus_is_connected)(GObject *);
    GDBusProxy *(*bus_create_input_context)(GObject *, const char *);
    void (*input_context_set_capabilities)(GDBusProxy *, guint);
    void (*input_context_set_cursor_location)(GDBusProxy *, int, int, int, int);
    void (*input_context_focus_in)(GDBusProxy *);
    void (*input_context_focus_out)(GDBusProxy *);
    void (*input_context_reset)(GDBusProxy *);
    gboolean (*input_context_process_key_event)(GDBusProxy *, guint, guint, guint);
    const char *(*text_get_text)(void *);
} api;
static GObject *bus;
static GMainContext *loop;

static bool connect_bus(void) {
    static bool tried;
    if (!tried) {
        tried = true;
        if (g_strcmp0(g_getenv("GTK_IM_MODULE"), "ibus") &&
            g_strcmp0(g_getenv("XMODIFIERS"), "@im=ibus") && !g_getenv("IBUS_ADDRESS")) return false;
        void *lib = dlopen("libibus-1.0.so.5", RTLD_NOW | RTLD_LOCAL);
        if (!lib) return false;
#define LOAD(name) if (!(api.name = dlsym(lib, "ibus_" #name))) return false
        LOAD(init);
        LOAD(bus_new);
        LOAD(bus_is_connected);
        LOAD(bus_create_input_context);
        LOAD(input_context_set_capabilities);
        LOAD(input_context_set_cursor_location);
        LOAD(input_context_focus_in);
        LOAD(input_context_focus_out);
        LOAD(input_context_reset);
        LOAD(input_context_process_key_event);
        LOAD(text_get_text);
#undef LOAD
        // Avoid dispatching unrelated application callbacks during key events.
        loop = g_main_context_new();
        g_main_context_push_thread_default(loop);
        api.init();
        bus = api.bus_new();
        g_main_context_pop_thread_default(loop);
    }
    return bus && api.bus_is_connected(bus);
}

static void commit(GDBusProxy *input, void *text, Client *c) {
    (void)input;
    if (c->active) c->emit(c->host, api.text_get_text(text), -1);
}

static void hide(GDBusProxy *input, Client *c) {
    (void)input;
    if (c->active) c->emit(c->host, "", 0);
}

static void preedit(GDBusProxy *input, void *text, guint cursor, gboolean visible, Client *c) {
    (void)input;
    if (!c->active) return;
    const char *str = visible ? api.text_get_text(text) : "";
    // IBus reports character indexes. Blood uses UTF-8 byte offsets.
    glong chars = g_utf8_strlen(str, -1);
    c->emit(c->host, str, g_utf8_offset_to_pointer(str, MIN(chars, cursor)) - str);
}

void *fb_desktop_ibus_new(void *host, Emit emit) {
    if (!connect_bus()) return NULL;
    g_main_context_push_thread_default(loop);
    GDBusProxy *input = api.bus_create_input_context(bus, "FullBleed");
    g_main_context_pop_thread_default(loop);
    if (!input) return NULL;
    Client *c = g_new0(Client, 1);
    g_dbus_proxy_set_default_timeout(input, 1500);
    c->input = input;
    c->host = host;
    c->emit = emit;
    g_signal_connect(input, "commit-text", G_CALLBACK(commit), c);
    g_signal_connect(input, "update-preedit-text", G_CALLBACK(preedit), c);
    g_signal_connect(input, "hide-preedit-text", G_CALLBACK(hide), c);
    // IBUS_CAP_PREEDIT_TEXT | IBUS_CAP_FOCUS | IBUS_CAP_SYNC_PROCESS_KEY
    api.input_context_set_capabilities(input, 1u | 8u | 128u);
    return c;
}

void fb_desktop_ibus_reset(void *client) {
    Client *c = client;
    if (!c) return;
    api.input_context_reset(c->input);
    c->emit(c->host, "", 0);
}

void fb_desktop_ibus_focus(void *client, bool active) {
    Client *c = client;
    if (!c || c->active == active) return;
    c->active = active;
    if (active) api.input_context_focus_in(c->input);
    else {
        fb_desktop_ibus_reset(c);
        api.input_context_focus_out(c->input);
    }
}

void fb_desktop_ibus_free(void *client) {
    Client *c = client;
    if (!c) return;
    g_signal_handlers_disconnect_by_data(c->input, c);
    g_object_unref(c->input);
    g_free(c);
}

void fb_desktop_ibus_cursor(void *client, int x, int y, int w, int h) {
    Client *c = client;
    if (c && c->active) api.input_context_set_cursor_location(c->input, x, y, w, h);
}

void fb_desktop_ibus_pump(void) {
    if (loop) for (int i = 0; i < 16 && g_main_context_iteration(loop, FALSE); i++) {}
}

bool fb_desktop_ibus_key(void *client, uint32_t sym, uint32_t code, uint32_t state) {
    Client *c = client;
    if (!c || !c->active || !api.bus_is_connected(bus)) return false;
    gboolean handled = api.input_context_process_key_event(c->input, sym, code, state);
    // Deliver commit and preedit in order, before processing the next X event.
    fb_desktop_ibus_pump();
    return handled;
}
