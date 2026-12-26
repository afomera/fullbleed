// Linux ABI adapter only. Blood supplies the focused document, command names,
// and selection. ATK owns the D-Bus tree, cache, interfaces and event protocol.
#include <atk/atk.h>
#include <atk-bridge.h>
#include <gio/gio.h>
#include <stdint.h>
#include <string.h>

typedef struct { AtkObject parent; AtkObject *child; } FbNode;
typedef AtkObjectClass FbNodeClass;
typedef FbNode FbDocument;
typedef FbNodeClass FbDocumentClass;
static void text_interface(AtkTextIface *);
static void command_interface(AtkActionIface *);
G_DEFINE_TYPE(FbNode, fb_node, ATK_TYPE_OBJECT)
G_DEFINE_TYPE_WITH_CODE(FbDocument, fb_document, fb_node_get_type(),
    G_IMPLEMENT_INTERFACE(ATK_TYPE_TEXT, text_interface)
    G_IMPLEMENT_INTERFACE(ATK_TYPE_ACTION, command_interface))

static AtkObject *application, *frame, *document;
static gchar *body, **commands;
static int length, anchor, caret, pending, from, to;
static gboolean editable, focused, enabled;
static uint64_t tab_id, revision;
static int child_count(AtkObject *o) { return ((FbNode *)o)->child != NULL; }
static AtkObject *child_at(AtkObject *o, int i) {
    AtkObject *child = ((FbNode *)o)->child;
    return child && i==0 ? g_object_ref(child) : NULL;
}
static int child_index(AtkObject *o) { return o==application ? -1 : 0; }
static AtkStateSet *states(AtkObject *o) {
    AtkStateSet *s=atk_state_set_new();
    atk_state_set_add_state(s,ATK_STATE_ENABLED);
    atk_state_set_add_state(s,ATK_STATE_SENSITIVE);
    atk_state_set_add_state(s,ATK_STATE_VISIBLE);
    atk_state_set_add_state(s,ATK_STATE_SHOWING);
    if (o==frame && focused) atk_state_set_add_state(s,ATK_STATE_ACTIVE);
    if (o==document) {
        atk_state_set_add_state(s,ATK_STATE_FOCUSABLE);
        if (focused) atk_state_set_add_state(s,ATK_STATE_FOCUSED);
        atk_state_set_add_state(s,ATK_STATE_MULTI_LINE);
        atk_state_set_add_state(s,ATK_STATE_SELECTABLE_TEXT);
        atk_state_set_add_state(s,editable ? ATK_STATE_EDITABLE : ATK_STATE_READ_ONLY);
    }
    return s;
}
static void fb_node_class_init(FbNodeClass *klass) {
    klass->get_n_children=child_count;
    klass->ref_child=child_at;
    klass->get_index_in_parent=child_index;
    klass->ref_state_set=states;
}
static void fb_node_init(FbNode *o) {}
static void fb_document_class_init(FbDocumentClass *klass) {}
static void fb_document_init(FbDocument *o) {}

// AT-SPI offsets are Unicode code points. FullBleed uses UTF-8 byte indices.
static int scalar(int byte) { return g_utf8_pointer_to_offset(body,body+byte); }
static int byte_index(int pos) { return g_utf8_offset_to_pointer(body,pos)-body; }
static int count(AtkText *t) { return length; }
static int cursor(AtkText *t) { return caret; }
static gunichar character(AtkText *t, int i) {
    return i<0 || i>=length ? 0 : g_utf8_get_char(body+byte_index(i));
}
static gchar *range(AtkText *t, int a, int b) {
    if (b==-1) b=length;
    if (a<0 || a>b || a>length) return g_strdup("");
    return g_utf8_substring(body,a,MIN(length,b));
}
static gboolean separator(gunichar ch, AtkTextGranularity unit) {
    if (unit==ATK_TEXT_GRANULARITY_WORD) return g_unichar_isspace(ch);
    return ch=='\n' || (unit==ATK_TEXT_GRANULARITY_SENTENCE && (ch=='.' || ch=='!' || ch=='?'));
}
static gchar *segment(AtkText *t,int i,AtkTextGranularity unit,int *a,int *b) {
    *a=*b=CLAMP(i,0,length);
    if (i<0 || i>=length) return g_strdup("");
    if (unit==ATK_TEXT_GRANULARITY_CHAR) { *b=i+1; return range(t,i,i+1); }
    const char *p=body+byte_index(i), *lo=p, *hi=p;
    while (lo>body && !separator(g_utf8_get_char(g_utf8_prev_char(lo)),unit)) lo=g_utf8_prev_char(lo);
    while (*hi && !separator(g_utf8_get_char(hi),unit)) hi=g_utf8_next_char(hi);
    if (*hi) hi=g_utf8_next_char(hi);
    *a=i-g_utf8_strlen(lo,p-lo);
    *b=i+g_utf8_strlen(p,hi-p);
    return g_strndup(lo,hi-lo);
}
static gchar *at_offset(AtkText *t,int i,AtkTextBoundary unit,int *a,int *b) {
    AtkTextGranularity gran=unit==ATK_TEXT_BOUNDARY_CHAR ? ATK_TEXT_GRANULARITY_CHAR :
        unit<=ATK_TEXT_BOUNDARY_WORD_END ? ATK_TEXT_GRANULARITY_WORD :
        unit<=ATK_TEXT_BOUNDARY_SENTENCE_END ? ATK_TEXT_GRANULARITY_SENTENCE : ATK_TEXT_GRANULARITY_LINE;
    return segment(t,i,gran,a,b);
}
static gchar *before_offset(AtkText *t,int i,AtkTextBoundary unit,int *a,int *b) {
    g_free(at_offset(t,i,unit,a,b));
    return at_offset(t,*a-1,unit,a,b);
}
static gchar *after_offset(AtkText *t,int i,AtkTextBoundary unit,int *a,int *b) {
    g_free(at_offset(t,i,unit,a,b));
    return at_offset(t,*b,unit,a,b);
}
static int selections(AtkText *t) { return anchor!=caret; }
static gchar *selection(AtkText *t,int i,int *a,int *b) {
    *a=MIN(anchor,caret); *b=MAX(anchor,caret);
    return i!=0 || anchor==caret ? NULL : range(t,*a,*b);
}
static gboolean set_selection(AtkText *t,int i,int a,int b) {
    if (!enabled || pending || i!=0 || a<0 || a>length || b<0 || b>length || !editable) return FALSE;
    pending=-1; from=byte_index(a); to=byte_index(b);
    return TRUE;
}
static gboolean add_selection(AtkText *t,int a,int b) { return anchor==caret && set_selection(t,0,a,b); }
static gboolean remove_selection(AtkText *t,int i) { return set_selection(t,i,caret,caret); }
static gboolean set_cursor(AtkText *t,int i) { return set_selection(t,0,i,i); }
static void text_interface(AtkTextIface *iface) {
    iface->get_text=range;
    iface->get_character_at_offset=character;
    iface->get_character_count=count;
    iface->get_caret_offset=cursor;
    iface->get_selection=selection;
    iface->get_n_selections=selections;
    iface->set_caret_offset=set_cursor;
    iface->set_selection=set_selection;
    iface->add_selection=add_selection;
    iface->remove_selection=remove_selection;
    iface->get_string_at_offset=segment;
    iface->get_text_at_offset=at_offset;
    iface->get_text_before_offset=before_offset;
    iface->get_text_after_offset=after_offset;
}
static int n_commands(AtkAction *a) { return g_strv_length(commands); }
static const gchar *name(AtkAction *a,int i) {
    return i<0 || i>=n_commands(a) ? NULL : commands[i];
}
static gboolean invoke(AtkAction *a,int i) {
    if (!enabled || pending || !name(a,i)) return FALSE;
    pending=i+1;
    return TRUE;
}
static void command_interface(AtkActionIface *iface) {
    iface->get_n_actions=n_commands;
    iface->get_name=name;
    iface->get_localized_name=name;
    iface->get_description=name;
    iface->do_action=invoke;
}

static AtkObject *root(void) { return application; }
static const gchar *toolkit(void) { return "Blood"; }
static const gchar *version(void) { return "0.0.23"; }
static AtkObject *make_node(AtkObject *parent, AtkRole role) {
    AtkObject *node=g_object_new(role==ATK_ROLE_TEXT ? fb_document_get_type() : fb_node_get_type(),NULL);
    atk_object_initialize(node,NULL);
    atk_object_set_name(node,"FullBleed");
    atk_object_set_role(node,role);
    if (parent) {
        ((FbNode *)parent)->child=node;
        atk_object_set_parent(node,parent);
    }
    return node;
}

// Follow the desktop's accessibility switch. Never open an accessibility
// bus connection on behalf of users with assistive technology turned off.
static void status_changed(GDBusProxy *proxy, GVariant *changes, gchar **invalidated, gpointer data) {
    GVariant *status=g_dbus_proxy_get_cached_property(proxy,"IsEnabled");
    enabled=status && g_variant_is_of_type(status,G_VARIANT_TYPE_BOOLEAN) && g_variant_get_boolean(status);
    if (status) g_variant_unref(status);
}
static void status_ready(GObject *source,GAsyncResult *res,gpointer data) {
    GDBusProxy *proxy=g_dbus_proxy_new_for_bus_finish(res,NULL);
    if (!proxy) return;
    g_signal_connect(proxy,"g-properties-changed",G_CALLBACK(status_changed),NULL);
    status_changed(proxy,NULL,NULL,NULL);
}
uint64_t fb_desktop_access_enabled(void) {
    static gboolean started, available;
    if (!started) {
        started=TRUE;
        if (!g_getenv("DBUS_SESSION_BUS_ADDRESS") || g_strcmp0(g_getenv("NO_AT_BRIDGE"),"1")==0) return 0;
        g_dbus_proxy_new_for_bus(G_BUS_TYPE_SESSION,G_DBUS_PROXY_FLAGS_NONE,NULL,"org.a11y.Bus",
            "/org/a11y/bus","org.a11y.Status",NULL,status_ready,NULL);
    }
    for (int i=0; i<8 && g_main_context_iteration(NULL,FALSE); i++) {}
    if (!enabled) {
        if (document && (*body || *commands || tab_id || focused)) {
            g_free(body); body=g_strdup("");
            g_strfreev(commands); commands=g_strsplit("","\n",-1);
            length=anchor=caret=pending=0;
            focused=editable=FALSE;
            tab_id=revision=0;
            atk_object_set_name(document,"FullBleed");
            atk_object_set_name(frame,"FullBleed");
        }
        return 0;
    }
    if (document) return available;
    application=make_node(NULL,ATK_ROLE_APPLICATION);
    frame=make_node(application,ATK_ROLE_FRAME);
    document=make_node(frame,ATK_ROLE_TEXT);
    body=g_strdup("");
    commands=g_strsplit("","\n",-1);
    AtkUtilClass *util=g_type_class_ref(ATK_TYPE_UTIL);
    util->get_root=root;
    util->get_toolkit_name=toolkit;
    util->get_toolkit_version=version;
    available=atk_bridge_adaptor_init(NULL,NULL)==0;
    return available;
}

static void replace_body(const char *text, size_t bytes) {
    int old=strlen(body), start=0, tail=0;
    while (start<old && start<bytes && body[start]==text[start]) ++start;
    if (start==old && start==bytes) return;
    while (start && (body[start]&0xc0)==0x80) --start;
    while (tail<old-start && tail<bytes-start && body[old-tail-1]==text[bytes-tail-1]) ++tail;
    while (tail && (body[old-tail]&0xc0)==0x80) --tail;
    int offset=scalar(start);
    int deleted=g_utf8_strlen(body+start,old-tail-start);
    if (deleted) g_signal_emit_by_name(document,"text-changed::delete",offset,deleted);
    g_free(body);
    body=g_strndup(text,bytes);
    int inserted=g_utf8_strlen(body+start,bytes-tail-start);
    length+=inserted-deleted;
    if (inserted) g_signal_emit_by_name(document,"text-changed::insert",offset,inserted);
}
uint64_t fb_desktop_access_update(const char *text, uint64_t size, const char *title, uint64_t title_size,
    const char *labels,uint64_t label_size,uint64_t tab,uint64_t rev,uint64_t a,uint64_t b,
    uint64_t writing,uint64_t *reply,uint64_t cap) {
    if (!document || cap<2 || a>size || b>size) return 0;
    if (pending && (tab!=tab_id || rev!=revision)) pending=0;
    gboolean replaced=revision!=rev || tab_id!=tab || !tab;
    if (replaced) {
        if (size && memchr(text,0,size)) return 0;
        replace_body(text ? text : "",size);
        tab_id=tab; revision=rev;
    }
    char *caption=g_strndup(title,title_size);
    gboolean changed=g_strcmp0(caption,atk_object_get_name(document))!=0;
    if (changed) {
        atk_object_set_name(frame,caption);
        atk_object_set_name(document,caption);
        pending=0;
    }
    g_free(caption);
    g_strfreev(commands);
    char *names=label_size ? g_strndup(labels,label_size) : g_strdup("");
    commands=g_strsplit(names,"\n",-1);
    g_free(names);
    if (editable!=(writing&1)) {
        editable=writing&1;
        atk_object_notify_state_change(document,ATK_STATE_EDITABLE,editable);
        atk_object_notify_state_change(document,ATK_STATE_READ_ONLY,!editable);
    }
    static uint64_t byte_a,byte_b;
    int previous=anchor, last=caret;
    if (replaced || a!=byte_a) anchor=scalar(a);
    if (replaced || b!=byte_b) caret=a==b ? anchor : scalar(b);
    byte_a=a; byte_b=b;
    if (focused!=(writing>1)) {
        focused=writing>1;
        atk_object_notify_state_change(frame,ATK_STATE_ACTIVE,focused);
        atk_object_notify_state_change(document,ATK_STATE_FOCUSED,focused);
    } else if (changed && focused) atk_object_notify_state_change(document,ATK_STATE_FOCUSED,TRUE);
    if (last!=caret) g_signal_emit_by_name(document,"text-caret-moved",caret);
    if ((last!=caret || previous!=anchor) && (anchor!=caret || previous!=last))
        g_signal_emit_by_name(document,"text-selection-changed");
    for (int i=0; i<12 && g_main_context_iteration(NULL,FALSE); i++) {}
    int op=pending;
    pending=0;
    if (op<0) { reply[0]=from; reply[1]=to; return 1; }
    return enabled && op ? op+1 : 0;
}
