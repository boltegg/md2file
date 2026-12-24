#include <gtk/gtk.h>
#include <webkit2/webkit2.h>
#include <jsc/jsc.h>
#include <json-glib/json-glib.h>

#include <glib/gstdio.h>
#include <limits.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

typedef struct {
    GtkWidget *window;
    WebKitWebView *web_view;
    gchar *staging_root;
    gchar *initial_file;
} AppState;

static void send_to_js(AppState *state, const gchar *event_name, JsonObject *obj) {
    JsonNode *root = json_node_new(JSON_NODE_OBJECT);
    json_node_set_object(root, obj);

    JsonGenerator *gen = json_generator_new();
    json_generator_set_root(gen, root);
    gchar *json_str = json_generator_to_data(gen, NULL);

    gchar *js = g_strdup_printf(
        "window.onNativeEvent && window.onNativeEvent(\"%s\", %s);",
        event_name,
        json_str
    );
    webkit_web_view_evaluate_javascript(
        state->web_view, js, -1, NULL, NULL, NULL, NULL, NULL
    );

    g_free(js);
    g_free(json_str);
    g_object_unref(gen);
    json_node_free(root);
}

static gchar *sanitize_filename(const gchar *raw) {
    gchar *tmp = g_strdup(raw ? raw : "");
    g_strstrip(tmp);
    if (tmp[0] == '\0') {
        g_free(tmp);
        return g_strdup("document.md");
    }

    for (gchar *p = tmp; *p; p++) {
        if (*p == '/' || *p == '\\' || *p == ':' || *p == '*' ||
            *p == '?' || *p == '"' || *p == '<' || *p == '>' ||
            *p == '|' || *p == '\n' || *p == '\r' || *p == '\t') {
            *p = '-';
        }
    }

    // Trim leading/trailing dots and spaces
    gchar *start = tmp;
    while (*start == '.' || *start == ' ') start++;
    gchar *clean = g_strdup(start);
    g_free(tmp);
    gsize len = strlen(clean);
    while (len > 0 && (clean[len - 1] == '.' || clean[len - 1] == ' ')) {
        clean[--len] = '\0';
    }

    if (clean[0] == '\0') {
        g_free(clean);
        return g_strdup("document.md");
    }

    gchar *lower = g_ascii_strdown(clean, -1);
    gboolean has_ext = g_str_has_suffix(lower, ".md") || g_str_has_suffix(lower, ".markdown");
    g_free(lower);

    if (!has_ext) {
        gchar *with_ext = g_strconcat(clean, ".md", NULL);
        g_free(clean);
        return with_ext;
    }
    return clean;
}

static void clipboard_get_file_cb(GtkClipboard *clipboard,
                                  GtkSelectionData *selection_data,
                                  guint info,
                                  gpointer user_data) {
    (void)clipboard;
    const gchar *uri = (const gchar *)user_data;
    if (info == 0) {
        // x-special/gnome-copied-files (Nautilus, Nemo, Thunar, Telegram, Slack, Chrome)
        gchar *payload = g_strdup_printf("copy\n%s", uri);
        gtk_selection_data_set(
            selection_data,
            gdk_atom_intern("x-special/gnome-copied-files", FALSE),
            8,
            (const guchar *)payload,
            (gint)strlen(payload)
        );
        g_free(payload);
    } else if (info == 1) {
        // text/uri-list (KDE Dolphin, freedesktop standard, browsers, Electron apps)
        gchar *payload = g_strdup_printf("%s\r\n", uri);
        gtk_selection_data_set(
            selection_data,
            gdk_atom_intern("text/uri-list", FALSE),
            8,
            (const guchar *)payload,
            (gint)strlen(payload)
        );
        g_free(payload);
    }
}

static void clipboard_clear_file_cb(GtkClipboard *clipboard, gpointer user_data) {
    (void)clipboard;
    g_free(user_data);
}

static void prune_old_copies(const gchar *staging_root, gint keep_last) {
    GDir *dir = g_dir_open(staging_root, 0, NULL);
    if (!dir) return;

    GList *entries = NULL;
    const gchar *name;
    while ((name = g_dir_read_name(dir)) != NULL) {
        entries = g_list_prepend(entries, g_strdup(name));
    }
    g_dir_close(dir);

    gint count = g_list_length(entries);
    if (count > keep_last) {
        entries = g_list_sort(entries, (GCompareFunc)g_strcmp0);
        gint to_remove = count - keep_last;
        for (GList *l = entries; l != NULL && to_remove > 0; l = l->next, to_remove--) {
            gchar *subdir = g_build_filename(staging_root, (gchar *)l->data, NULL);
            GDir *sub = g_dir_open(subdir, 0, NULL);
            if (sub) {
                const gchar *f;
                while ((f = g_dir_read_name(sub)) != NULL) {
                    gchar *fp = g_build_filename(subdir, f, NULL);
                    g_unlink(fp);
                    g_free(fp);
                }
                g_dir_close(sub);
            }
            g_rmdir(subdir);
            g_free(subdir);
        }
    }
    g_list_free_full(entries, g_free);
}

static void handle_copy_as_file(AppState *state, const gchar *content, const gchar *raw_filename) {
    gchar *filename = sanitize_filename(raw_filename);
    g_mkdir_with_parents(state->staging_root, 0700);

    // Timestamp-prefixed subdir so lexical sort prunes oldest first
    gchar *batch_name = g_strdup_printf("%" G_GINT64_FORMAT "_%04x",
                                        g_get_real_time(),
                                        (guint)(g_random_int() & 0xffff));
    gchar *batch_dir = g_build_filename(state->staging_root, batch_name, NULL);
    g_mkdir_with_parents(batch_dir, 0700);

    gchar *filepath = g_build_filename(batch_dir, filename, NULL);
    GError *err = NULL;

    JsonObject *res = json_object_new();
    if (!g_file_set_contents(filepath, content ? content : "", -1, &err)) {
        json_object_set_boolean_member(res, "ok", FALSE);
        json_object_set_string_member(res, "error", err ? err->message : "Write error");
        if (err) g_error_free(err);
        send_to_js(state, "copyAsFileResult", res);
        json_object_unref(res);
    } else {
        gchar *uri = g_filename_to_uri(filepath, NULL, NULL);
        if (uri) {
            GtkTargetEntry targets[2] = {
                { (gchar *)"x-special/gnome-copied-files", 0, 0 },
                { (gchar *)"text/uri-list", 0, 1 }
            };
            GtkClipboard *cb = gtk_clipboard_get(GDK_SELECTION_CLIPBOARD);
            gtk_clipboard_set_with_data(cb, targets, 2, clipboard_get_file_cb, clipboard_clear_file_cb, uri);
            gtk_clipboard_set_can_store(cb, targets, 2);
            gtk_clipboard_store(cb);

            json_object_set_boolean_member(res, "ok", TRUE);
            json_object_set_string_member(res, "filename", filename);
            json_object_set_string_member(res, "path", filepath);
        } else {
            json_object_set_boolean_member(res, "ok", FALSE);
            json_object_set_string_member(res, "error", "Failed to build file URI");
        }
        send_to_js(state, "copyAsFileResult", res);
        json_object_unref(res);
        prune_old_copies(state->staging_root, 20);
    }

    g_free(filepath);
    g_free(batch_dir);
    g_free(batch_name);
    g_free(filename);
}

static void handle_save_file(AppState *state, const gchar *content, const gchar *raw_filename) {
    GtkWidget *dialog = gtk_file_chooser_dialog_new(
        "Зберегти Markdown файл",
        GTK_WINDOW(state->window),
        GTK_FILE_CHOOSER_ACTION_SAVE,
        "Скасувати", GTK_RESPONSE_CANCEL,
        "Зберегти", GTK_RESPONSE_ACCEPT,
        NULL
    );
    gtk_file_chooser_set_do_overwrite_confirmation(GTK_FILE_CHOOSER(dialog), TRUE);

    gchar *filename = sanitize_filename(raw_filename);
    gtk_file_chooser_set_current_name(GTK_FILE_CHOOSER(dialog), filename);
    g_free(filename);

    if (gtk_dialog_run(GTK_DIALOG(dialog)) == GTK_RESPONSE_ACCEPT) {
        gchar *path = gtk_file_chooser_get_filename(GTK_FILE_CHOOSER(dialog));
        GError *err = NULL;
        JsonObject *res = json_object_new();
        if (g_file_set_contents(path, content ? content : "", -1, &err)) {
            gchar *base = g_path_get_basename(path);
            json_object_set_boolean_member(res, "ok", TRUE);
            json_object_set_string_member(res, "filename", base);
            g_free(base);
        } else {
            json_object_set_boolean_member(res, "ok", FALSE);
            json_object_set_string_member(res, "error", err ? err->message : "Save error");
            if (err) g_error_free(err);
        }
        send_to_js(state, "saveFileResult", res);
        json_object_unref(res);
        g_free(path);
    }
    gtk_widget_destroy(dialog);
}

static void open_file_into_editor(AppState *state, const gchar *path) {
    gchar *content = NULL;
    if (g_file_get_contents(path, &content, NULL, NULL)) {
        gchar *base = g_path_get_basename(path);
        JsonObject *obj = json_object_new();
        json_object_set_string_member(obj, "filename", base);
        json_object_set_string_member(obj, "content", content);
        send_to_js(state, "loadFile", obj);
        json_object_unref(obj);
        g_free(base);
        g_free(content);
    }
}

static void handle_open_file(AppState *state) {
    GtkWidget *dialog = gtk_file_chooser_dialog_new(
        "Відкрити Markdown файл",
        GTK_WINDOW(state->window),
        GTK_FILE_CHOOSER_ACTION_OPEN,
        "Скасувати", GTK_RESPONSE_CANCEL,
        "Відкрити", GTK_RESPONSE_ACCEPT,
        NULL
    );

    GtkFileFilter *filter = gtk_file_filter_new();
    gtk_file_filter_set_name(filter, "Markdown (*.md, *.markdown, *.txt)");
    gtk_file_filter_add_pattern(filter, "*.md");
    gtk_file_filter_add_pattern(filter, "*.markdown");
    gtk_file_filter_add_pattern(filter, "*.txt");
    gtk_file_chooser_add_filter(GTK_FILE_CHOOSER(dialog), filter);

    GtkFileFilter *all = gtk_file_filter_new();
    gtk_file_filter_set_name(all, "Усі файли");
    gtk_file_filter_add_pattern(all, "*");
    gtk_file_chooser_add_filter(GTK_FILE_CHOOSER(dialog), all);

    if (gtk_dialog_run(GTK_DIALOG(dialog)) == GTK_RESPONSE_ACCEPT) {
        gchar *path = gtk_file_chooser_get_filename(GTK_FILE_CHOOSER(dialog));
        open_file_into_editor(state, path);
        g_free(path);
    }
    gtk_widget_destroy(dialog);
}

static void handle_paste(AppState *state, gboolean plain_only) {
    GtkClipboard *cb = gtk_clipboard_get(GDK_SELECTION_CLIPBOARD);
    gchar *text = gtk_clipboard_wait_for_text(cb);
    gchar *html = NULL;

    if (!plain_only) {
        GtkSelectionData *sel = gtk_clipboard_wait_for_contents(cb, gdk_atom_intern("text/html", FALSE));
        if (sel) {
            gint len = gtk_selection_data_get_length(sel);
            const guchar *data = gtk_selection_data_get_data(sel);
            if (len > 0 && data) {
                html = g_strndup((const gchar *)data, (gsize)len);
            }
            gtk_selection_data_free(sel);
        }
    }

    JsonObject *obj = json_object_new();
    json_object_set_string_member(obj, "text", text ? text : "");
    json_object_set_string_member(obj, "html", html ? html : "");
    if (plain_only) {
        json_object_set_boolean_member(obj, "plainOnly", TRUE);
        send_to_js(state, "nativePaste", obj);
    } else {
        send_to_js(state, "pastedText", obj);
    }
    json_object_unref(obj);
    g_free(text);
    g_free(html);
}

static void on_script_message(WebKitUserContentManager *manager,
                              WebKitJavascriptResult *js_result,
                              gpointer user_data) {
    (void)manager;
    AppState *state = (AppState *)user_data;

    JSCValue *val = webkit_javascript_result_get_js_value(js_result);
    if (!val) return;

    gchar *json_str = jsc_value_to_json(val, 0);
    if (!json_str) return;

    JsonParser *parser = json_parser_new();
    if (json_parser_load_from_data(parser, json_str, -1, NULL)) {
        JsonNode *root = json_parser_get_root(parser);
        if (root && JSON_NODE_HOLDS_OBJECT(root)) {
            JsonObject *obj = json_node_get_object(root);
            const gchar *action = json_object_has_member(obj, "action")
                ? json_object_get_string_member(obj, "action") : "";

            if (g_strcmp0(action, "copyAsFile") == 0) {
                const gchar *content = json_object_has_member(obj, "content")
                    ? json_object_get_string_member(obj, "content") : "";
                const gchar *filename = json_object_has_member(obj, "filename")
                    ? json_object_get_string_member(obj, "filename") : "document.md";
                handle_copy_as_file(state, content, filename);
            } else if (g_strcmp0(action, "saveFile") == 0) {
                const gchar *content = json_object_has_member(obj, "content")
                    ? json_object_get_string_member(obj, "content") : "";
                const gchar *filename = json_object_has_member(obj, "filename")
                    ? json_object_get_string_member(obj, "filename") : "document.md";
                handle_save_file(state, content, filename);
            } else if (g_strcmp0(action, "openFile") == 0) {
                handle_open_file(state);
            } else if (g_strcmp0(action, "pasteText") == 0) {
                handle_paste(state, FALSE);
            } else if (g_strcmp0(action, "pastePlain") == 0) {
                handle_paste(state, TRUE);
            } else if (g_strcmp0(action, "copyText") == 0) {
                const gchar *content = json_object_has_member(obj, "content")
                    ? json_object_get_string_member(obj, "content") : "";
                GtkClipboard *cb = gtk_clipboard_get(GDK_SELECTION_CLIPBOARD);
                gtk_clipboard_set_text(cb, content, -1);
                JsonObject *res = json_object_new();
                json_object_set_boolean_member(res, "ok", TRUE);
                send_to_js(state, "copyTextResult", res);
                json_object_unref(res);
            }
        }
    }

    g_object_unref(parser);
    g_free(json_str);
}

static gboolean on_decide_policy(WebKitWebView *web_view,
                                 WebKitPolicyDecision *decision,
                                 WebKitPolicyDecisionType type,
                                 gpointer user_data) {
    (void)web_view;
    AppState *state = (AppState *)user_data;

    if (type == WEBKIT_POLICY_DECISION_TYPE_NAVIGATION_ACTION) {
        WebKitNavigationPolicyDecision *nav_dec = WEBKIT_NAVIGATION_POLICY_DECISION(decision);
        WebKitNavigationAction *action = webkit_navigation_policy_decision_get_navigation_action(nav_dec);
        if (webkit_navigation_action_get_navigation_type(action) == WEBKIT_NAVIGATION_TYPE_LINK_CLICKED) {
            WebKitURIRequest *req = webkit_navigation_action_get_request(action);
            const gchar *uri = webkit_uri_request_get_uri(req);
            if (uri && (g_str_has_prefix(uri, "http://") ||
                        g_str_has_prefix(uri, "https://") ||
                        g_str_has_prefix(uri, "mailto:"))) {
                gtk_show_uri_on_window(GTK_WINDOW(state->window), uri, GDK_CURRENT_TIME, NULL);
                webkit_policy_decision_ignore(decision);
                return TRUE;
            }
        }
    }
    return FALSE;
}

static void on_load_changed(WebKitWebView *web_view, WebKitLoadEvent load_event, gpointer user_data) {
    (void)web_view;
    AppState *state = (AppState *)user_data;
    if (load_event == WEBKIT_LOAD_FINISHED && state->initial_file) {
        open_file_into_editor(state, state->initial_file);
        g_clear_pointer(&state->initial_file, g_free);
    }
}

static gchar *find_index_html(void) {
    char exe_buf[PATH_MAX];
    ssize_t len = readlink("/proc/self/exe", exe_buf, sizeof(exe_buf) - 1);
    if (len > 0) {
        exe_buf[len] = '\0';
        gchar *exe_dir = g_path_get_dirname(exe_buf);
        gchar *candidates[] = {
            g_build_filename(exe_dir, "index.html", NULL),
            g_build_filename(exe_dir, "..", "share", "md2file", "index.html", NULL),
            g_build_filename(exe_dir, "..", "..", "src", "index.html", NULL),
            NULL
        };
        g_free(exe_dir);
        for (int i = 0; candidates[i] != NULL; i++) {
            if (g_file_test(candidates[i], G_FILE_TEST_EXISTS)) {
                gchar *found = g_strdup(candidates[i]);
                for (int j = 0; candidates[j] != NULL; j++) g_free(candidates[j]);
                return found;
            }
        }
        for (int j = 0; candidates[j] != NULL; j++) g_free(candidates[j]);
    }
    if (g_file_test("/usr/share/md2file/index.html", G_FILE_TEST_EXISTS)) {
        return g_strdup("/usr/share/md2file/index.html");
    }
    return NULL;
}

int main(int argc, char *argv[]) {
    gtk_init(&argc, &argv);

    AppState state = {0};
    state.staging_root = g_build_filename(g_get_tmp_dir(), "md2file-clipboard", NULL);
    if (argc > 1 && g_file_test(argv[1], G_FILE_TEST_EXISTS)) {
        state.initial_file = g_strdup(argv[1]);
    }

    state.window = gtk_window_new(GTK_WINDOW_TOPLEVEL);
    gtk_window_set_title(GTK_WINDOW(state.window), "MD2File");
    gtk_window_set_default_size(GTK_WINDOW(state.window), 1080, 720);
    gtk_widget_set_size_request(state.window, 680, 460);
    g_signal_connect(state.window, "destroy", G_CALLBACK(gtk_main_quit), NULL);

    WebKitUserContentManager *manager = webkit_user_content_manager_new();
    g_signal_connect(manager, "script-message-received::md2file", G_CALLBACK(on_script_message), &state);
    webkit_user_content_manager_register_script_message_handler(manager, "md2file");

    WebKitWebView *web_view = WEBKIT_WEB_VIEW(webkit_web_view_new_with_user_content_manager(manager));
    state.web_view = web_view;

    WebKitSettings *settings = webkit_web_view_get_settings(web_view);
    webkit_settings_set_enable_javascript(settings, TRUE);
    webkit_settings_set_allow_file_access_from_file_urls(settings, TRUE);

    g_signal_connect(web_view, "decide-policy", G_CALLBACK(on_decide_policy), &state);
    g_signal_connect(web_view, "load-changed", G_CALLBACK(on_load_changed), &state);

    gtk_container_add(GTK_CONTAINER(state.window), GTK_WIDGET(web_view));

    gchar *html_path = find_index_html();
    if (html_path) {
        gchar *uri = g_filename_to_uri(html_path, NULL, NULL);
        webkit_web_view_load_uri(web_view, uri);
        g_free(uri);
        g_free(html_path);
    } else {
        webkit_web_view_load_html(
            web_view,
            "<html><body style='font-family:sans-serif;padding:40px'><h2>Помилка: не знайдено index.html</h2></body></html>",
            NULL
        );
    }

    gtk_widget_show_all(state.window);
    gtk_main();

    g_free(state.staging_root);
    g_free(state.initial_file);
    return 0;
}
