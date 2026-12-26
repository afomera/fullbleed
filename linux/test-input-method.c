// An isolated compositor fixture. No keyboard grab, socket or app integration.
// Protocol bindings are generated into the test directory, never shipped.
#include "input.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

typedef struct zwp_input_method_v2 Method;
static struct wl_seat *seat;
static struct zwp_input_method_manager_v2 *manager;
static unsigned serial;
static int active;
static int can_replace;

static void global(void *p, struct wl_registry *r, uint32_t n, const char *iface, uint32_t version) {
    if (!strcmp(iface, "wl_seat")) seat = wl_registry_bind(r, n, &wl_seat_interface, 1);
    if (!strcmp(iface, "zwp_input_method_manager_v2"))
        manager = wl_registry_bind(r, n, &zwp_input_method_manager_v2_interface, 1);
}
static void removed(void *p, struct wl_registry *r, uint32_t n) {}
static const struct wl_registry_listener registry = {global, removed};

static void activate(void *p, Method *im) { active = 1; can_replace = 0; }
static void deactivate(void *p, Method *im) { active = 0; }
static void surrounding(void *p, Method *im, const char *text, uint32_t a, uint32_t b) {
    can_replace = a == 6 && b == 6 && !strcmp(text, "日本Hello 中文");
}
static void cause(void *p, Method *im, uint32_t a) {}
static void content(void *p, Method *im, uint32_t a, uint32_t b) {}
static void done(void *p, Method *im) { serial++; }
static void unavailable(void *p, Method *im) { exit(1); }
static const struct zwp_input_method_v2_listener listener = {
    activate, deactivate, surrounding, cause, content, done, unavailable
};

int main(void) {
    struct wl_display *display = wl_display_connect(NULL);
    if (!display) return 1;
    struct wl_registry *r = wl_display_get_registry(display);
    wl_registry_add_listener(r, &registry, NULL);
    wl_display_roundtrip(display);
    if (!seat || !manager) return 1;
    Method *im = zwp_input_method_manager_v2_get_input_method(manager, seat);
    zwp_input_method_v2_add_listener(im, &listener, NULL);
    const char *keys[] = {"start-1", "commit-1", "replace-1", "start-4", "commit-4", "replace-4"};
    int step = 0;
    while (wl_display_roundtrip(display) >= 0) {
        if (active && step < 6 && !access(keys[step], F_OK)) {
            if (step % 3 == 2) {
                if (!can_replace) { usleep(50000); continue; }
                zwp_input_method_v2_delete_surrounding_text(im, 6, 0);
                zwp_input_method_v2_commit_string(im, "日本語");
            } else if (step % 3 == 1) {
                zwp_input_method_v2_commit_string(im, "日本");
            } else {
                zwp_input_method_v2_set_preedit_string(im, "にほん", 9, 9);
            }
            zwp_input_method_v2_commit(im, serial);
            if (wl_display_roundtrip(display) < 0) return 1;
            if (step % 3 == 0) {
                FILE *ready = fopen(step ? "preedit-4" : "preedit-1", "w");
                if (!ready) return 1;
                fclose(ready);
            }
            step++;
        }
        usleep(50000);
    }
    return 0;
}
