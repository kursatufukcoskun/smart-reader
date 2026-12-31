#include "my_application.h"

#include <flutter_linux/flutter_linux.h>

#include "flutter/generated_plugin_registrant.h"
#include <webview_cef/webview_cef_plugin.h>

struct _MyApplication {
  GtkApplication parent_instance;
  FlMethodChannel* drop_channel;
  gboolean drag_inside;
  char** dart_entrypoint_arguments;
};

G_DEFINE_TYPE(MyApplication, my_application, GTK_TYPE_APPLICATION)

// Called when first Flutter frame received.
static void first_frame_cb(MyApplication* self, FlView* view) {
  gtk_widget_show(gtk_widget_get_toplevel(GTK_WIDGET(view)));
}

// Dosya sürükle-bırak: olaylar "smart_reader/file_drop" kanalıyla Dart'a gider
// (lib/ui/shared/file_drop.dart).
static void drop_send(MyApplication* self, const gchar* method, FlValue* args) {
  if (self->drop_channel == nullptr) return;
  fl_method_channel_invoke_method(self->drop_channel, method, args, nullptr,
                                  nullptr, nullptr);
}

static gboolean drag_motion_cb(GtkWidget*, GdkDragContext*, gint, gint, guint,
                               gpointer user_data) {
  MyApplication* self = MY_APPLICATION(user_data);
  if (!self->drag_inside) {
    self->drag_inside = TRUE;
    drop_send(self, "enter", nullptr);
  }
  return FALSE;
}

// GTK bunu bırakmadan hemen önce de gönderir.
static void drag_leave_cb(GtkWidget*, GdkDragContext*, guint,
                          gpointer user_data) {
  MyApplication* self = MY_APPLICATION(user_data);
  self->drag_inside = FALSE;
  drop_send(self, "leave", nullptr);
}

static void drag_data_received_cb(GtkWidget*, GdkDragContext*, gint, gint,
                                  GtkSelectionData* data, guint, guint,
                                  gpointer user_data) {
  g_auto(GStrv) uris = gtk_selection_data_get_uris(data);
  if (uris == nullptr) return;
  g_autoptr(FlValue) list = fl_value_new_list();
  for (gchar** u = uris; *u != nullptr; u++) {
    fl_value_append_take(list, fl_value_new_string(*u));
  }
  drop_send(MY_APPLICATION(user_data), "drop", list);
}

static void setup_file_drop(MyApplication* self, FlView* view) {
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  self->drop_channel = fl_method_channel_new(
      fl_engine_get_binary_messenger(fl_view_get_engine(view)),
      "smart_reader/file_drop", FL_METHOD_CODEC(codec));
  GtkWidget* widget = GTK_WIDGET(view);
  gtk_drag_dest_set(
      widget,
      static_cast<GtkDestDefaults>(GTK_DEST_DEFAULT_MOTION |
                                   GTK_DEST_DEFAULT_DROP),
      nullptr, 0, GDK_ACTION_COPY);
  gtk_drag_dest_add_uri_targets(widget);
  g_signal_connect(widget, "drag-motion", G_CALLBACK(drag_motion_cb), self);
  g_signal_connect(widget, "drag-leave", G_CALLBACK(drag_leave_cb), self);
  g_signal_connect(widget, "drag-data-received",
                   G_CALLBACK(drag_data_received_cb), self);
}

// Implements GApplication::activate.
static void my_application_activate(GApplication* application) {
  MyApplication* self = MY_APPLICATION(application);

  GtkWindow* window =
      GTK_WINDOW(gtk_application_window_new(GTK_APPLICATION(application)));
  gtk_window_set_default_size(window, 1280, 720);

  // If you want to use a header bar, uncomment the following lines.
  // Header bars are commonly used in GNOME based desktop environments and
  // allow additional widgets to be added to the title bar.
  // See https://docs.gtk.org/gtk3/class.HeaderBar.html
  // GtkHeaderBar* header_bar = GTK_HEADER_BAR(gtk_header_bar_new());
  // gtk_widget_show(GTK_WIDGET(header_bar));
  // gtk_header_bar_set_show_close_button(header_bar, TRUE);
  // gtk_window_set_titlebar(window, GTK_WIDGET(header_bar));

  gtk_window_set_title(window, "smart_reader");

  g_autoptr(FlDartProject) project = fl_dart_project_new();
  fl_dart_project_set_dart_entrypoint_arguments(
      project, self->dart_entrypoint_arguments);

  FlView* view = fl_view_new(project);
  // webview_cef 0.6.2'nin CMake betiği (modify_target.sh) bu satırlar yoksa her
  // derlemede tekrar ekliyor; #if 0 içinde bırakarak betiği tatmin edip GTK klavye
  // olaylarının Flutter'dan önce yutulmasını engelliyoruz (EPUB sayfalarında
  // odaklanabilir HTML <input> olmadığı için CEF'te current_focused_browser_ boş
  // kalıyor ve ok tuşları tamamen kayboluyordu). Klavye navigasyonu Flutter tarafında.
#if 0
  g_signal_connect(view, "key_press_event", G_CALLBACK(processKeyEventForCEF), nullptr);
  g_signal_connect(view, "key_release_event", G_CALLBACK(processKeyEventForCEF), nullptr);
#endif
  GdkRGBA background_color;
  // Background defaults to black, override it here if necessary, e.g. #00000000
  // for transparent.
  gdk_rgba_parse(&background_color, "#000000");
  fl_view_set_background_color(view, &background_color);
  gtk_widget_show(GTK_WIDGET(view));
  gtk_container_add(GTK_CONTAINER(window), GTK_WIDGET(view));

  // Show the window when Flutter renders.
  // Requires the view to be realized so we can start rendering.
  g_signal_connect_swapped(view, "first-frame", G_CALLBACK(first_frame_cb),
                           self);
  gtk_widget_realize(GTK_WIDGET(view));

  fl_register_plugins(FL_PLUGIN_REGISTRY(view));
  setup_file_drop(self, view);

  gtk_widget_grab_focus(GTK_WIDGET(view));
}

// Implements GApplication::local_command_line.
static gboolean my_application_local_command_line(GApplication* application,
                                                  gchar*** arguments,
                                                  int* exit_status) {
  MyApplication* self = MY_APPLICATION(application);
  // Strip out the first argument as it is the binary name.
  self->dart_entrypoint_arguments = g_strdupv(*arguments + 1);

  g_autoptr(GError) error = nullptr;
  if (!g_application_register(application, nullptr, &error)) {
    g_warning("Failed to register: %s", error->message);
    *exit_status = 1;
    return TRUE;
  }

  g_application_activate(application);
  *exit_status = 0;

  return TRUE;
}

// Implements GApplication::startup.
static void my_application_startup(GApplication* application) {
  // MyApplication* self = MY_APPLICATION(object);

  // Perform any actions required at application startup.

  G_APPLICATION_CLASS(my_application_parent_class)->startup(application);
}

// Implements GApplication::shutdown.
static void my_application_shutdown(GApplication* application) {
  // MyApplication* self = MY_APPLICATION(object);

  // Perform any actions required at application shutdown.

  G_APPLICATION_CLASS(my_application_parent_class)->shutdown(application);
}

// Implements GObject::dispose.
static void my_application_dispose(GObject* object) {
  MyApplication* self = MY_APPLICATION(object);
  g_clear_pointer(&self->dart_entrypoint_arguments, g_strfreev);
  g_clear_object(&self->drop_channel);
  G_OBJECT_CLASS(my_application_parent_class)->dispose(object);
}

static void my_application_class_init(MyApplicationClass* klass) {
  G_APPLICATION_CLASS(klass)->activate = my_application_activate;
  G_APPLICATION_CLASS(klass)->local_command_line =
      my_application_local_command_line;
  G_APPLICATION_CLASS(klass)->startup = my_application_startup;
  G_APPLICATION_CLASS(klass)->shutdown = my_application_shutdown;
  G_OBJECT_CLASS(klass)->dispose = my_application_dispose;
}

static void my_application_init(MyApplication* self) {}

MyApplication* my_application_new() {
  // Set the program name to the application ID, which helps various systems
  // like GTK and desktop environments map this running application to its
  // corresponding .desktop file. This ensures better integration by allowing
  // the application to be recognized beyond its binary name.
  g_set_prgname(APPLICATION_ID);

  return MY_APPLICATION(g_object_new(my_application_get_type(),
                                     "application-id", APPLICATION_ID, "flags",
                                     G_APPLICATION_NON_UNIQUE, nullptr));
}
