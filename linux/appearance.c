// Read the desktop's standard appearance preference without blocking the editor.
// GSettings is also useful on desktops without an xdg-desktop-portal backend.
#include <gio/gio.h>
#include <stdint.h>
static unsigned preference;
static GSettings *settings;

static void read_scheme(GVariant *v) {
    if (g_variant_is_of_type(v, G_VARIANT_TYPE_VARIANT)) {
        GVariant *inner = g_variant_get_variant(v);
        read_scheme(inner);
        g_variant_unref(inner);
    } else if (g_variant_is_of_type(v, G_VARIANT_TYPE_UINT32)) {
        preference = g_variant_get_uint32(v);
    }
}
static void changed(GDBusConnection *bus, const gchar *sender, const gchar *path,
                    const gchar *interface, const gchar *signal, GVariant *params, gpointer data) {
    if (!g_variant_is_of_type(params, G_VARIANT_TYPE("(ssv)"))) return;
    const char *group, *key;
    GVariant *v;
    g_variant_get(params, "(&s&sv)", &group, &key, &v);
    if (g_str_equal(group, "org.freedesktop.appearance") && g_str_equal(key, "color-scheme"))
        read_scheme(v);
    g_variant_unref(v);
}
static void ready(GObject *source, GAsyncResult *res, gpointer data) {
    GVariant *reply = g_dbus_connection_call_finish(G_DBUS_CONNECTION(source), res, NULL);
    if (!reply) return;
    GVariant *value = g_variant_get_child_value(reply, 0);
    read_scheme(value);
    g_variant_unref(value);
    g_variant_unref(reply);
}
static void connected(GObject *source, GAsyncResult *res, gpointer data) {
    GDBusConnection *bus = g_bus_get_finish(res, NULL);
    if (!bus) return;
    const char *portal = "org.freedesktop.portal.Desktop";
    const char *path = "/org/freedesktop/portal/desktop";
    const char *iface = "org.freedesktop.portal.Settings";
    g_dbus_connection_set_exit_on_close(bus, FALSE);
    g_dbus_connection_signal_subscribe(bus, portal, iface, "SettingChanged", path,
        "org.freedesktop.appearance", G_DBUS_SIGNAL_FLAGS_NONE, changed, NULL, NULL);
    g_dbus_connection_call(bus, portal, path, iface, "Read",
        g_variant_new("(ss)", "org.freedesktop.appearance", "color-scheme"),
        G_VARIANT_TYPE("(v)"), G_DBUS_CALL_FLAGS_NONE, 1500, NULL, ready, NULL);
    g_object_unref(bus);
}
uint64_t fb_desktop_scheme(void) {
    static gboolean started;
    if (!started) {
        started = TRUE;
        GSettingsSchemaSource *src = g_settings_schema_source_get_default();
        GSettingsSchema *schema = src ? g_settings_schema_source_lookup(src, "org.gnome.desktop.interface", TRUE) : NULL;
        if (schema) {
            if (g_settings_schema_has_key(schema, "color-scheme"))
                settings = g_settings_new_full(schema, NULL, NULL);
            g_settings_schema_unref(schema);
        }
        g_bus_get(G_BUS_TYPE_SESSION, NULL, connected, NULL);
    }
    for (int i=0; i<8 && g_main_context_iteration(NULL,FALSE); i++) {}
    if (preference==1 || preference==2) return preference;
    if (settings) {
        char *value = g_settings_get_string(settings, "color-scheme");
        unsigned scheme = g_str_equal(value,"prefer-dark") ? 1 : g_str_equal(value,"prefer-light") ? 2 : 0;
        g_free(value);
        if (scheme) return scheme;
    }
    const char *theme = g_getenv("GTK_THEME");
    return theme && g_strrstr(theme,"dark") ? 1 : 2;
}
