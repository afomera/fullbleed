// Included by the staged Linux UI host before its Wayland and X11 backends.
// One document snapshot per surface. Generation zero means no editor focus.
extern void fb_desktop_ibus_surrounding(void *, const char *, int, int);

void fb_desktop_surrounding(uint64_t host, const uint8_t *text, uint64_t n,
                            uint64_t cursor, uint64_t anchor, uint64_t generation) {
    BORROW_SHELL(s, host);
    if (!s || s->dead || n > 4000 || cursor > n || anchor > n) return;
    if (s->ime_generation == generation) return;
    s->ime_generation = generation;
    s->ime_changed = true;
    s->ime_cursor = cursor;
    s->ime_anchor = anchor;
    s->ime_length = n;
    memset(s->ime_context, 0, sizeof(s->ime_context));
    if (n) memcpy(s->ime_context, text, n);
}

// Keep reconversion in the ordinary event stream. A Wayland delete + commit
// pair is one replace event and consumes exactly one payload from the FIFO.
// The app verifies the generation and grapheme boundaries before editing.
static void fb_replace_locked(LinuxShell *s, int start, int end, const char *text, uint32_t n) {
    if (!s->ime_generation || start < 0 || start >= end || end > s->ime_length) return;
    if (n && !ui_ime_commit_queue_push(&s->ime_commits, (const uint8_t *)text, n)) return;
    if (!ui_linux_push_locked(s, (HostEvent){
        .kind = s->kind == UI_SURFACE_XCB ? 0x4644 : (n ? 0x4643 : 0x4642),
        .a = start, .b = end,
        .mods = s->ime_generation, .t_ns = mono_ns()
    }) && n) ui_ime_commit_queue_unpush(&s->ime_commits);
}

void fb_desktop_ime_delete(void *host, int offset, int count) {
    LinuxShell *s = host;
    if (!s->focused || !s->ti_cursor.active || offset < -4000 || offset > 4000 ||
        count <= 0 || count > 4000) return;
    int start = s->ime_cursor + offset;
    pthread_mutex_lock(&s->mu);
    fb_replace_locked(s, start, start + count, NULL, 0);
    pthread_mutex_unlock(&s->mu);
}
