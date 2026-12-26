// GTK 4.14's native print dialog accepts an existing PDF. Resolve it on
// first use so older GTK installations can still run FullBleed and save PDFs.
#include <dlfcn.h>
#include <gio/gio.h>
#include <stdint.h>

typedef struct {
    GAsyncResult *result;
} PrintRequest;

static void print_done(GObject *source, GAsyncResult *result, gpointer data) {
    (void)source;
    ((PrintRequest *)data)->result = g_object_ref(result);
}

uint64_t fb_desktop_print(const guint8 *path, uint64_t len, const guint8 *title, uint64_t title_len) {
    static void *gtk;
    if (!gtk) gtk = dlopen("libgtk-4.so.1", RTLD_NOW | RTLD_LOCAL);
    if (!gtk) return 0;
    gboolean (*init)(void) = dlsym(gtk, "gtk_init_check");
    GObject *(*create)(void) = dlsym(gtk, "gtk_print_dialog_new");
    void (*set_title)(GObject *, const char *) = dlsym(gtk, "gtk_print_dialog_set_title");
    void (*print_file)(GObject *, gpointer, gpointer, GFile *, GCancellable *, GAsyncReadyCallback, gpointer)
        = dlsym(gtk, "gtk_print_dialog_print_file");
    gboolean (*finish)(GObject *, GAsyncResult *, GError **) = dlsym(gtk, "gtk_print_dialog_print_file_finish");
    GQuark (*dialog_error)(void) = dlsym(gtk, "gtk_dialog_error_quark");
    if (!init || !create || !set_title || !print_file || !finish || !dialog_error || !init()) return 0;

    g_autofree char *filename = g_strndup((const char *)path, len);
    g_autofree char *label = g_strndup((const char *)title, title_len);
    g_autoptr(GFile) file = g_file_new_for_path(filename);
    g_autoptr(GObject) dialog = create();
    set_title(dialog, label);
    // NULL setup is essential. Passing an existing setup skips the dialog.
    PrintRequest request = {0};
    print_file(dialog, NULL, NULL, file, NULL, print_done, &request);
    while (!request.result) g_main_context_iteration(NULL, TRUE);
    g_autoptr(GError) error = NULL;
    gboolean ok = finish(dialog, request.result, &error);
    g_object_unref(request.result);
    if (ok) return 1;
    // GTK_DIALOG_ERROR_CANCELLED and GTK_DIALOG_ERROR_DISMISSED.
    if (g_error_matches(error, dialog_error(), 1) || g_error_matches(error, dialog_error(), 2)) return 2;
    return 3;
}
