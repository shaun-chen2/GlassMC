// GlassMC GTK4 原生版：界面独立，通过 glassmc --rpc 复用启动器核心。
#include <gtk/gtk.h>
#include <gio/gio.h>
#include <gio/gunixinputstream.h>
#include <gio/gunixoutputstream.h>
#include <json-glib/json-glib.h>
#include <stdio.h>
#include <string.h>

typedef struct {
    GtkApplication *app;
    GtkWidget *window;
    GtkWidget *page_host;
    GtkWidget *title;
    GtkWidget *status;
    GtkWidget *account_name;
    GtkWidget *account_type;
    GtkWidget *css;
    GSubprocess *proc;
    GOutputStream *input;
    GDataInputStream *output;
    GMutex lock;
    JsonObject *boot;
    char *selected;
    char *theme_id;
    char *log_text;
    GtkCssProvider *css_provider;
    GtkWidget *sidebar_widget;
    GtkWidget *theme_json;
    char *accent;
    char *shell;
    char *sidebar;
    char *text;
    char *border;
    double alpha_shell;
    double alpha_sidebar;
    double alpha_card;
    double sidebar_w;
    double radius;
    JsonArray *remote_versions;
    char *install_task;
    GtkWidget *install_bar;
    GtkWidget *install_label;
    guint install_poll;
    char *loader_kind;
    char *loader_game;
    JsonArray *loader_versions;
    char *loader_version;
    char *remote_query;
    guint remote_limit;
    JsonArray *mods;
    char *mods_version;
    JsonArray *mr_hits;
    int mr_total;
    char *mr_game;
    char *mr_loader;
    char *mr_query;
    JsonArray *saves;
    JsonArray *backups;
    char *saves_version;
    gboolean saves_loading;
    char *pack_path;
    char *pack_summary;
    JsonArray *packs;
    gboolean packs_loaded;
    JsonObject *tc;
    JsonObject *crash;
    JsonArray *cleanup;
    JsonArray *servers;
    char *tc_room;
    gboolean online_loaded;
    gboolean diag_loaded;
    gboolean servers_loaded;
    JsonObject *frp;
    JsonObject *frp_cfg;
    JsonObject *tweaks;
    JsonObject *mem;
    JsonObject *upd;
    char *share;
    JsonArray *tasks;
    char *frp_addr;
    char *frp_token;
    gboolean extras_loaded;
} App;

static void rebuild(App *a);
static void build_install(App *a);
static void build_mods(App *a);
static void build_saves(App *a);
static void build_packs(App *a);
static void build_online(App *a);
static void build_servers(App *a);
static void build_diagnostics(App *a);
static void build_frp(App *a);
static void build_tune(App *a);
static void build_community(App *a);
static void build_update(App *a);
static void build_tasks(App *a);
static void build_about(App *a);
static char *theme_json_string(App *a);
static GtkWidget *card(GtkWidget *child);
static GtkWidget *label(const char *text, int size, gboolean bold);

static char *core_path(void) {
    const char *env = g_getenv("GLASSMC_CORE");
    if (env && *env) return g_strdup(env);
    char *exe = g_file_read_link("/proc/self/exe", NULL);
    if (exe) {
        char *dir = g_path_get_dirname(exe);
        char *p = g_build_filename(dir, "glassmc-core", NULL);
        g_free(dir); g_free(exe);
        if (g_file_test(p, G_FILE_TEST_IS_EXECUTABLE)) return p;
        g_free(p);
    }
    return g_strdup("glassmc");
}

static gboolean rpc_start(App *a) {
    char *core = core_path();
    char *argv[] = { core, "--rpc", NULL };
    GError *err = NULL;
    int in_fd = -1, out_fd = -1;
    a->proc = g_subprocess_newv((const gchar * const *)argv,
        G_SUBPROCESS_FLAGS_STDIN_PIPE | G_SUBPROCESS_FLAGS_STDOUT_PIPE |
        G_SUBPROCESS_FLAGS_STDERR_SILENCE, &err);
    g_free(core);
    if (!a->proc) {
        g_printerr("启动核心失败：%s\n", err ? err->message : "unknown");
        if (err) g_error_free(err);
        return FALSE;
    }
    GInputStream *in = g_subprocess_get_stdout_pipe(a->proc);
    GOutputStream *out = g_subprocess_get_stdin_pipe(a->proc);
    a->input = out;
    a->output = g_data_input_stream_new(in);
    (void)in_fd; (void)out_fd;
    return TRUE;
}

static JsonNode *rpc_call_node(App *a, const char *method, const char *params) {
    if (!a->input || !a->output) return NULL;
    static int next_id = 1;
    int id = next_id++;
    char *req = g_strdup_printf(
        "{\"jsonrpc\":\"2.0\",\"id\":%d,\"method\":\"%s\",\"params\":%s}\n",
        id, method, (params && *params) ? params : "{}");
    g_mutex_lock(&a->lock);
    gsize written = 0;
    GError *err = NULL;
    gboolean ok = g_output_stream_write_all(a->input, req, strlen(req), &written, NULL, &err);
    g_free(req);
    if (!ok) {
        g_printerr("RPC 写入失败：%s\n", err ? err->message : "unknown");
        if (err) g_error_free(err);
        g_mutex_unlock(&a->lock);
        return NULL;
    }
    JsonNode *result = NULL;
    while (TRUE) {
        gsize len = 0;
        char *line = g_data_input_stream_read_line(a->output, &len, NULL, &err);
        if (!line) break;
        JsonParser *p = json_parser_new();
        if (json_parser_load_from_data(p, line, len, NULL)) {
            JsonNode *root = json_parser_get_root(p);
            if (root && JSON_NODE_HOLDS_OBJECT(root)) {
                JsonObject *obj = json_node_get_object(root);
                if (json_object_has_member(obj, "id") &&
                    json_object_get_int_member(obj, "id") == id) {
                    if (json_object_has_member(obj, "error")) {
                        JsonObject *e = json_object_get_object_member(obj, "error");
                        g_printerr("RPC 错误：%s\n", e ? json_object_get_string_member(e, "message") : "unknown");
                    } else if (json_object_has_member(obj, "result")) {
                        JsonNode *node = json_object_get_member(obj, "result");
                        if (node) result = json_node_copy(node);
                    }
                    g_object_unref(p);
                    g_free(line);
                    break;
                }
            }
        }
        g_object_unref(p);
        g_free(line);
    }
    if (err) g_error_free(err);
    g_mutex_unlock(&a->lock);
    return result;
}

static JsonObject *rpc_call(App *a, const char *method, const char *params) {
    JsonNode *node = rpc_call_node(a, method, params);
    if (!node) return NULL;
    JsonObject *o = NULL;
    if (JSON_NODE_HOLDS_OBJECT(node)) o = json_object_ref(json_node_get_object(node));
    json_node_unref(node);
    return o;
}

static const char *jstr(JsonObject *o, const char *key) {
    if (!o || !json_object_has_member(o, key)) return "";
    JsonNode *n = json_object_get_member(o, key);
    return (n && JSON_NODE_HOLDS_VALUE(n) && json_node_get_value_type(n) == G_TYPE_STRING)
        ? json_node_get_string(n) : "";
}
static int jint(JsonObject *o, const char *key) {
    if (!o || !json_object_has_member(o, key)) return 0;
    return (int)json_object_get_int_member(o, key);
}
static gboolean jbool(JsonObject *o, const char *key) {
    return o && json_object_has_member(o, key) && json_object_get_boolean_member(o, key);
}

static GtkWidget *label(const char *text, int size, gboolean bold) {
    GtkWidget *l = gtk_label_new(text);
    gtk_label_set_xalign(GTK_LABEL(l), 0);
    gtk_widget_set_halign(l, GTK_ALIGN_START);
    char css[128];
    g_snprintf(css, sizeof(css), "label{font-size:%dpx;%s}", size, bold ? "font-weight:600;" : "");
    gtk_widget_set_name(l, "lbl");
    // 用 Pango 属性实现字号/粗细，避免为每个 label 建 provider
    PangoAttrList *attrs = pango_attr_list_new();
    pango_attr_list_insert(attrs, pango_attr_size_new(size * PANGO_SCALE));
    if (bold) pango_attr_list_insert(attrs, pango_attr_weight_new(PANGO_WEIGHT_SEMIBOLD));
    gtk_label_set_attributes(GTK_LABEL(l), attrs);
    pango_attr_list_unref(attrs);
    (void)css;
    return l;
}

static void theme_defaults(App *a) {
    g_free(a->accent); g_free(a->shell); g_free(a->sidebar); g_free(a->text); g_free(a->border);
    a->accent = g_strdup("#5F9FD6");
    a->shell = g_strdup("#080E18");
    a->sidebar = g_strdup("#040910");
    a->text = g_strdup("#EDF4FD");
    a->border = g_strdup("#88B4DC");
    a->alpha_shell = 0.84;
    a->alpha_sidebar = 0.52;
    a->alpha_card = 0.062;
    a->sidebar_w = 208;
    a->radius = 14;
    g_free(a->theme_id); a->theme_id = g_strdup("liquid-glass");
}

static void apply_css(App *a) {
    if (!a->css_provider) return;
    char *css = g_strdup_printf(
        "window{background:%s;color:%s;}"
        ".sidebar{background:alpha(%s,%.2f);border-right:1px solid alpha(%s,.25);}"
        ".card{background:alpha(%s,%.2f);border:1px solid alpha(%s,.22);border-radius:%.0fpx;padding:14px;}"
        ".nav{background:transparent;border:0;border-radius:8px;padding:7px 9px;}"
        ".nav:hover{background:alpha(%s,.08);}"
        ".accent{background:%s;color:white;border:0;border-radius:9px;padding:8px 14px;}"
        "button{border-radius:8px;}",
        a->shell, a->text, a->sidebar, a->alpha_sidebar, a->border,
        a->text, a->alpha_card, a->border, a->radius,
        a->text, a->accent);
    gtk_css_provider_load_from_data(a->css_provider, css, -1);
    g_free(css);
    if (a->sidebar_widget) gtk_widget_set_size_request(a->sidebar_widget, (int)a->sidebar_w, -1);
}

static GtkWidget *card(GtkWidget *child) {
    GtkWidget *box = gtk_box_new(GTK_ORIENTATION_VERTICAL, 6);
    gtk_widget_add_css_class(box, "card");
    gtk_box_append(GTK_BOX(box), child);
    gtk_widget_set_hexpand(box, TRUE);
    return box;
}

static void clear_box(GtkWidget *box) {
    GtkWidget *child = gtk_widget_get_first_child(box);
    while (child) {
        GtkWidget *next = gtk_widget_get_next_sibling(child);
        gtk_box_remove(GTK_BOX(box), child);
        child = next;
    }
}

static void on_launch(GtkButton *b, gpointer data);
static void on_add_account(GtkButton *b, gpointer data);
static void on_theme(GtkButton *b, gpointer data);
static void on_select_version(GtkButton *b, gpointer data);
static void on_switch_account(GtkButton *b, gpointer data);

static void refresh_boot(App *a) {
    JsonObject *r = rpc_call(a, "bootstrap", "{}");
    if (!r) return;
    if (a->boot) json_object_unref(a->boot);
    a->boot = r;
    theme_defaults(a);
    if (json_object_has_member(r, "theme")) {
        JsonObject *t = json_object_get_object_member(r, "theme");
        if (t) {
            const char *id = jstr(t, "id");
            if (*id) { g_free(a->theme_id); a->theme_id = g_strdup(id); }
            JsonObject *c = json_object_has_member(t, "colors") ? json_object_get_object_member(t, "colors") : NULL;
            JsonObject *al = json_object_has_member(t, "alpha") ? json_object_get_object_member(t, "alpha") : NULL;
            JsonObject *lay = json_object_has_member(t, "layout") ? json_object_get_object_member(t, "layout") : NULL;
            JsonObject *rad = json_object_has_member(t, "radius") ? json_object_get_object_member(t, "radius") : NULL;
            if (c) {
                const char *v;
                if (*(v = jstr(c, "accent"))) { g_free(a->accent); a->accent = g_strdup(v); }
                if (*(v = jstr(c, "shell"))) { g_free(a->shell); a->shell = g_strdup(v); }
                if (*(v = jstr(c, "sidebar"))) { g_free(a->sidebar); a->sidebar = g_strdup(v); }
                if (*(v = jstr(c, "text"))) { g_free(a->text); a->text = g_strdup(v); }
                if (*(v = jstr(c, "border"))) { g_free(a->border); a->border = g_strdup(v); }
            }
            if (al && json_object_has_member(al, "shell")) a->alpha_shell = json_object_get_double_member(al, "shell");
            if (al && json_object_has_member(al, "sidebar")) a->alpha_sidebar = json_object_get_double_member(al, "sidebar");
            if (al && json_object_has_member(al, "card")) a->alpha_card = json_object_get_double_member(al, "card");
            if (lay && json_object_has_member(lay, "sidebarWidth")) a->sidebar_w = json_object_get_double_member(lay, "sidebarWidth");
            if (rad && json_object_has_member(rad, "lg")) a->radius = json_object_get_double_member(rad, "lg");
        }
    }
    apply_css(a);
}

static void build_home(App *a) {
    JsonObject *b = a->boot;
    if (!b) return;
    GtkWidget *hero = gtk_box_new(GTK_ORIENTATION_VERTICAL, 6);
    gtk_box_append(GTK_BOX(hero), label("READY TO LAUNCH", 10, TRUE));
    gtk_box_append(GTK_BOX(hero), label((a->selected && *a->selected) ? a->selected : "选一个版本开始", 28, TRUE));
    JsonArray *arr = json_object_get_array_member(b, "installed");
    if (arr) {
        for (guint i = 0; i < json_array_get_length(arr); i++) {
            JsonObject *v = json_array_get_object_element(arr, i);
            if (v && g_strcmp0(jstr(v, "id"), a->selected) == 0) {
                char *line = g_strdup_printf("%s · %d 个模组", jstr(v, "loader"), jint(v, "mods"));
                gtk_box_append(GTK_BOX(hero), label(line, 11, FALSE));
                g_free(line);
            }
        }
    }
    GtkWidget *launch = gtk_button_new_with_label("启动游戏");
    gtk_widget_add_css_class(launch, "accent");
    g_signal_connect(launch, "clicked", G_CALLBACK(on_launch), a);
    gtk_box_append(GTK_BOX(hero), launch);
    gtk_box_append(GTK_BOX(a->page_host), card(hero));

    GtkWidget *stats = gtk_grid_new();
    gtk_grid_set_column_spacing(GTK_GRID(stats), 12);
    gtk_widget_set_hexpand(stats, TRUE);
    JsonArray *inst = json_object_get_array_member(b, "installed");
    JsonArray *java = json_object_get_array_member(b, "java");
    int mods = 0;
    for (guint i = 0; inst && i < json_array_get_length(inst); i++) {
        JsonObject *v = json_array_get_object_element(inst, i);
        if (v) mods += jint(v, "mods");
    }
    const char *vals[4][2] = {
        { "", "已装版本" }, { "", "模组总数" }, { "", "可用 Java" }, { "", "分配内存" }
    };
    char *s0 = g_strdup_printf("%u", inst ? json_array_get_length(inst) : 0);
    char *s1 = g_strdup_printf("%d", mods);
    char *s2 = g_strdup_printf("%u", java ? json_array_get_length(java) : 0);
    const char *nums[4] = { s0, s1, s2, "—" };
    for (int i = 0; i < 4; i++) {
        GtkWidget *box = gtk_box_new(GTK_ORIENTATION_VERTICAL, 2);
        gtk_box_append(GTK_BOX(box), label(nums[i], 23, TRUE));
        gtk_box_append(GTK_BOX(box), label(vals[i][1], 11, FALSE));
        GtkWidget *w = card(box);
        gtk_widget_set_hexpand(w, TRUE);
        gtk_grid_attach(GTK_GRID(stats), w, i, 0, 1, 1);
    }
    gtk_box_append(GTK_BOX(a->page_host), stats);
    g_free(s0); g_free(s1); g_free(s2);

    GtkWidget *logbox = gtk_box_new(GTK_ORIENTATION_VERTICAL, 6);
    gtk_box_append(GTK_BOX(logbox), label("启动日志 · game-latest.log", 12, TRUE));
    GtkWidget *tv = gtk_text_view_new();
    gtk_text_view_set_editable(GTK_TEXT_VIEW(tv), FALSE);
    gtk_text_view_set_monospace(GTK_TEXT_VIEW(tv), TRUE);
    GtkTextBuffer *buf = gtk_text_view_get_buffer(GTK_TEXT_VIEW(tv));
    gtk_text_buffer_set_text(buf, (a->log_text && *a->log_text) ? a->log_text : "还没有启动日志。", -1);
    GtkWidget *scroll = gtk_scrolled_window_new();
    gtk_scrolled_window_set_child(GTK_SCROLLED_WINDOW(scroll), tv);
    gtk_widget_set_size_request(scroll, -1, 170);
    gtk_box_append(GTK_BOX(logbox), scroll);
    gtk_box_append(GTK_BOX(a->page_host), card(logbox));
}

static void load_remote_data(App *a) {
    JsonNode *node = rpc_call_node(a, "versions_remote", "{\"includeSnapshots\":false}");
    if (node) {
        if (JSON_NODE_HOLDS_ARRAY(node)) {
            if (a->remote_versions) json_array_unref(a->remote_versions);
            a->remote_versions = json_array_ref(json_node_get_array(node));
        }
        json_node_unref(node);
    }
}

static gboolean load_remote_idle(gpointer data) {
    App *a = data;
    load_remote_data(a);
    rebuild(a);
    return G_SOURCE_REMOVE;
}

static void on_load_remote(GtkButton *b, gpointer data) {
    (void)b;
    App *a = data;
    load_remote_data(a);
    rebuild(a);
}

static gboolean poll_install(gpointer data) {
    App *a = data;
    if (!a->install_task) { a->install_poll = 0; return G_SOURCE_REMOVE; }
    char *params = g_strdup_printf("{\"taskId\":\"%s\"}", a->install_task);
    JsonObject *r = rpc_call(a, "task_status", params);
    g_free(params);
    if (r) {
        const char *status = jstr(r, "status");
        const char *label = jstr(r, "label");
        double frac = json_object_has_member(r, "frac") ? json_object_get_double_member(r, "frac") : 0;
        if (a->install_bar) gtk_progress_bar_set_fraction(GTK_PROGRESS_BAR(a->install_bar), CLAMP(frac, 0, 1));
        if (a->install_label) gtk_label_set_text(GTK_LABEL(a->install_label), *label ? label : "正在安装…");
        if (g_strcmp0(status, "done") == 0 || g_strcmp0(status, "error") == 0 || g_strcmp0(status, "cancelled") == 0) {
            g_free(a->install_task); a->install_task = NULL;
            json_object_unref(r);
            a->install_poll = 0;
            rebuild(a);
            return G_SOURCE_REMOVE;
        }
        json_object_unref(r);
    }
    return G_SOURCE_CONTINUE;
}

static void on_install(GtkButton *b, gpointer data) {
    App *a = data;
    const char *vid = g_object_get_data(G_OBJECT(b), "vid");
    if (!vid || a->install_task) return;
    char *params = g_strdup_printf("{\"versionId\":\"%s\"}", vid);
    JsonObject *r = rpc_call(a, "install_start", params);
    g_free(params);
    if (r) {
        const char *tid = jstr(r, "taskId");
        if (*tid) {
            g_free(a->install_task); a->install_task = g_strdup(tid);
            if (a->install_poll) g_source_remove(a->install_poll);
            a->install_poll = g_timeout_add(500, poll_install, a);
        }
        json_object_unref(r);
        rebuild(a);
    }
}

static void on_cancel_install(GtkButton *b, gpointer data) {
    (void)b;
    App *a = data;
    if (!a->install_task) return;
    char *params = g_strdup_printf("{\"taskId\":\"%s\"}", a->install_task);
    JsonObject *r = rpc_call(a, "tasks_cancel", params);
    g_free(params);
    if (r) json_object_unref(r);
}

static void on_loader_game(GtkDropDown *dd, GParamSpec *pspec, gpointer data) {
    (void)pspec;
    App *a = data;
    GtkStringObject *obj = GTK_STRING_OBJECT(gtk_drop_down_get_selected_item(dd));
    if (obj) { g_free(a->loader_game); a->loader_game = g_strdup(gtk_string_object_get_string(obj)); }
}

static void on_loader_kind(GtkDropDown *dd, GParamSpec *pspec, gpointer data) {
    (void)pspec;
    App *a = data;
    static const char *kinds[] = {"fabric", "quilt", "neoforge", "forge"};
    guint i = gtk_drop_down_get_selected(dd);
    if (i < 4) { g_free(a->loader_kind); a->loader_kind = g_strdup(kinds[i]); }
}

static void on_loader_version(GtkDropDown *dd, GParamSpec *pspec, gpointer data) {
    (void)pspec;
    App *a = data;
    GtkStringObject *obj = GTK_STRING_OBJECT(gtk_drop_down_get_selected_item(dd));
    if (obj) { g_free(a->loader_version); a->loader_version = g_strdup(gtk_string_object_get_string(obj)); }
}

static void on_query_loaders(GtkButton *b, gpointer data) {
    (void)b;
    App *a = data;
    if (!a->loader_game || !*a->loader_game) return;
    const char *kind = a->loader_kind ? a->loader_kind : "fabric";
    char *params = g_strdup_printf("{\"kind\":\"%s\",\"game\":\"%s\"}", kind, a->loader_game);
    JsonNode *node = rpc_call_node(a, "loader_versions", params);
    g_free(params);
    if (node) {
        if (JSON_NODE_HOLDS_ARRAY(node)) {
            if (a->loader_versions) json_array_unref(a->loader_versions);
            a->loader_versions = json_array_ref(json_node_get_array(node));
        }
        json_node_unref(node);
        if (a->loader_versions && json_array_get_length(a->loader_versions) > 0) {
            g_free(a->loader_version);
            a->loader_version = g_strdup(json_array_get_string_element(a->loader_versions, 0));
        }
        rebuild(a);
    }
}

static void on_install_loader(GtkButton *b, gpointer data) {
    (void)b;
    App *a = data;
    if (!a->loader_game || !a->loader_version || a->install_task) return;
    char *params = g_strdup_printf("{\"kind\":\"%s\",\"game\":\"%s\",\"loaderVersion\":\"%s\"}",
        a->loader_kind ? a->loader_kind : "fabric", a->loader_game, a->loader_version);
    JsonObject *r = rpc_call(a, "loader_install_start", params);
    g_free(params);
    if (r) {
        const char *tid = jstr(r, "taskId");
        if (*tid) {
            g_free(a->install_task); a->install_task = g_strdup(tid);
            if (a->install_poll) g_source_remove(a->install_poll);
            a->install_poll = g_timeout_add(500, poll_install, a);
        }
        json_object_unref(r);
        rebuild(a);
    }
}

static void on_remove_java(GtkButton *b, gpointer data) {
    App *a = data;
    int feature = GPOINTER_TO_INT(g_object_get_data(G_OBJECT(b), "feature"));
    char *params = g_strdup_printf("{\"feature\":%d}", feature);
    JsonObject *r = rpc_call(a, "java_remove", params);
    g_free(params);
    if (r) json_object_unref(r);
    rebuild(a);
}

static void on_install_java(GtkButton *b, gpointer data) {
    App *a = data;
    int feature = GPOINTER_TO_INT(g_object_get_data(G_OBJECT(b), "feature"));
    char *params = g_strdup_printf("{\"feature\":%d}", feature);
    JsonObject *r = rpc_call(a, "java_install_start", params);
    g_free(params);
    if (r) {
        const char *tid = jstr(r, "taskId");
        if (*tid) {
            g_free(a->install_task); a->install_task = g_strdup(tid);
            if (a->install_poll) g_source_remove(a->install_poll);
            a->install_poll = g_timeout_add(500, poll_install, a);
        }
        json_object_unref(r);
        rebuild(a);
    }
}

static void on_version_delete(GtkButton *b, gpointer data) {
    App *a = data;
    const char *id = g_object_get_data(G_OBJECT(b), "vid");
    if (!id) return;
    char *params = g_strdup_printf("{\"versionId\":\"%s\"}", id);
    JsonObject *r = rpc_call(a, "version_delete", params);
    g_free(params);
    if (r) json_object_unref(r);
    rebuild(a);
}

static void on_remote_search(GtkSearchEntry *e, gpointer data) {
    App *a = data;
    g_free(a->remote_query);
    a->remote_query = g_strdup(gtk_editable_get_text(GTK_EDITABLE(e)));
    rebuild(a);
}

static void on_remote_more(GtkButton *b, gpointer data) {
    (void)b;
    App *a = data;
    a->remote_limit += 80;
    rebuild(a);
}

static void build_install(App *a) {
    if (!a->loader_kind) a->loader_kind = g_strdup("fabric");
    if (!a->loader_game && a->boot && json_object_has_member(a->boot, "installed")) {
        JsonArray *ia = json_object_get_array_member(a->boot, "installed");
        if (ia && json_array_get_length(ia) > 0)
            a->loader_game = g_strdup(jstr(json_array_get_object_element(ia, 0), "id"));
    }
    if (a->remote_limit == 0) a->remote_limit = 80;
    a->install_bar = NULL;
    a->install_label = NULL;
    gboolean need_remote = a->remote_versions == NULL;
    if (need_remote) g_idle_add(load_remote_idle, a);
    GtkWidget *box = gtk_box_new(GTK_ORIENTATION_VERTICAL, 8);
    GtkWidget *head = gtk_box_new(GTK_ORIENTATION_VERTICAL, 2);
    gtk_box_append(GTK_BOX(head), label("安装游戏", 18, TRUE));
    gtk_box_append(GTK_BOX(head), label("从官方清单读取正式版；安装由共享核心执行，四端同一套下载与校验。", 10, FALSE));
    GtkWidget *actions = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 8);
    GtkWidget *refresh = gtk_button_new_with_label("刷新远程版本");
    g_signal_connect(refresh, "clicked", G_CALLBACK(on_load_remote), a);
    gtk_box_append(GTK_BOX(actions), refresh);
    guint n = a->remote_versions ? json_array_get_length(a->remote_versions) : 0;
    char *count = g_strdup_printf("%u 个正式版", n);
    gtk_box_append(GTK_BOX(actions), label(count, 10, FALSE));
    g_free(count);
    gtk_box_append(GTK_BOX(head), actions);
    gtk_box_append(GTK_BOX(box), card(head));

    if (a->install_task) {
        GtkWidget *pb = gtk_box_new(GTK_ORIENTATION_VERTICAL, 4);
        GtkWidget *pr = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 8);
        gtk_box_append(GTK_BOX(pr), label("正在安装", 12, TRUE));
        GtkWidget *cancel = gtk_button_new_with_label("取消");
        g_signal_connect(cancel, "clicked", G_CALLBACK(on_cancel_install), a);
        gtk_box_append(GTK_BOX(pr), cancel);
        gtk_box_append(GTK_BOX(pb), pr);
        a->install_bar = gtk_progress_bar_new();
        gtk_progress_bar_set_fraction(GTK_PROGRESS_BAR(a->install_bar), 0);
        gtk_box_append(GTK_BOX(pb), a->install_bar);
        a->install_label = label("准备安装…", 10, FALSE);
        gtk_box_append(GTK_BOX(pb), a->install_label);
        gtk_box_append(GTK_BOX(box), card(pb));
    }

    GtkWidget *loader = gtk_box_new(GTK_ORIENTATION_VERTICAL, 5);
    gtk_box_append(GTK_BOX(loader), label("安装加载器", 12, TRUE));
    GtkWidget *lrow = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 6);
    GtkStringList *games = gtk_string_list_new(NULL);
    JsonArray *inst = a->boot && json_object_has_member(a->boot, "installed") ? json_object_get_array_member(a->boot, "installed") : NULL;
    if (inst) for (guint i = 0; i < json_array_get_length(inst); i++)
        gtk_string_list_append(games, jstr(json_array_get_object_element(inst, i), "id"));
    GtkWidget *game_dd = gtk_drop_down_new(G_LIST_MODEL(games), NULL);
    if (a->loader_game) {
        for (guint i = 0; i < g_list_model_get_n_items(G_LIST_MODEL(games)); i++) {
            GtkStringObject *o = GTK_STRING_OBJECT(g_list_model_get_item(G_LIST_MODEL(games), i));
            if (g_strcmp0(gtk_string_object_get_string(o), a->loader_game) == 0) gtk_drop_down_set_selected(GTK_DROP_DOWN(game_dd), i);
            g_object_unref(o);
        }
    }
    g_signal_connect(game_dd, "notify::selected", G_CALLBACK(on_loader_game), a);
    gtk_box_append(GTK_BOX(lrow), game_dd);
    const char *kinds[] = {"Fabric", "Quilt", "NeoForge", "Forge"};
    GtkStringList *kl = gtk_string_list_new((const char * const *)kinds);
    GtkWidget *kind_dd = gtk_drop_down_new(G_LIST_MODEL(kl), NULL);
    for (guint i = 0; i < 4; i++) if (g_strcmp0(kinds[i], a->loader_kind) == 0) gtk_drop_down_set_selected(GTK_DROP_DOWN(kind_dd), i);
    g_signal_connect(kind_dd, "notify::selected", G_CALLBACK(on_loader_kind), a);
    gtk_box_append(GTK_BOX(lrow), kind_dd);
    GtkWidget *qbtn = gtk_button_new_with_label("查询版本");
    g_signal_connect(qbtn, "clicked", G_CALLBACK(on_query_loaders), a);
    gtk_box_append(GTK_BOX(lrow), qbtn);
    gtk_box_append(GTK_BOX(loader), lrow);
    if (a->loader_versions && json_array_get_length(a->loader_versions) > 0) {
        GtkWidget *vrow = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 6);
        GtkStringList *vlist = gtk_string_list_new(NULL);
        for (guint i = 0; i < json_array_get_length(a->loader_versions); i++)
            gtk_string_list_append(vlist, json_array_get_string_element(a->loader_versions, i));
        GtkWidget *ver_dd = gtk_drop_down_new(G_LIST_MODEL(vlist), NULL);
        g_signal_connect(ver_dd, "notify::selected", G_CALLBACK(on_loader_version), a);
        gtk_box_append(GTK_BOX(vrow), ver_dd);
        GtkWidget *ib = gtk_button_new_with_label("安装加载器");
        g_signal_connect(ib, "clicked", G_CALLBACK(on_install_loader), a);
        gtk_widget_set_sensitive(ib, a->install_task == NULL);
        gtk_box_append(GTK_BOX(vrow), ib);
        gtk_box_append(GTK_BOX(loader), vrow);
    }
    gtk_box_append(GTK_BOX(box), card(loader));

    GtkWidget *java = gtk_box_new(GTK_ORIENTATION_VERTICAL, 4);
    gtk_box_append(GTK_BOX(java), label("Java 运行环境", 12, TRUE));
    JsonArray *javas = a->boot && json_object_has_member(a->boot, "java") ? json_object_get_array_member(a->boot, "java") : NULL;
    if (javas && json_array_get_length(javas) > 0) {
        for (guint i = 0; i < json_array_get_length(javas); i++) {
            JsonObject *j = json_array_get_object_element(javas, i);
            GtkWidget *jr = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 6);
            char *txt = g_strdup_printf("Java %d · %s", jint(j, "version"), jstr(j, "vendor"));
            gtk_box_append(GTK_BOX(jr), label(txt, 10, FALSE));
            g_free(txt);
            GtkWidget *rm = gtk_button_new_with_label("移除");
            g_object_set_data(G_OBJECT(rm), "feature", GINT_TO_POINTER(jint(j, "version")));
            g_signal_connect(rm, "clicked", G_CALLBACK(on_remove_java), a);
            gtk_box_append(GTK_BOX(jr), rm);
            gtk_box_append(GTK_BOX(java), jr);
        }
    } else gtk_box_append(GTK_BOX(java), label("还没有检测到 Java。", 10, FALSE));
    GtkWidget *jrow = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 6);
    const int features[] = {8, 17, 21};
    for (int i = 0; i < 3; i++) {
        char *t = g_strdup_printf("安装 Java %d", features[i]);
        GtkWidget *jb = gtk_button_new_with_label(t);
        g_free(t);
        g_object_set_data(G_OBJECT(jb), "feature", GINT_TO_POINTER(features[i]));
        g_signal_connect(jb, "clicked", G_CALLBACK(on_install_java), a);
        gtk_box_append(GTK_BOX(jrow), jb);
    }
    gtk_box_append(GTK_BOX(java), jrow);
    gtk_box_append(GTK_BOX(box), card(java));

    GtkWidget *list = gtk_box_new(GTK_ORIENTATION_VERTICAL, 3);
    GtkWidget *lh = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 8);
    gtk_box_append(GTK_BOX(lh), label("正式版", 12, TRUE));
    GtkWidget *se = gtk_search_entry_new();
    gtk_widget_set_size_request(se, 150, -1);
    gtk_editable_set_text(GTK_EDITABLE(se), a->remote_query ? a->remote_query : "");
    g_signal_connect(se, "activate", G_CALLBACK(on_remote_search), a);
    gtk_box_append(GTK_BOX(lh), se);
    gtk_box_append(GTK_BOX(list), lh);
    if (!a->remote_versions || n == 0) {
        gtk_box_append(GTK_BOX(list), label("还没有读取清单。", 10, FALSE));
    } else {
        JsonObject *boot = a->boot;
        JsonArray *installed = boot && json_object_has_member(boot, "installed") ? json_object_get_array_member(boot, "installed") : NULL;
        guint limit = n < a->remote_limit ? n : a->remote_limit;
        guint shown = 0;
        for (guint i = 0; i < n && shown < limit; i++) {
            JsonObject *v = json_array_get_object_element(a->remote_versions, i);
            const char *id = jstr(v, "id");
            if (a->remote_query && *a->remote_query && !g_strrstr(id, a->remote_query)) continue;
            shown++;
            GtkWidget *row = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 8);
            gtk_box_append(GTK_BOX(row), label(id, 11, FALSE));
            GtkWidget *sp = gtk_box_new(GTK_ORIENTATION_VERTICAL, 0);
            gtk_widget_set_hexpand(sp, TRUE);
            gtk_box_append(GTK_BOX(row), sp);
            gboolean has = FALSE;
            if (installed) {
                for (guint k = 0; k < json_array_get_length(installed); k++) {
                    JsonObject *iv = json_array_get_object_element(installed, k);
                    if (g_strcmp0(jstr(iv, "id"), id) == 0) { has = TRUE; break; }
                }
            }
            if (has) {
                gtk_box_append(GTK_BOX(row), label("已安装", 9, FALSE));
                GtkWidget *rb = gtk_button_new_with_label("重装");
                g_object_set_data_full(G_OBJECT(rb), "vid", g_strdup(id), g_free);
                g_signal_connect(rb, "clicked", G_CALLBACK(on_install), a);
                gtk_box_append(GTK_BOX(row), rb);
                GtkWidget *db = gtk_button_new_with_label("删除");
                g_object_set_data_full(G_OBJECT(db), "vid", g_strdup(id), g_free);
                g_signal_connect(db, "clicked", G_CALLBACK(on_version_delete), a);
                gtk_box_append(GTK_BOX(row), db);
            } else {
                GtkWidget *ib = gtk_button_new_with_label("安装");
                g_object_set_data_full(G_OBJECT(ib), "vid", g_strdup(id), g_free);
                g_signal_connect(ib, "clicked", G_CALLBACK(on_install), a);
                gtk_widget_set_sensitive(ib, a->install_task == NULL);
                gtk_box_append(GTK_BOX(row), ib);
            }
            gtk_box_append(GTK_BOX(list), row);
        }
        if (shown >= a->remote_limit) {
            GtkWidget *more = gtk_button_new_with_label("显示更多");
            g_signal_connect(more, "clicked", G_CALLBACK(on_remote_more), a);
            gtk_box_append(GTK_BOX(list), more);
        }
    }
    gtk_box_append(GTK_BOX(box), card(list));
    gtk_box_append(GTK_BOX(a->page_host), box);
}

static void load_mods_data(App *a) {
    const char *vid = a->selected ? a->selected : "";
    char *params = g_strdup_printf("{\"versionId\":\"%s\"}", vid);
    JsonNode *node = rpc_call_node(a, "mods_scan", params);
    g_free(params);
    if (node) {
        if (JSON_NODE_HOLDS_ARRAY(node)) {
            if (a->mods) json_array_unref(a->mods);
            a->mods = json_array_ref(json_node_get_array(node));
        }
        json_node_unref(node);
        g_free(a->mods_version); a->mods_version = g_strdup(vid);
    }
}

static void on_refresh_mods(GtkButton *b, gpointer data) {
    (void)b;
    App *a = data;
    load_mods_data(a);
    rebuild(a);
}

static gboolean load_mods_idle(gpointer data) {
    App *a = data;
    load_mods_data(a);
    rebuild(a);
    return G_SOURCE_REMOVE;
}

static void on_mod_toggle(GtkCheckButton *b, gpointer data) {
    App *a = data;
    const char *path = g_object_get_data(G_OBJECT(b), "path");
    gboolean on = gtk_check_button_get_active(b);
    char *params = g_strdup_printf("{\"path\":\"%s\",\"enabled\":%s}", path, on ? "true" : "false");
    JsonObject *r = rpc_call(a, "mods_toggle", params);
    g_free(params);
    if (r) json_object_unref(r);
    load_mods_data(a);
    rebuild(a);
}

static void on_mod_delete(GtkButton *b, gpointer data) {
    App *a = data;
    const char *path = g_object_get_data(G_OBJECT(b), "path");
    char *params = g_strdup_printf("{\"path\":\"%s\"}", path);
    JsonObject *r = rpc_call(a, "mods_delete", params);
    g_free(params);
    if (r) json_object_unref(r);
    load_mods_data(a);
    rebuild(a);
}

static void on_mod_search(GtkButton *b, gpointer data) {
    (void)b;
    App *a = data;
    const char *game = (a->mr_game && *a->mr_game) ? a->mr_game : (a->selected ? a->selected : "");
    const char *loader = (a->mr_loader && *a->mr_loader) ? a->mr_loader : "fabric";
    const char *q = a->mr_query ? a->mr_query : "";
    char *params = g_strdup_printf("{\"query\":\"%s\",\"game\":\"%s\",\"loader\":\"%s\",\"offset\":0}", q, game, loader);
    JsonNode *node = rpc_call_node(a, "modrinth_search", params);
    g_free(params);
    if (node) {
        if (JSON_NODE_HOLDS_OBJECT(node)) {
            JsonObject *o = json_node_get_object(node);
            if (json_object_has_member(o, "hits")) {
                if (a->mr_hits) json_array_unref(a->mr_hits);
                a->mr_hits = json_array_ref(json_object_get_array_member(o, "hits"));
            }
            a->mr_total = jint(o, "total");
        }
        json_node_unref(node);
        rebuild(a);
    }
}

static void on_mr_game(GtkEditable *e, gpointer data) {
    App *a = data;
    g_free(a->mr_game);
    a->mr_game = g_strdup(gtk_editable_get_text(e));
}

static void on_mr_loader(GtkDropDown *dd, GParamSpec *pspec, gpointer data) {
    (void)pspec;
    App *a = data;
    static const char *loaders[] = {"fabric", "quilt", "neoforge", "forge"};
    guint i = gtk_drop_down_get_selected(dd);
    if (i < 4) { g_free(a->mr_loader); a->mr_loader = g_strdup(loaders[i]); }
}

static void on_mr_query(GtkEditable *e, gpointer data) {
    App *a = data;
    g_free(a->mr_query);
    a->mr_query = g_strdup(gtk_editable_get_text(e));
}

static void on_mod_install_hit(GtkButton *b, gpointer data) {
    App *a = data;
    const char *pid = g_object_get_data(G_OBJECT(b), "pid");
    if (!pid) return;
    const char *game = (a->mr_game && *a->mr_game) ? a->mr_game : (a->selected ? a->selected : "");
    const char *loader = (a->mr_loader && *a->mr_loader) ? a->mr_loader : "fabric";
    char *params = g_strdup_printf("{\"versionId\":\"%s\",\"projectId\":\"%s\",\"game\":\"%s\",\"loader\":\"%s\",\"includeOptional\":false}",
        a->selected ? a->selected : "", pid, game, loader);
    JsonObject *r = rpc_call(a, "modrinth_install_start", params);
    g_free(params);
    if (r) {
        const char *tid = jstr(r, "taskId");
        if (*tid) {
            g_free(a->install_task); a->install_task = g_strdup(tid);
            if (a->install_poll) g_source_remove(a->install_poll);
            a->install_poll = g_timeout_add(500, poll_install, a);
        }
        json_object_unref(r);
        rebuild(a);
    }
}

static void build_mods(App *a) {
    GtkWidget *box = gtk_box_new(GTK_ORIENTATION_VERTICAL, 8);
    GtkWidget *head = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 8);
    gtk_box_append(GTK_BOX(head), label("模组", 18, TRUE));
    gtk_box_append(GTK_BOX(head), label(a->selected ? a->selected : "先选择版本", 10, FALSE));
    GtkWidget *refresh = gtk_button_new_with_label("刷新");
    g_signal_connect(refresh, "clicked", G_CALLBACK(on_refresh_mods), a);
    gtk_box_append(GTK_BOX(head), refresh);
    gtk_box_append(GTK_BOX(box), card(head));

    GtkWidget *search = gtk_box_new(GTK_ORIENTATION_VERTICAL, 4);
    gtk_box_append(GTK_BOX(search), label("Modrinth 搜索", 12, TRUE));
    GtkWidget *srow = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 6);
    GtkWidget *q = gtk_entry_new();
    gtk_entry_set_placeholder_text(GTK_ENTRY(q), "搜索模组");
    gtk_widget_set_size_request(q, 160, -1);
    if (a->mr_query) gtk_editable_set_text(GTK_EDITABLE(q), a->mr_query);
    g_signal_connect(q, "changed", G_CALLBACK(on_mr_query), a);
    gtk_box_append(GTK_BOX(srow), q);
    GtkWidget *g = gtk_entry_new();
    gtk_entry_set_placeholder_text(GTK_ENTRY(g), "游戏版本");
    gtk_widget_set_size_request(g, 100, -1);
    gtk_editable_set_text(GTK_EDITABLE(g), (a->mr_game && *a->mr_game) ? a->mr_game : (a->selected ? a->selected : ""));
    g_signal_connect(g, "changed", G_CALLBACK(on_mr_game), a);
    gtk_box_append(GTK_BOX(srow), g);
    const char *loaders[] = {"fabric", "quilt", "neoforge", "forge"};
    GtkStringList *ll = gtk_string_list_new((const char * const *)loaders);
    GtkWidget *ld = gtk_drop_down_new(G_LIST_MODEL(ll), NULL);
    g_signal_connect(ld, "notify::selected", G_CALLBACK(on_mr_loader), a);
    gtk_box_append(GTK_BOX(srow), ld);
    GtkWidget *sb = gtk_button_new_with_label("搜索");
    g_signal_connect(sb, "clicked", G_CALLBACK(on_mod_search), a);
    gtk_box_append(GTK_BOX(srow), sb);
    gtk_box_append(GTK_BOX(search), srow);
    if (a->mr_hits && json_array_get_length(a->mr_hits) > 0) {
        char *cnt = g_strdup_printf("找到 %d 个结果", a->mr_total);
        gtk_box_append(GTK_BOX(search), label(cnt, 9, FALSE));
        g_free(cnt);
        guint lim = json_array_get_length(a->mr_hits);
        if (lim > 6) lim = 6;
        for (guint i = 0; i < lim; i++) {
            JsonObject *h = json_array_get_object_element(a->mr_hits, i);
            GtkWidget *row = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 6);
            gtk_box_append(GTK_BOX(row), label(jstr(h, "title"), 10, FALSE));
            GtkWidget *sp = gtk_box_new(GTK_ORIENTATION_VERTICAL, 0);
            gtk_widget_set_hexpand(sp, TRUE);
            gtk_box_append(GTK_BOX(row), sp);
            GtkWidget *ib = gtk_button_new_with_label("安装");
            g_object_set_data_full(G_OBJECT(ib), "pid", g_strdup(jstr(h, "projectId")), g_free);
            g_signal_connect(ib, "clicked", G_CALLBACK(on_mod_install_hit), a);
            gtk_box_append(GTK_BOX(row), ib);
            gtk_box_append(GTK_BOX(search), row);
        }
    }
    gtk_box_append(GTK_BOX(box), card(search));

    if (!a->mods || g_strcmp0(a->mods_version, a->selected ? a->selected : "") != 0)
        g_idle_add(load_mods_idle, a);
    GtkWidget *list = gtk_box_new(GTK_ORIENTATION_VERTICAL, 3);
    if (!a->mods || json_array_get_length(a->mods) == 0) {
        gtk_box_append(GTK_BOX(list), label("没有模组，或还没读取。", 10, FALSE));
    } else {
        for (guint i = 0; i < json_array_get_length(a->mods); i++) {
            JsonObject *m = json_array_get_object_element(a->mods, i);
            const char *path = jstr(m, "path");
            GtkWidget *row = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 6);
            GtkWidget *chk = gtk_check_button_new();
            gtk_check_button_set_active(GTK_CHECK_BUTTON(chk), jbool(m, "enabled"));
            g_object_set_data_full(G_OBJECT(chk), "path", g_strdup(path), g_free);
            g_signal_connect(chk, "toggled", G_CALLBACK(on_mod_toggle), a);
            gtk_box_append(GTK_BOX(row), chk);
            const char *name = jstr(m, "name");
            if (!*name) name = jstr(m, "fileName");
            gtk_box_append(GTK_BOX(row), label(name, 11, FALSE));
            GtkWidget *sp = gtk_box_new(GTK_ORIENTATION_VERTICAL, 0);
            gtk_widget_set_hexpand(sp, TRUE);
            gtk_box_append(GTK_BOX(row), sp);
            GtkWidget *del = gtk_button_new_with_label("删除");
            g_object_set_data_full(G_OBJECT(del), "path", g_strdup(path), g_free);
            g_signal_connect(del, "clicked", G_CALLBACK(on_mod_delete), a);
            gtk_box_append(GTK_BOX(row), del);
            gtk_box_append(GTK_BOX(list), row);
        }
    }
    gtk_box_append(GTK_BOX(box), card(list));
    gtk_box_append(GTK_BOX(a->page_host), box);
}

static void load_saves_data(App *a) {
    if (a->saves_loading) return;
    a->saves_loading = TRUE;
    const char *vid = a->selected ? a->selected : "";
    char *params = g_strdup_printf("{\"versionId\":\"%s\"}", vid);
    JsonNode *n1 = rpc_call_node(a, "saves_list", params);
    JsonNode *n2 = rpc_call_node(a, "saves_list_backups", params);
    g_free(params);
    if (n1) {
        if (JSON_NODE_HOLDS_ARRAY(n1)) { if (a->saves) json_array_unref(a->saves); a->saves = json_array_ref(json_node_get_array(n1)); }
        json_node_unref(n1);
    }
    if (n2) {
        if (JSON_NODE_HOLDS_ARRAY(n2)) { if (a->backups) json_array_unref(a->backups); a->backups = json_array_ref(json_node_get_array(n2)); }
        json_node_unref(n2);
    }
    g_free(a->saves_version); a->saves_version = g_strdup(vid);
    a->saves_loading = FALSE;
}

static gboolean load_saves_idle(gpointer data) {
    App *a = data;
    load_saves_data(a);
    rebuild(a);
    return G_SOURCE_REMOVE;
}

static void on_refresh_saves(GtkButton *b, gpointer data) {
    (void)b;
    App *a = data;
    load_saves_data(a);
    rebuild(a);
}

static void on_backup_world(GtkButton *b, gpointer data) {
    App *a = data;
    const char *id = g_object_get_data(G_OBJECT(b), "sid");
    const char *name = g_object_get_data(G_OBJECT(b), "sname");
    if (!id) return;
    char *params = g_strdup_printf("{\"versionId\":\"%s\",\"saveId\":\"%s\",\"label\":\"%s\"}",
        a->selected ? a->selected : "", id, name ? name : "");
    JsonObject *r = rpc_call(a, "saves_backup", params);
    g_free(params);
    if (r) json_object_unref(r);
    load_saves_data(a);
    rebuild(a);
}

static void on_restore_backup(GtkButton *b, gpointer data) {
    App *a = data;
    const char *id = g_object_get_data(G_OBJECT(b), "bid");
    if (!id) return;
    char *params = g_strdup_printf("{\"versionId\":\"%s\",\"backupId\":\"%s\"}", a->selected ? a->selected : "", id);
    JsonObject *r = rpc_call(a, "saves_restore", params);
    g_free(params);
    if (r) json_object_unref(r);
    load_saves_data(a);
    rebuild(a);
}

static void on_delete_backup(GtkButton *b, gpointer data) {
    App *a = data;
    const char *id = g_object_get_data(G_OBJECT(b), "bid");
    if (!id) return;
    char *params = g_strdup_printf("{\"backupId\":\"%s\"}", id);
    JsonObject *r = rpc_call(a, "saves_delete_backup", params);
    g_free(params);
    if (r) json_object_unref(r);
    load_saves_data(a);
    rebuild(a);
}

static void build_saves(App *a) {
    GtkWidget *box = gtk_box_new(GTK_ORIENTATION_VERTICAL, 8);
    GtkWidget *head = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 8);
    gtk_box_append(GTK_BOX(head), label("存档", 18, TRUE));
    gtk_box_append(GTK_BOX(head), label(a->selected ? a->selected : "先选择版本", 10, FALSE));
    GtkWidget *refresh = gtk_button_new_with_label("刷新");
    g_signal_connect(refresh, "clicked", G_CALLBACK(on_refresh_saves), a);
    gtk_box_append(GTK_BOX(head), refresh);
    gtk_box_append(GTK_BOX(box), card(head));

    if (!a->saves || g_strcmp0(a->saves_version, a->selected ? a->selected : "") != 0)
        g_idle_add(load_saves_idle, a);

    GtkWidget *worlds = gtk_box_new(GTK_ORIENTATION_VERTICAL, 3);
    gtk_box_append(GTK_BOX(worlds), label("世界", 12, TRUE));
    if (!a->saves || json_array_get_length(a->saves) == 0) {
        gtk_box_append(GTK_BOX(worlds), label("没有存档，或还没读取。", 10, FALSE));
    } else {
        for (guint i = 0; i < json_array_get_length(a->saves); i++) {
            JsonObject *w = json_array_get_object_element(a->saves, i);
            GtkWidget *row = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 6);
            gtk_box_append(GTK_BOX(row), label(jstr(w, "name"), 11, FALSE));
            GtkWidget *sp = gtk_box_new(GTK_ORIENTATION_VERTICAL, 0);
            gtk_widget_set_hexpand(sp, TRUE);
            gtk_box_append(GTK_BOX(row), sp);
            GtkWidget *b = gtk_button_new_with_label("备份");
            g_object_set_data_full(G_OBJECT(b), "sid", g_strdup(jstr(w, "id")), g_free);
            g_object_set_data_full(G_OBJECT(b), "sname", g_strdup(jstr(w, "name")), g_free);
            g_signal_connect(b, "clicked", G_CALLBACK(on_backup_world), a);
            gtk_box_append(GTK_BOX(row), b);
            gtk_box_append(GTK_BOX(worlds), row);
        }
    }
    gtk_box_append(GTK_BOX(box), card(worlds));

    GtkWidget *backups = gtk_box_new(GTK_ORIENTATION_VERTICAL, 3);
    gtk_box_append(GTK_BOX(backups), label("备份", 12, TRUE));
    if (!a->backups || json_array_get_length(a->backups) == 0) {
        gtk_box_append(GTK_BOX(backups), label("还没有备份。", 10, FALSE));
    } else {
        for (guint i = 0; i < json_array_get_length(a->backups); i++) {
            JsonObject *bk = json_array_get_object_element(a->backups, i);
            GtkWidget *row = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 6);
            const char *lb = jstr(bk, "label");
            gtk_box_append(GTK_BOX(row), label(*lb ? lb : jstr(bk, "world"), 11, FALSE));
            GtkWidget *sp = gtk_box_new(GTK_ORIENTATION_VERTICAL, 0);
            gtk_widget_set_hexpand(sp, TRUE);
            gtk_box_append(GTK_BOX(row), sp);
            GtkWidget *rb = gtk_button_new_with_label("还原");
            g_object_set_data_full(G_OBJECT(rb), "bid", g_strdup(jstr(bk, "id")), g_free);
            g_signal_connect(rb, "clicked", G_CALLBACK(on_restore_backup), a);
            gtk_box_append(GTK_BOX(row), rb);
            GtkWidget *db = gtk_button_new_with_label("删除");
            g_object_set_data_full(G_OBJECT(db), "bid", g_strdup(jstr(bk, "id")), g_free);
            g_signal_connect(db, "clicked", G_CALLBACK(on_delete_backup), a);
            gtk_box_append(GTK_BOX(row), db);
            gtk_box_append(GTK_BOX(backups), row);
        }
    }
    gtk_box_append(GTK_BOX(box), card(backups));
    gtk_box_append(GTK_BOX(a->page_host), box);
}

static void load_packs_data(App *a) {
    JsonNode *node = rpc_call_node(a, "modpack_list", "{}");
    if (node) {
        if (JSON_NODE_HOLDS_ARRAY(node)) {
            if (a->packs) json_array_unref(a->packs);
            a->packs = json_array_ref(json_node_get_array(node));
        }
        json_node_unref(node);
        a->packs_loaded = TRUE;
    }
}

static gboolean load_packs_idle(gpointer data) {
    App *a = data;
    load_packs_data(a);
    rebuild(a);
    return G_SOURCE_REMOVE;
}

static void on_inspect_pack(GtkButton *b, gpointer data) {
    (void)b;
    App *a = data;
    if (!a->pack_path || !*a->pack_path) return;
    char *params = g_strdup_printf("{\"path\":\"%s\"}", a->pack_path);
    JsonObject *r = rpc_call(a, "modpack_inspect", params);
    g_free(params);
    if (r) {
        char *txt = g_strdup_printf("%s · MC %s", jstr(r, "name"),
            json_object_has_member(r, "dependencies") &&
            json_object_get_object_member(r, "dependencies") &&
            json_object_has_member(json_object_get_object_member(r, "dependencies"), "minecraft")
                ? json_object_get_string_member(json_object_get_object_member(r, "dependencies"), "minecraft") : "?");
        g_free(a->pack_summary); a->pack_summary = txt;
        json_object_unref(r);
        rebuild(a);
    }
}

static void on_pack_path(GtkEditable *e, gpointer data) {
    App *a = data;
    g_free(a->pack_path);
    a->pack_path = g_strdup(gtk_editable_get_text(e));
}

static void on_import_pack(GtkButton *b, gpointer data) {
    (void)b;
    App *a = data;
    if (!a->pack_path || !*a->pack_path || a->install_task) return;
    a->packs_loaded = FALSE;
    char *params = g_strdup_printf("{\"path\":\"%s\"}", a->pack_path);
    JsonObject *r = rpc_call(a, "modpack_import_start", params);
    g_free(params);
    if (r) {
        const char *tid = jstr(r, "taskId");
        if (*tid) {
            g_free(a->install_task); a->install_task = g_strdup(tid);
            if (a->install_poll) g_source_remove(a->install_poll);
            a->install_poll = g_timeout_add(500, poll_install, a);
        }
        json_object_unref(r);
        rebuild(a);
    }
}

static void on_export_pack(GtkButton *b, gpointer data) {
    (void)b;
    App *a = data;
    if (!a->selected) return;
    char *dest = g_build_filename(g_get_home_dir(), "Downloads", g_strconcat(a->selected, ".mrpack", NULL), NULL);
    char *params = g_strdup_printf("{\"versionId\":\"%s\",\"destination\":\"%s\",\"name\":\"%s\",\"summary\":\"GlassMC 导出\"}",
        a->selected, dest, a->selected);
    JsonObject *r = rpc_call(a, "modpack_export", params);
    g_free(params); g_free(dest);
    if (r) json_object_unref(r);
    rebuild(a);
}

static void on_refresh_packs(GtkButton *b, gpointer data) {
    (void)b;
    App *a = data;
    load_packs_data(a);
    rebuild(a);
}

static void build_packs(App *a) {
    GtkWidget *box = gtk_box_new(GTK_ORIENTATION_VERTICAL, 8);
    GtkWidget *head = gtk_box_new(GTK_ORIENTATION_VERTICAL, 4);
    gtk_box_append(GTK_BOX(head), label("整合包", 18, TRUE));
    GtkWidget *row = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 6);
    GtkWidget *pe = gtk_entry_new();
    gtk_entry_set_placeholder_text(GTK_ENTRY(pe), "粘贴 .mrpack 路径");
    gtk_widget_set_size_request(pe, 360, -1);
    if (a->pack_path) gtk_editable_set_text(GTK_EDITABLE(pe), a->pack_path);
    g_signal_connect(pe, "changed", G_CALLBACK(on_pack_path), a);
    gtk_box_append(GTK_BOX(row), pe);
    GtkWidget *ins = gtk_button_new_with_label("检查");
    g_signal_connect(ins, "clicked", G_CALLBACK(on_inspect_pack), a);
    gtk_box_append(GTK_BOX(row), ins);
    GtkWidget *imp = gtk_button_new_with_label("导入");
    g_signal_connect(imp, "clicked", G_CALLBACK(on_import_pack), a);
    gtk_box_append(GTK_BOX(row), imp);
    gtk_box_append(GTK_BOX(head), row);
    if (a->pack_summary) gtk_box_append(GTK_BOX(head), label(a->pack_summary, 10, FALSE));
    GtkWidget *exp = gtk_button_new_with_label("导出当前版本");
    g_signal_connect(exp, "clicked", G_CALLBACK(on_export_pack), a);
    gtk_box_append(GTK_BOX(head), exp);
    gtk_box_append(GTK_BOX(box), card(head));

    if (!a->packs_loaded) g_idle_add(load_packs_idle, a);
    GtkWidget *list = gtk_box_new(GTK_ORIENTATION_VERTICAL, 3);
    gtk_box_append(GTK_BOX(list), label("已导入", 12, TRUE));
    if (!a->packs || json_array_get_length(a->packs) == 0) {
        gtk_box_append(GTK_BOX(list), label("还没有导入整合包。", 10, FALSE));
    } else {
        for (guint i = 0; i < json_array_get_length(a->packs); i++) {
            JsonObject *p = json_array_get_object_element(a->packs, i);
            char *txt = g_strdup_printf("%s · %s · %s %s · %d 个文件",
                jstr(p, "name"), jstr(p, "gameVersion"), jstr(p, "loader"),
                jstr(p, "loaderVersion"), jint(p, "modCount"));
            gtk_box_append(GTK_BOX(list), label(txt, 10, FALSE));
            g_free(txt);
        }
    }
    gtk_box_append(GTK_BOX(box), card(list));
    gtk_box_append(GTK_BOX(a->page_host), box);
}

static void load_online_data(App *a) {
    JsonObject *r = rpc_call(a, "tc_snapshot", "{}");
    if (r) { if (a->tc) json_object_unref(a->tc); a->tc = r; a->online_loaded = TRUE; }
}

static gboolean load_online_idle(gpointer data) {
    App *a = data; load_online_data(a); rebuild(a); return G_SOURCE_REMOVE;
}

static void on_tc_refresh(GtkButton *b, gpointer data) {
    (void)b; App *a = data;
    JsonObject *r = rpc_call(a, "tc_refresh", "{}");
    if (r) json_object_unref(r);
    load_online_data(a); rebuild(a);
}

static void on_tc_room(GtkEditable *e, gpointer data) {
    App *a = data; g_free(a->tc_room); a->tc_room = g_strdup(gtk_editable_get_text(e));
}

static void on_tc_create(GtkButton *b, gpointer data) {
    (void)b; App *a = data;
    const char *player = a->boot && json_object_has_member(a->boot, "activeAccount") &&
        json_object_get_object_member(a->boot, "activeAccount") ? jstr(json_object_get_object_member(a->boot, "activeAccount"), "username") : "Player";
    char *params = g_strdup_printf("{\"player\":\"%s\"}", *player ? player : "Player");
    JsonObject *r = rpc_call(a, "tc_create_room", params); g_free(params);
    if (r) json_object_unref(r);
    load_online_data(a); rebuild(a);
}

static void on_tc_join(GtkButton *b, gpointer data) {
    (void)b; App *a = data;
    if (!a->tc_room || !*a->tc_room) return;
    char *params = g_strdup_printf("{\"room\":\"%s\",\"player\":\"Player\"}", a->tc_room);
    JsonObject *r = rpc_call(a, "tc_join_room", params); g_free(params);
    if (r) json_object_unref(r);
    load_online_data(a); rebuild(a);
}

static void on_tc_leave(GtkButton *b, gpointer data) {
    (void)b; App *a = data;
    JsonObject *r = rpc_call(a, "tc_leave", "{}");
    if (r) json_object_unref(r);
    load_online_data(a); rebuild(a);
}

static void build_online(App *a) {
    GtkWidget *box = gtk_box_new(GTK_ORIENTATION_VERTICAL, 8);
    GtkWidget *head = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 8);
    gtk_box_append(GTK_BOX(head), label("联机", 18, TRUE));
    gboolean ready = a->tc && jbool(a->tc, "ready");
    gboolean prep = a->tc && jbool(a->tc, "preparing");
    gtk_box_append(GTK_BOX(head), label(ready ? "已就绪" : (prep ? "准备中" : "未启动"), 10, FALSE));
    GtkWidget *refresh = gtk_button_new_with_label("刷新");
    g_signal_connect(refresh, "clicked", G_CALLBACK(on_tc_refresh), a);
    gtk_box_append(GTK_BOX(head), refresh);
    gtk_box_append(GTK_BOX(box), card(head));

    GtkWidget *body = gtk_box_new(GTK_ORIENTATION_VERTICAL, 4);
    if (a->tc) {
        char *labeltxt = g_strdup_printf("Terracotta %s%s", jstr(a->tc, "version"),
            json_object_has_member(a->tc, "port") ? " · 端口已开" : "");
        gtk_box_append(GTK_BOX(body), label(labeltxt, 11, FALSE)); g_free(labeltxt);
        if (json_object_has_member(a->tc, "error"))
            gtk_box_append(GTK_BOX(body), label(jstr(a->tc, "error"), 10, FALSE));
        if (prep) gtk_box_append(GTK_BOX(body), label(jstr(a->tc, "prepareText"), 10, FALSE));
    }
    GtkWidget *actions = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 6);
    GtkWidget *create = gtk_button_new_with_label("创建房间");
    g_signal_connect(create, "clicked", G_CALLBACK(on_tc_create), a);
    gtk_box_append(GTK_BOX(actions), create);
    GtkWidget *leave = gtk_button_new_with_label("退出");
    g_signal_connect(leave, "clicked", G_CALLBACK(on_tc_leave), a);
    gtk_box_append(GTK_BOX(actions), leave);
    gtk_box_append(GTK_BOX(body), actions);
    GtkWidget *jrow = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 6);
    GtkWidget *room = gtk_entry_new();
    gtk_entry_set_placeholder_text(GTK_ENTRY(room), "房间码");
    gtk_widget_set_size_request(room, 160, -1);
    if (a->tc_room) gtk_editable_set_text(GTK_EDITABLE(room), a->tc_room);
    g_signal_connect(room, "changed", G_CALLBACK(on_tc_room), a);
    gtk_box_append(GTK_BOX(jrow), room);
    GtkWidget *join = gtk_button_new_with_label("加入房间");
    g_signal_connect(join, "clicked", G_CALLBACK(on_tc_join), a);
    gtk_box_append(GTK_BOX(jrow), join);
    gtk_box_append(GTK_BOX(body), jrow);
    gtk_box_append(GTK_BOX(box), card(body));
    if (!a->online_loaded) g_idle_add(load_online_idle, a);
    gtk_box_append(GTK_BOX(a->page_host), box);
}

static void load_servers_data(App *a) {
    JsonNode *n = rpc_call_node(a, "servers_list", "{}");
    if (n) {
        if (JSON_NODE_HOLDS_ARRAY(n)) { if (a->servers) json_array_unref(a->servers); a->servers = json_array_ref(json_node_get_array(n)); }
        json_node_unref(n); a->servers_loaded = TRUE;
    }
}

static gboolean load_servers_idle(gpointer data) {
    App *a = data; load_servers_data(a); rebuild(a); return G_SOURCE_REMOVE;
}

static void on_ping_servers(GtkButton *b, gpointer data) {
    (void)b; App *a = data;
    JsonNode *n = rpc_call_node(a, "servers_ping_all", "{}");
    if (n) {
        if (JSON_NODE_HOLDS_ARRAY(n)) { if (a->servers) json_array_unref(a->servers); a->servers = json_array_ref(json_node_get_array(n)); }
        json_node_unref(n);
    }
    a->servers_loaded = TRUE; rebuild(a);
}

static void on_remove_server(GtkButton *b, gpointer data) {
    App *a = data;
    const char *id = g_object_get_data(G_OBJECT(b), "sid");
    if (!id) return;
    char *params = g_strdup_printf("{\"id\":\"%s\"}", id);
    JsonObject *r = rpc_call(a, "servers_remove", params); g_free(params);
    if (r) json_object_unref(r);
    load_servers_data(a); rebuild(a);
}

static void build_servers(App *a) {
    GtkWidget *box = gtk_box_new(GTK_ORIENTATION_VERTICAL, 8);
    GtkWidget *head = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 8);
    gtk_box_append(GTK_BOX(head), label("服务器", 18, TRUE));
    GtkWidget *ping = gtk_button_new_with_label("全部 Ping");
    g_signal_connect(ping, "clicked", G_CALLBACK(on_ping_servers), a);
    gtk_box_append(GTK_BOX(head), ping);
    gtk_box_append(GTK_BOX(box), card(head));
    GtkWidget *list = gtk_box_new(GTK_ORIENTATION_VERTICAL, 3);
    if (!a->servers || json_array_get_length(a->servers) == 0) {
        gtk_box_append(GTK_BOX(list), label("还没有收藏服务器。", 10, FALSE));
    } else {
        for (guint i = 0; i < json_array_get_length(a->servers); i++) {
            JsonObject *srv = json_array_get_object_element(a->servers, i);
            GtkWidget *row = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 6);
            const char *nm = jstr(srv, "name");
            char *txt = g_strdup_printf("%s · %s:%d", *nm ? nm : jstr(srv, "address"), jstr(srv, "address"), jint(srv, "port"));
            gtk_box_append(GTK_BOX(row), label(txt, 10, FALSE)); g_free(txt);
            GtkWidget *sp = gtk_box_new(GTK_ORIENTATION_VERTICAL, 0); gtk_widget_set_hexpand(sp, TRUE); gtk_box_append(GTK_BOX(row), sp);
            GtkWidget *del = gtk_button_new_with_label("删除");
            g_object_set_data_full(G_OBJECT(del), "sid", g_strdup(jstr(srv, "id")), g_free);
            g_signal_connect(del, "clicked", G_CALLBACK(on_remove_server), a);
            gtk_box_append(GTK_BOX(row), del);
            gtk_box_append(GTK_BOX(list), row);
        }
    }
    gtk_box_append(GTK_BOX(box), card(list));
    if (!a->servers_loaded) g_idle_add(load_servers_idle, a);
    gtk_box_append(GTK_BOX(a->page_host), box);
}

static void load_diag_data(App *a) {
    const char *vid = a->selected ? a->selected : "";
    char *params = g_strdup_printf("{\"versionId\":\"%s\"}", vid);
    JsonObject *cr = rpc_call(a, "diagnostics_crash", params);
    if (cr) { if (a->crash) json_object_unref(a->crash); a->crash = cr; }
    JsonNode *n = rpc_call_node(a, "diagnostics_cleanup_scan", params);
    if (n) {
        if (JSON_NODE_HOLDS_ARRAY(n)) { if (a->cleanup) json_array_unref(a->cleanup); a->cleanup = json_array_ref(json_node_get_array(n)); }
        json_node_unref(n);
    }
    g_free(params);
    a->diag_loaded = TRUE;
}

static gboolean load_diag_idle(gpointer data) {
    App *a = data; load_diag_data(a); rebuild(a); return G_SOURCE_REMOVE;
}

static void on_export_logs(GtkButton *b, gpointer data) {
    (void)b; App *a = data;
    char *params = g_strdup_printf("{\"versionId\":\"%s\"}", a->selected ? a->selected : "");
    JsonObject *r = rpc_call(a, "diagnostics_logs_export", params); g_free(params);
    if (r) json_object_unref(r);
    rebuild(a);
}

static void on_refresh_diag(GtkButton *b, gpointer data) {
    (void)b; App *a = data;
    load_diag_data(a); rebuild(a);
}

static void build_diagnostics(App *a) {
    GtkWidget *box = gtk_box_new(GTK_ORIENTATION_VERTICAL, 8);
    GtkWidget *head = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 8);
    gtk_box_append(GTK_BOX(head), label("诊断", 18, TRUE));
    GtkWidget *scan = gtk_button_new_with_label("重新扫描");
    g_signal_connect(scan, "clicked", G_CALLBACK(on_refresh_diag), a);
    gtk_box_append(GTK_BOX(head), scan);
    GtkWidget *exp = gtk_button_new_with_label("导出日志");
    g_signal_connect(exp, "clicked", G_CALLBACK(on_export_logs), a);
    gtk_box_append(GTK_BOX(head), exp);
    gtk_box_append(GTK_BOX(box), card(head));

    if (a->crash && json_object_has_member(a->crash, "title")) {
        GtkWidget *cr = gtk_box_new(GTK_ORIENTATION_VERTICAL, 3);
        gtk_box_append(GTK_BOX(cr), label(jstr(a->crash, "title"), 12, TRUE));
        gtk_box_append(GTK_BOX(cr), label(jstr(a->crash, "reason"), 10, FALSE));
        if (json_object_has_member(a->crash, "suggestions")) {
            JsonArray *sg = json_object_get_array_member(a->crash, "suggestions");
            for (guint i = 0; sg && i < json_array_get_length(sg); i++)
                gtk_box_append(GTK_BOX(cr), label(json_array_get_string_element(sg, i), 10, FALSE));
        }
        gtk_box_append(GTK_BOX(box), card(cr));
    }
    GtkWidget *cl = gtk_box_new(GTK_ORIENTATION_VERTICAL, 3);
    gtk_box_append(GTK_BOX(cl), label("可清理项", 12, TRUE));
    if (!a->cleanup || json_array_get_length(a->cleanup) == 0)
        gtk_box_append(GTK_BOX(cl), label("没有可清理项。", 10, FALSE));
    else for (guint i = 0; i < json_array_get_length(a->cleanup); i++) {
        JsonObject *it = json_array_get_object_element(a->cleanup, i);
        char *txt = g_strdup_printf("%s · %llu MB", jstr(it, "description"), (unsigned long long)jint(it, "size") / 1024 / 1024);
        gtk_box_append(GTK_BOX(cl), label(txt, 10, FALSE)); g_free(txt);
    }
    gtk_box_append(GTK_BOX(box), card(cl));
    if (!a->diag_loaded) g_idle_add(load_diag_idle, a);
    gtk_box_append(GTK_BOX(a->page_host), box);
}

static void load_extras(App *a) {
    if (a->extras_loaded) return;
    a->extras_loaded = TRUE;
    JsonObject *r;
    if ((r = rpc_call(a, "frp_status", "{}"))) { if (a->frp) json_object_unref(a->frp); a->frp = r; }
    if ((r = rpc_call(a, "frp_config_get", "{}"))) { if (a->frp_cfg) json_object_unref(a->frp_cfg); a->frp_cfg = r; }
    if ((r = rpc_call(a, "tweaks_get", "{}"))) { if (a->tweaks) json_object_unref(a->tweaks); a->tweaks = r; }
    char *mp = g_strdup_printf("{\"versionId\":\"%s\"}", a->selected ? a->selected : "");
    if ((r = rpc_call(a, "memory_recommend", mp))) { if (a->mem) json_object_unref(a->mem); a->mem = r; }
    if ((r = rpc_call(a, "community_share_text", mp))) {
        g_free(a->share); a->share = g_strdup(jstr(r, "text")); json_object_unref(r);
    }
    if ((r = rpc_call(a, "update_check", "{}"))) { if (a->upd) json_object_unref(a->upd); a->upd = r; }
    JsonNode *n = rpc_call_node(a, "tasks_list", "{}");
    if (n) { if (JSON_NODE_HOLDS_ARRAY(n)) { if (a->tasks) json_array_unref(a->tasks); a->tasks = json_array_ref(json_node_get_array(n)); } json_node_unref(n); }
    g_free(mp);
}

static gboolean load_extras_idle(gpointer data) {
    App *a = data; load_extras(a); rebuild(a); return G_SOURCE_REMOVE;
}

static void on_frp_addr(GtkEditable *e, gpointer data) { App *a=data; g_free(a->frp_addr); a->frp_addr=g_strdup(gtk_editable_get_text(e)); }
static void on_frp_token(GtkEditable *e, gpointer data) { App *a=data; g_free(a->frp_token); a->frp_token=g_strdup(gtk_editable_get_text(e)); }

static void on_save_frp(GtkButton *b, gpointer data) {
    (void)b; App *a=data;
    const char *addr=a->frp_addr?a->frp_addr:"", *tok=a->frp_token?a->frp_token:"";
    char *params=g_strdup_printf("{\"config\":{\"serverAddr\":\"%s\",\"serverPort\":7000,\"token\":\"%s\",\"remotePort\":25565,\"localPort\":25565,\"protocol\":\"tcp\"}}",addr,tok);
    JsonObject *r=rpc_call(a,"frp_config_save",params); g_free(params);
    if(r) json_object_unref(r);
    a->extras_loaded=FALSE; rebuild(a);
}

static void on_frp_start(GtkButton *b, gpointer data) { (void)b; App *a=data; JsonObject*r=rpc_call(a,"frp_start","{}"); if(r)json_object_unref(r); a->extras_loaded=FALSE; rebuild(a); }
static void on_frp_stop(GtkButton *b, gpointer data) { (void)b; App *a=data; JsonObject*r=rpc_call(a,"frp_stop","{}"); if(r)json_object_unref(r); a->extras_loaded=FALSE; rebuild(a); }

static void build_frp(App *a) {
    GtkWidget *box=gtk_box_new(GTK_ORIENTATION_VERTICAL,6);
    GtkWidget *head=gtk_box_new(GTK_ORIENTATION_HORIZONTAL,8);
    gtk_box_append(GTK_BOX(head),label("FRP 穿透",18,TRUE));
    gtk_box_append(GTK_BOX(head),label(a->frp&&jbool(a->frp,"running")?"运行中":"未运行",10,FALSE));
    gtk_box_append(GTK_BOX(box),card(head));
    GtkWidget *addr=gtk_entry_new(); gtk_entry_set_placeholder_text(GTK_ENTRY(addr),"服务器地址");
    if(a->frp_cfg) gtk_editable_set_text(GTK_EDITABLE(addr),jstr(a->frp_cfg,"serverAddr"));
    g_signal_connect(addr,"changed",G_CALLBACK(on_frp_addr),a); gtk_box_append(GTK_BOX(box),addr);
    GtkWidget *tok=gtk_entry_new(); gtk_entry_set_placeholder_text(GTK_ENTRY(tok),"Token");
    if(a->frp_cfg) gtk_editable_set_text(GTK_EDITABLE(tok),jstr(a->frp_cfg,"token"));
    g_signal_connect(tok,"changed",G_CALLBACK(on_frp_token),a); gtk_box_append(GTK_BOX(box),tok);
    GtkWidget *row=gtk_box_new(GTK_ORIENTATION_HORIZONTAL,6);
    GtkWidget *save=gtk_button_new_with_label("保存"); g_signal_connect(save,"clicked",G_CALLBACK(on_save_frp),a); gtk_box_append(GTK_BOX(row),save);
    GtkWidget *start=gtk_button_new_with_label("启动"); g_signal_connect(start,"clicked",G_CALLBACK(on_frp_start),a); gtk_box_append(GTK_BOX(row),start);
    GtkWidget *stop=gtk_button_new_with_label("停止"); g_signal_connect(stop,"clicked",G_CALLBACK(on_frp_stop),a); gtk_box_append(GTK_BOX(row),stop);
    gtk_box_append(GTK_BOX(box),row);
    if(!a->extras_loaded) g_idle_add(load_extras_idle,a);
    gtk_box_append(GTK_BOX(a->page_host),box);
}

static void on_tweak(GtkCheckButton *b, gpointer data) {
    App *a=data; const char *key=g_object_get_data(G_OBJECT(b),"key");
    char *params=g_strdup_printf("{\"patch\":{\"%s\":%s}}",key,gtk_check_button_get_active(b)?"true":"false");
    JsonObject *r=rpc_call(a,"tweaks_set",params); g_free(params);
    if(r){if(a->tweaks)json_object_unref(a->tweaks);a->tweaks=r;}
    rebuild(a);
}

static void build_tune(App *a) {
    GtkWidget *box=gtk_box_new(GTK_ORIENTATION_VERTICAL,6);
    gtk_box_append(GTK_BOX(box),label("调优",18,TRUE));
    if(a->mem){char*t=g_strdup_printf("推荐内存 %d GB · %s",jint(a->mem,"recommendedGb"),jstr(a->mem,"reason"));gtk_box_append(GTK_BOX(box),label(t,10,FALSE));g_free(t);}
    const char *keys[]={"lowMemory","smartGc","touchMode"}; const char *names[]={"低内存模式","智能 GC","触控模式"};
    for(int i=0;i<3;i++){
        GtkWidget *c=gtk_check_button_new_with_label(names[i]);
        gtk_check_button_set_active(GTK_CHECK_BUTTON(c),a->tweaks&&jbool(a->tweaks,keys[i]));
        g_object_set_data_full(G_OBJECT(c),"key",g_strdup(keys[i]),g_free);
        g_signal_connect(c,"toggled",G_CALLBACK(on_tweak),a); gtk_box_append(GTK_BOX(box),c);
    }
    if(!a->extras_loaded) g_idle_add(load_extras_idle,a);
    gtk_box_append(GTK_BOX(a->page_host),box);
}

static void on_copy_share(GtkButton *b, gpointer data) { (void)b; App*a=data; GdkClipboard*c=gdk_display_get_clipboard(gdk_display_get_default()); gdk_clipboard_set_text(c,a->share?a->share:""); }

static void build_community(App *a) {
    GtkWidget *box=gtk_box_new(GTK_ORIENTATION_VERTICAL,6);
    GtkWidget *head=gtk_box_new(GTK_ORIENTATION_HORIZONTAL,8);
    gtk_box_append(GTK_BOX(head),label("社区分享",18,TRUE));
    GtkWidget *cp=gtk_button_new_with_label("复制分享文案"); g_signal_connect(cp,"clicked",G_CALLBACK(on_copy_share),a); gtk_box_append(GTK_BOX(head),cp);
    gtk_box_append(GTK_BOX(box),head);
    GtkWidget *tv=gtk_text_view_new(); gtk_text_buffer_set_text(gtk_text_view_get_buffer(GTK_TEXT_VIEW(tv)),a->share?a->share:"选择版本后生成分享文案。",-1);
    gtk_text_view_set_editable(GTK_TEXT_VIEW(tv),FALSE); gtk_widget_set_size_request(tv,-1,220);
    gtk_box_append(GTK_BOX(box),tv);
    if(!a->extras_loaded) g_idle_add(load_extras_idle,a);
    gtk_box_append(GTK_BOX(a->page_host),box);
}

static void on_check_update(GtkButton *b, gpointer data) { (void)b; App*a=data; JsonObject*r=rpc_call(a,"update_check","{}"); if(r){if(a->upd)json_object_unref(a->upd);a->upd=r;} rebuild(a); }
static void build_update(App *a) {
    GtkWidget *box=gtk_box_new(GTK_ORIENTATION_VERTICAL,6);
    GtkWidget *head=gtk_box_new(GTK_ORIENTATION_HORIZONTAL,8);
    gtk_box_append(GTK_BOX(head),label("更新",18,TRUE));
    GtkWidget *ck=gtk_button_new_with_label("检查更新"); g_signal_connect(ck,"clicked",G_CALLBACK(on_check_update),a); gtk_box_append(GTK_BOX(head),ck);
    gtk_box_append(GTK_BOX(box),head);
    if(a->upd){char*t=g_strdup_printf("当前 %s → 最新 %s",jstr(a->upd,"current"),jstr(a->upd,"latest"));gtk_box_append(GTK_BOX(box),label(t,10,FALSE));g_free(t);gtk_box_append(GTK_BOX(box),label(jbool(a->upd,"hasUpdate")?"发现新版本":"已是最新版本",10,FALSE));}
    else gtk_box_append(GTK_BOX(box),label("尚未检查。",10,FALSE));
    if(!a->extras_loaded) g_idle_add(load_extras_idle,a);
    gtk_box_append(GTK_BOX(a->page_host),box);
}

static void on_cancel_task(GtkButton *b, gpointer data) { App*a=data; const char*id=g_object_get_data(G_OBJECT(b),"tid"); if(!id)return; char*p=g_strdup_printf("{\"taskId\":\"%s\"}",id); JsonObject*r=rpc_call(a,"tasks_cancel",p);g_free(p);if(r)json_object_unref(r);a->extras_loaded=FALSE;rebuild(a); }
static void build_tasks(App *a) {
    GtkWidget *box=gtk_box_new(GTK_ORIENTATION_VERTICAL,4);
    gtk_box_append(GTK_BOX(box),label("任务",18,TRUE));
    if(!a->tasks||json_array_get_length(a->tasks)==0) gtk_box_append(GTK_BOX(box),label("没有任务记录。",10,FALSE));
    else for(guint i=0;i<json_array_get_length(a->tasks);i++){
        JsonObject*t=json_array_get_object_element(a->tasks,i); GtkWidget*row=gtk_box_new(GTK_ORIENTATION_HORIZONTAL,6);
        char*txt=g_strdup_printf("%s · %s",jstr(t,"label")[0]?jstr(t,"label"):jstr(t,"method"),jstr(t,"status"));
        gtk_box_append(GTK_BOX(row),label(txt,10,FALSE));g_free(txt);
        if(g_strcmp0(jstr(t,"status"),"running")==0){GtkWidget*c=gtk_button_new_with_label("取消");g_object_set_data_full(G_OBJECT(c),"tid",g_strdup(jstr(t,"taskId")),g_free);g_signal_connect(c,"clicked",G_CALLBACK(on_cancel_task),a);gtk_box_append(GTK_BOX(row),c);}
        gtk_box_append(GTK_BOX(box),row);
    }
    if(!a->extras_loaded) g_idle_add(load_extras_idle,a);
    gtk_box_append(GTK_BOX(a->page_host),box);
}

static void build_about(App *a) {
    (void)a; GtkWidget *box=gtk_box_new(GTK_ORIENTATION_VERTICAL,4);
    gtk_box_append(GTK_BOX(box),label("GlassMC",22,TRUE));
    gtk_box_append(GTK_BOX(box),label("版本 1.5.0",10,FALSE));
    gtk_box_append(GTK_BOX(box),label("macOS 原生液态玻璃 Minecraft 启动器",10,FALSE));
    gtk_box_append(GTK_BOX(box),label("共享 Rust 核心 · SwiftUI / AppKit / WinUI 3 / GTK4",9,FALSE));
    gtk_box_append(GTK_BOX(a->page_host),box);
}

static void build_versions(App *a) {
    JsonArray *arr = a->boot ? json_object_get_array_member(a->boot, "installed") : NULL;
    if (!arr || json_array_get_length(arr) == 0) {
        gtk_box_append(GTK_BOX(a->page_host), card(label("还没有安装任何版本。", 12, FALSE)));
        return;
    }
    for (guint i = 0; i < json_array_get_length(arr); i++) {
        JsonObject *v = json_array_get_object_element(arr, i);
        GtkWidget *row = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 10);
        GtkWidget *info = gtk_box_new(GTK_ORIENTATION_VERTICAL, 2);
        gtk_box_append(GTK_BOX(info), label(jstr(v, "id"), 13, TRUE));
        char *line = g_strdup_printf("%s · %d 模组 · %s", jstr(v, "loader"), jint(v, "mods"), jbool(v, "isolated") ? "隔离实例" : "共享目录");
        gtk_box_append(GTK_BOX(info), label(line, 10, FALSE));
        g_free(line);
        gtk_widget_set_hexpand(info, TRUE);
        gtk_box_append(GTK_BOX(row), info);
        GtkWidget *btn = gtk_button_new_with_label(g_strcmp0(jstr(v, "id"), a->selected) == 0 ? "已选择" : "选择");
        g_object_set_data_full(G_OBJECT(btn), "vid", g_strdup(jstr(v, "id")), g_free);
        g_signal_connect(btn, "clicked", G_CALLBACK(on_select_version), a);
        gtk_box_append(GTK_BOX(row), btn);
        gtk_box_append(GTK_BOX(a->page_host), card(row));
    }
}

static void build_accounts(App *a) {
    GtkWidget *addrow = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 8);
    GtkWidget *entry = gtk_entry_new();
    gtk_entry_set_placeholder_text(GTK_ENTRY(entry), "玩家名");
    g_object_set_data(G_OBJECT(entry), "app", a);
    gtk_widget_set_size_request(entry, 200, -1);
    g_object_set_data(G_OBJECT(addrow), "entry", entry);
    GtkWidget *add = gtk_button_new_with_label("添加离线账号");
    g_signal_connect(add, "clicked", G_CALLBACK(on_add_account), a);
    gtk_box_append(GTK_BOX(addrow), entry);
    gtk_box_append(GTK_BOX(addrow), add);
    gtk_box_append(GTK_BOX(a->page_host), card(addrow));

    JsonArray *arr = a->boot ? json_object_get_array_member(a->boot, "accounts") : NULL;
    for (guint i = 0; arr && i < json_array_get_length(arr); i++) {
        JsonObject *acc = json_array_get_object_element(arr, i);
        GtkWidget *row = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 10);
        GtkWidget *info = gtk_box_new(GTK_ORIENTATION_VERTICAL, 2);
        gtk_box_append(GTK_BOX(info), label(jstr(acc, "username"), 13, TRUE));
        gtk_box_append(GTK_BOX(info), label(g_strcmp0(jstr(acc, "type"), "offline") == 0 ? "离线" : jstr(acc, "type"), 10, FALSE));
        gtk_widget_set_hexpand(info, TRUE);
        gtk_box_append(GTK_BOX(row), info);
        GtkWidget *btn = gtk_button_new_with_label("切换");
        g_object_set_data_full(G_OBJECT(btn), "aid", g_strdup(jstr(acc, "id")), g_free);
        g_signal_connect(btn, "clicked", G_CALLBACK(on_switch_account), a);
        gtk_box_append(GTK_BOX(row), btn);
        gtk_box_append(GTK_BOX(a->page_host), card(row));
    }
}

static void build_settings(App *a) {
    JsonObject *b = a->boot;
    GtkWidget *info = gtk_box_new(GTK_ORIENTATION_VERTICAL, 4);
    gtk_box_append(GTK_BOX(info), label("运行环境", 12, TRUE));
    char *line = g_strdup_printf("平台：%s · %s", jstr(b, "platform"), jstr(b, "arch"));
    gtk_box_append(GTK_BOX(info), label(line, 11, FALSE));
    g_free(line);
    line = g_strdup_printf("数据目录：%s", jstr(b, "dataRoot"));
    gtk_box_append(GTK_BOX(info), label(line, 10, FALSE));
    g_free(line);
    gtk_box_append(GTK_BOX(a->page_host), card(info));
}

static char *theme_json_string(App *a) {
    return g_strdup_printf(
        "{\"schema\":1,\"id\":\"%s\",\"name\":\"%s\",\"mode\":\"dark\","
        "\"colors\":{\"accent\":\"%s\",\"accent2\":\"%s\",\"accentHi\":\"%s\","
        "\"shell\":\"%s\",\"sidebar\":\"%s\",\"card\":\"#FFFFFF\",\"input\":\"#FFFFFF\","
        "\"sheet\":\"%s\",\"text\":\"%s\",\"textDim\":\"%s\",\"textDimmer\":\"%s\",\"border\":\"%s\"},"
        "\"alpha\":{\"shell\":%.2f,\"sidebar\":%.2f,\"card\":%.2f,\"glass\":1},"
        "\"radius\":{\"xl\":18,\"lg\":%.0f,\"md\":10,\"sm\":7,\"shell\":14},"
        "\"layout\":{\"sidebarWidth\":%.0f,\"titlebarHeight\":44,\"pagePad\":18,\"cardPad\":14,\"navHeight\":36,\"density\":1},"
        "\"overrides\":[],\"customCss\":\"\"}",
        a->theme_id ? a->theme_id : "liquid-glass", "自定义",
        a->accent, a->accent, a->accent, a->shell, a->sidebar, a->shell,
        a->text, a->text, a->text, a->border,
        a->alpha_shell, a->alpha_sidebar, a->alpha_card, a->radius, a->sidebar_w);
}

static void on_theme_color(GtkColorButton *btn, gpointer data) {
    App *a = data;
    const char *key = g_object_get_data(G_OBJECT(btn), "key");
    GdkRGBA rgba;
    gtk_color_chooser_get_rgba(GTK_COLOR_CHOOSER(btn), &rgba);
    char hex[8];
    g_snprintf(hex, sizeof(hex), "#%02X%02X%02X", (int)(rgba.red * 255), (int)(rgba.green * 255), (int)(rgba.blue * 255));
    if (g_strcmp0(key, "accent") == 0) { g_free(a->accent); a->accent = g_strdup(hex); }
    else if (g_strcmp0(key, "shell") == 0) { g_free(a->shell); a->shell = g_strdup(hex); }
    else if (g_strcmp0(key, "sidebar") == 0) { g_free(a->sidebar); a->sidebar = g_strdup(hex); }
    else if (g_strcmp0(key, "text") == 0) { g_free(a->text); a->text = g_strdup(hex); }
    else if (g_strcmp0(key, "border") == 0) { g_free(a->border); a->border = g_strdup(hex); }
    apply_css(a);
}

static void on_theme_scale(GtkRange *range, gpointer data) {
    App *a = data;
    const char *key = g_object_get_data(G_OBJECT(range), "key");
    double v = gtk_range_get_value(range);
    if (g_strcmp0(key, "alpha_shell") == 0) a->alpha_shell = v;
    else if (g_strcmp0(key, "alpha_sidebar") == 0) a->alpha_sidebar = v;
    else if (g_strcmp0(key, "alpha_card") == 0) a->alpha_card = v;
    else if (g_strcmp0(key, "sidebar_w") == 0) { a->sidebar_w = v; if (a->sidebar_widget) gtk_widget_set_size_request(a->sidebar_widget, (int)v, -1); }
    else if (g_strcmp0(key, "radius") == 0) a->radius = v;
    apply_css(a);
}

static void on_theme_save(GtkButton *btn, gpointer data) {
    App *a = data;
    char *inner = theme_json_string(a);
    char *params = g_strdup_printf("{\"theme\":%s}", inner);
    JsonObject *r = rpc_call(a, "theme_save", params);
    if (r) json_object_unref(r);
    g_free(inner); g_free(params);
    gtk_label_set_text(GTK_LABEL(a->status), "主题已保存到共享 theme.json");
}

static void on_theme_export(GtkButton *btn, gpointer data) {
    App *a = data;
    char *inner = theme_json_string(a);
    if (a->theme_json) {
        GtkTextBuffer *buf = gtk_text_view_get_buffer(GTK_TEXT_VIEW(a->theme_json));
        gtk_text_buffer_set_text(buf, inner, -1);
    }
    g_free(inner);
}

static void on_theme_import(GtkButton *btn, gpointer data) {
    App *a = data;
    if (!a->theme_json) return;
    GtkTextBuffer *buf = gtk_text_view_get_buffer(GTK_TEXT_VIEW(a->theme_json));
    GtkTextIter start, end;
    gtk_text_buffer_get_bounds(buf, &start, &end);
    char *text = gtk_text_buffer_get_text(buf, &start, &end, FALSE);
    JsonParser *p = json_parser_new();
    if (json_parser_load_from_data(p, text, -1, NULL)) {
        JsonNode *root = json_parser_get_root(p);
        if (root && JSON_NODE_HOLDS_OBJECT(root)) {
            JsonObject *t = json_node_get_object(root);
            JsonObject *c = json_object_has_member(t, "colors") ? json_object_get_object_member(t, "colors") : NULL;
            JsonObject *al = json_object_has_member(t, "alpha") ? json_object_get_object_member(t, "alpha") : NULL;
            JsonObject *lay = json_object_has_member(t, "layout") ? json_object_get_object_member(t, "layout") : NULL;
            const char *v;
            if (c) {
                if (*(v = jstr(c, "accent"))) { g_free(a->accent); a->accent = g_strdup(v); }
                if (*(v = jstr(c, "shell"))) { g_free(a->shell); a->shell = g_strdup(v); }
                if (*(v = jstr(c, "sidebar"))) { g_free(a->sidebar); a->sidebar = g_strdup(v); }
                if (*(v = jstr(c, "text"))) { g_free(a->text); a->text = g_strdup(v); }
                if (*(v = jstr(c, "border"))) { g_free(a->border); a->border = g_strdup(v); }
            }
            if (al && json_object_has_member(al, "shell")) a->alpha_shell = json_object_get_double_member(al, "shell");
            if (al && json_object_has_member(al, "sidebar")) a->alpha_sidebar = json_object_get_double_member(al, "sidebar");
            if (lay && json_object_has_member(lay, "sidebarWidth")) a->sidebar_w = json_object_get_double_member(lay, "sidebarWidth");
            apply_css(a);
        }
    }
    g_object_unref(p);
    g_free(text);
    rebuild(a);
}

static GtkWidget *color_row(const char *label_text, const char *key, const char *hex, App *a) {
    GtkWidget *row = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 8);
    GtkWidget *l = label(label_text, 10, FALSE);
    gtk_widget_set_size_request(l, 90, -1);
    gtk_box_append(GTK_BOX(row), l);
    GdkRGBA rgba;
    gdk_rgba_parse(&rgba, hex);
    GtkWidget *btn = gtk_color_button_new_with_rgba(&rgba);
    g_object_set_data_full(G_OBJECT(btn), "key", g_strdup(key), g_free);
    g_signal_connect(btn, "color-set", G_CALLBACK(on_theme_color), a);
    gtk_box_append(GTK_BOX(row), btn);
    return row;
}

static GtkWidget *scale_row(const char *label_text, const char *key, double min, double max, double value, App *a) {
    GtkWidget *row = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 8);
    GtkWidget *l = label(label_text, 10, FALSE);
    gtk_widget_set_size_request(l, 100, -1);
    gtk_box_append(GTK_BOX(row), l);
    GtkWidget *scale = gtk_scale_new_with_range(GTK_ORIENTATION_HORIZONTAL, min, max, max > 10 ? 1 : 0.01);
    gtk_range_set_value(GTK_RANGE(scale), value);
    gtk_widget_set_size_request(scale, 260, -1);
    g_object_set_data_full(G_OBJECT(scale), "key", g_strdup(key), g_free);
    g_signal_connect(scale, "value-changed", G_CALLBACK(on_theme_scale), a);
    gtk_box_append(GTK_BOX(row), scale);
    return row;
}

static void build_theme(App *a) {
    GtkWidget *box = gtk_box_new(GTK_ORIENTATION_VERTICAL, 8);
    gtk_box_append(GTK_BOX(box), label("原生端使用令牌 + 完整 JSON；元素点选/CSS 仅存在于 WebView 版。", 10, FALSE));
    GtkWidget *presets = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 8);
    const char *presets_data[][3] = {
        {"liquid-glass", "液态玻璃", "#5F9FD6"}, {"paper", "纸白", "#2F6FED"},
        {"midnight", "午夜", "#38BDF8"}, {"neon", "霓虹", "#F472B6"},
        {"forest", "森林", "#4ADE80"}, {"contrast", "高对比", "#FFD400"}
    };
    for (int i = 0; i < 6; i++) {
        GtkWidget *b = gtk_button_new_with_label(presets_data[i][1]);
        g_object_set_data_full(G_OBJECT(b), "tid", g_strdup(presets_data[i][0]), g_free);
        g_object_set_data_full(G_OBJECT(b), "tname", g_strdup(presets_data[i][1]), g_free);
        g_signal_connect(b, "clicked", G_CALLBACK(on_theme), a);
        gtk_box_append(GTK_BOX(presets), b);
    }
    gtk_box_append(GTK_BOX(box), card(presets));
    GtkWidget *colors = gtk_box_new(GTK_ORIENTATION_VERTICAL, 4);
    gtk_box_append(GTK_BOX(colors), label("颜色", 11, TRUE));
    gtk_box_append(GTK_BOX(colors), color_row("主强调色", "accent", a->accent, a));
    gtk_box_append(GTK_BOX(colors), color_row("窗口底色", "shell", a->shell, a));
    gtk_box_append(GTK_BOX(colors), color_row("侧栏底色", "sidebar", a->sidebar, a));
    gtk_box_append(GTK_BOX(colors), color_row("主文字", "text", a->text, a));
    gtk_box_append(GTK_BOX(colors), color_row("描边", "border", a->border, a));
    gtk_box_append(GTK_BOX(box), card(colors));
    GtkWidget *sliders = gtk_box_new(GTK_ORIENTATION_VERTICAL, 4);
    gtk_box_append(GTK_BOX(sliders), label("透明度与尺寸", 11, TRUE));
    gtk_box_append(GTK_BOX(sliders), scale_row("窗口不透明度", "alpha_shell", 0, 1, a->alpha_shell, a));
    gtk_box_append(GTK_BOX(sliders), scale_row("侧栏不透明度", "alpha_sidebar", 0, 1, a->alpha_sidebar, a));
    gtk_box_append(GTK_BOX(sliders), scale_row("卡片不透明度", "alpha_card", 0, 0.5, a->alpha_card, a));
    gtk_box_append(GTK_BOX(sliders), scale_row("侧栏宽度", "sidebar_w", 56, 360, a->sidebar_w, a));
    gtk_box_append(GTK_BOX(sliders), scale_row("大圆角", "radius", 0, 40, a->radius, a));
    gtk_box_append(GTK_BOX(box), card(sliders));
    GtkWidget *io = gtk_box_new(GTK_ORIENTATION_VERTICAL, 6);
    GtkWidget *actions = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 8);
    GtkWidget *save = gtk_button_new_with_label("保存主题");
    GtkWidget *ex = gtk_button_new_with_label("导出 JSON");
    GtkWidget *im = gtk_button_new_with_label("导入 JSON");
    g_signal_connect(save, "clicked", G_CALLBACK(on_theme_save), a);
    g_signal_connect(ex, "clicked", G_CALLBACK(on_theme_export), a);
    g_signal_connect(im, "clicked", G_CALLBACK(on_theme_import), a);
    gtk_box_append(GTK_BOX(actions), save); gtk_box_append(GTK_BOX(actions), ex); gtk_box_append(GTK_BOX(actions), im);
    gtk_box_append(GTK_BOX(io), actions);
    a->theme_json = gtk_text_view_new();
    gtk_text_view_set_monospace(GTK_TEXT_VIEW(a->theme_json), TRUE);
    GtkWidget *scroll = gtk_scrolled_window_new();
    gtk_scrolled_window_set_child(GTK_SCROLLED_WINDOW(scroll), a->theme_json);
    gtk_widget_set_size_request(scroll, -1, 160);
    gtk_box_append(GTK_BOX(io), scroll);
    gtk_box_append(GTK_BOX(box), card(io));
    gtk_box_append(GTK_BOX(a->page_host), box);
}

static void rebuild(App *a) {
    if (!a->boot) return;
    clear_box(a->page_host);
    const char *page = g_object_get_data(G_OBJECT(a->page_host), "page");
    if (!page) page = "home";
    if (g_strcmp0(page, "versions") == 0) build_versions(a);
    else if (g_strcmp0(page, "install") == 0) build_install(a);
    else if (g_strcmp0(page, "mods") == 0) build_mods(a);
    else if (g_strcmp0(page, "saves") == 0) build_saves(a);
    else if (g_strcmp0(page, "packs") == 0) build_packs(a);
    else if (g_strcmp0(page, "online") == 0) build_online(a);
    else if (g_strcmp0(page, "servers") == 0) build_servers(a);
    else if (g_strcmp0(page, "diagnostics") == 0) build_diagnostics(a);
    else if (g_strcmp0(page, "frp") == 0) build_frp(a);
    else if (g_strcmp0(page, "tune") == 0) build_tune(a);
    else if (g_strcmp0(page, "community") == 0) build_community(a);
    else if (g_strcmp0(page, "update") == 0) build_update(a);
    else if (g_strcmp0(page, "tasks") == 0) build_tasks(a);
    else if (g_strcmp0(page, "about") == 0) build_about(a);
    else if (g_strcmp0(page, "accounts") == 0) build_accounts(a);
    else if (g_strcmp0(page, "settings") == 0) build_settings(a);
    else if (g_strcmp0(page, "theme") == 0) build_theme(a);
    else build_home(a);

    JsonObject *acc = a->boot ? json_object_get_object_member(a->boot, "activeAccount") : NULL;
    gtk_label_set_text(GTK_LABEL(a->account_name), acc ? jstr(acc, "username") : "—");
    gtk_label_set_text(GTK_LABEL(a->account_type), acc ? (g_strcmp0(jstr(acc, "type"), "offline") == 0 ? "离线账号" : jstr(acc, "type")) : "—");
}

static void on_nav(GtkButton *b, gpointer data) {
    App *a = data;
    const char *page = g_object_get_data(G_OBJECT(b), "page");
    g_object_set_data_full(G_OBJECT(a->page_host), "page", g_strdup(page), g_free);
    gtk_label_set_text(GTK_LABEL(a->title), page);
    rebuild(a);
}

static void on_launch(GtkButton *b, gpointer data) {
    App *a = data;
    if (!a->selected) return;
    char *params = g_strdup_printf("{\"versionId\":\"%s\"}", a->selected);
    JsonObject *r = rpc_call(a, "launch", params);
    g_free(params);
    if (r) {
        char *msg = g_strdup_printf("已启动 %s（PID %d）", a->selected, jint(r, "pid"));
        gtk_label_set_text(GTK_LABEL(a->status), msg);
        g_free(msg);
        json_object_unref(r);
    } else {
        gtk_label_set_text(GTK_LABEL(a->status), "启动失败，请查看日志");
    }
}

static void on_select_version(GtkButton *b, gpointer data) {
    App *a = data;
    char *id = g_object_get_data(G_OBJECT(b), "vid");
    if (!id) return;
    g_free(a->selected); a->selected = g_strdup(id);
    char *params = g_strdup_printf("{\"patch\":{\"lastVersion\":\"%s\"}}", id);
    JsonObject *r = rpc_call(a, "save_config", params);
    if (r) json_object_unref(r);
    g_free(params);
    rebuild(a);
}

static void on_add_account(GtkButton *b, gpointer data) {
    App *a = data;
    GtkWidget *row = gtk_widget_get_parent(GTK_WIDGET(b));
    GtkWidget *entry = g_object_get_data(G_OBJECT(row), "entry");
    const char *name = entry ? gtk_editable_get_text(GTK_EDITABLE(entry)) : "";
    if (!name || !*name) return;
    char *params = g_strdup_printf("{\"name\":\"%s\"}", name);
    JsonObject *r = rpc_call(a, "add_offline_account", params);
    g_free(params);
    if (r) json_object_unref(r);
    refresh_boot(a);
    rebuild(a);
}

static void on_switch_account(GtkButton *b, gpointer data) {
    App *a = data;
    char *id = g_object_get_data(G_OBJECT(b), "aid");
    if (!id) return;
    char *params = g_strdup_printf("{\"id\":\"%s\"}", id);
    JsonObject *r = rpc_call(a, "set_active_account", params);
    if (r) json_object_unref(r);
    g_free(params);
    refresh_boot(a);
    rebuild(a);
}

static void on_theme(GtkButton *b, gpointer data) {
    App *a = data;
    const char *id = g_object_get_data(G_OBJECT(b), "tid");
    const char *name = g_object_get_data(G_OBJECT(b), "tname");
    if (!id) return;
    g_free(a->theme_id); a->theme_id = g_strdup(id);
    const char *accent = "#5F9FD6", *shell = "#080E18", *sidebar = "#040910", *text = "#EDF4FD", *border = "#88B4DC";
    if (g_strcmp0(id, "paper") == 0) { accent = "#2F6FED"; shell = "#F7FAFE"; sidebar = "#FFFFFF"; text = "#222222"; border = "#333333"; }
    else if (g_strcmp0(id, "midnight") == 0) { accent = "#38BDF8"; shell = "#05070B"; sidebar = "#03050A"; text = "#E5EEF9"; border = "#2F4A63"; }
    else if (g_strcmp0(id, "neon") == 0) { accent = "#F472B6"; shell = "#0B0714"; sidebar = "#080410"; text = "#F5E9FF"; border = "#8B5CF6"; }
    else if (g_strcmp0(id, "forest") == 0) { accent = "#4ADE80"; shell = "#07110C"; sidebar = "#040C08"; text = "#E8F5EC"; border = "#3F6B52"; }
    else if (g_strcmp0(id, "contrast") == 0) { accent = "#FFD400"; shell = "#121212"; sidebar = "#121212"; text = "#FFFFFF"; border = "#FFFFFF"; }
    g_free(a->accent); a->accent = g_strdup(accent);
    g_free(a->shell); a->shell = g_strdup(shell);
    g_free(a->sidebar); a->sidebar = g_strdup(sidebar);
    g_free(a->text); a->text = g_strdup(text);
    g_free(a->border); a->border = g_strdup(border);
    a->alpha_shell = g_strcmp0(id, "paper") == 0 ? .88 : .90;
    a->alpha_sidebar = g_strcmp0(id, "paper") == 0 ? .55 : .70;
    a->alpha_card = g_strcmp0(id, "paper") == 0 ? .70 : .07;
    a->radius = g_strcmp0(id, "contrast") == 0 ? 4 : 14;
    char *inner = theme_json_string(a);
    char *params = g_strdup_printf("{\"theme\":%s}", inner);
    JsonObject *r = rpc_call(a, "theme_save", params);
    if (r) json_object_unref(r);
    g_free(inner); g_free(params);
    apply_css(a);
    char *msg = g_strdup_printf("已套用主题 %s", name);
    gtk_label_set_text(GTK_LABEL(a->status), msg);
    g_free(msg);
    rebuild(a);
}

static void build_sidebar(App *a, GtkWidget *root) {
    GtkWidget *side = gtk_box_new(GTK_ORIENTATION_VERTICAL, 4);
    a->sidebar_widget = side;
    gtk_widget_set_size_request(side, (int)a->sidebar_w, -1);
    gtk_widget_add_css_class(side, "sidebar");
    GtkWidget *brand = label("GlassMC\nNative · GTK4", 14, TRUE);
    gtk_widget_set_margin_top(brand, 14);
    gtk_widget_set_margin_start(brand, 12);
    gtk_box_append(GTK_BOX(side), brand);
    const char *items[][2] = {{"首页", "home"}, {"版本", "versions"}, {"安装", "install"}, {"模组", "mods"}, {"存档", "saves"}, {"整合包", "packs"}, {"联机", "online"}, {"服务器", "servers"}, {"诊断", "diagnostics"}, {"穿透", "frp"}, {"调优", "tune"}, {"社区", "community"}, {"更新", "update"}, {"任务", "tasks"}, {"关于", "about"}, {"账号", "accounts"}, {"设置", "settings"}, {"外观", "theme"}};
    for (int i = 0; i < 18; i++) {
        GtkWidget *b = gtk_button_new_with_label(items[i][0]);
        gtk_widget_set_halign(b, GTK_ALIGN_FILL);
        gtk_widget_add_css_class(b, "nav");
        g_object_set_data_full(G_OBJECT(b), "page", g_strdup(items[i][1]), g_free);
        g_signal_connect(b, "clicked", G_CALLBACK(on_nav), a);
        gtk_box_append(GTK_BOX(side), b);
    }
    GtkWidget *spacer = gtk_box_new(GTK_ORIENTATION_VERTICAL, 0);
    gtk_widget_set_vexpand(spacer, TRUE);
    gtk_box_append(GTK_BOX(side), spacer);
    GtkWidget *acct = gtk_box_new(GTK_ORIENTATION_VERTICAL, 2);
    gtk_widget_add_css_class(acct, "card");
    gtk_widget_set_margin_start(acct, 10); gtk_widget_set_margin_end(acct, 10); gtk_widget_set_margin_bottom(acct, 12);
    a->account_name = label("—", 12, TRUE);
    a->account_type = label("—", 10, FALSE);
    gtk_box_append(GTK_BOX(acct), a->account_name);
    gtk_box_append(GTK_BOX(acct), a->account_type);
    gtk_box_append(GTK_BOX(side), acct);
    gtk_box_append(GTK_BOX(root), side);
}

static void activate(GtkApplication *app, gpointer data) {
    App *a = data;
    a->window = gtk_application_window_new(app);
    gtk_window_set_title(GTK_WINDOW(a->window), "GlassMC · GTK4");
    gtk_window_set_default_size(GTK_WINDOW(a->window), 1180, 780);
    GtkWidget *root = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 0);
    gtk_window_set_child(GTK_WINDOW(a->window), root);
    build_sidebar(a, root);

    GtkWidget *content = gtk_box_new(GTK_ORIENTATION_VERTICAL, 10);
    gtk_widget_set_hexpand(content, TRUE);
    gtk_widget_set_margin_start(content, 22); gtk_widget_set_margin_end(content, 22);
    gtk_widget_set_margin_top(content, 18);
    a->title = label("首页", 21, TRUE);
    a->status = label("正在连接核心…", 11, FALSE);
    gtk_box_append(GTK_BOX(content), a->title);
    gtk_box_append(GTK_BOX(content), a->status);
    a->page_host = gtk_box_new(GTK_ORIENTATION_VERTICAL, 14);
    GtkWidget *scroll = gtk_scrolled_window_new();
    gtk_scrolled_window_set_child(GTK_SCROLLED_WINDOW(scroll), a->page_host);
    gtk_widget_set_vexpand(scroll, TRUE);
    gtk_box_append(GTK_BOX(content), scroll);
    gtk_box_append(GTK_BOX(root), content);

    GtkCssProvider *provider = gtk_css_provider_new();
    a->css_provider = provider;
    apply_css(a);
    gtk_style_context_add_provider_for_display(gdk_display_get_default(), GTK_STYLE_PROVIDER(provider), GTK_STYLE_PROVIDER_PRIORITY_APPLICATION);
    g_object_unref(provider);


    g_object_set_data(G_OBJECT(a->page_host), "page", "home");
    refresh_boot(a);
    if (!a->boot) gtk_label_set_text(GTK_LABEL(a->status), "核心连接失败");
    else {
        JsonObject *cfg = json_object_get_object_member(a->boot, "config");
        const char *last = cfg ? jstr(cfg, "lastVersion") : "";
        JsonArray *inst = json_object_get_array_member(a->boot, "installed");
        if (last && *last) a->selected = g_strdup(last);
        else if (inst && json_array_get_length(inst) > 0) a->selected = g_strdup(jstr(json_array_get_object_element(inst, 0), "id"));
        gtk_label_set_text(GTK_LABEL(a->status), "核心已连接");
        rebuild(a);
    }
    gtk_window_present(GTK_WINDOW(a->window));
}

int main(int argc, char **argv) {
    App a = {0};
    g_mutex_init(&a.lock);
    if (!rpc_start(&a)) return 1;
    GtkApplication *app = gtk_application_new("com.glassmc.launcher.gtk", G_APPLICATION_DEFAULT_FLAGS);
    a.app = app;
    g_signal_connect(app, "activate", G_CALLBACK(activate), &a);
    int status = g_application_run(G_APPLICATION(app), argc, argv);
    g_object_unref(app);
    return status;
}
