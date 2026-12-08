#include "my_application.h"

#include <flutter_linux/flutter_linux.h>
#include <gdk/gdkkeysyms.h>
#include <dlfcn.h>
#ifdef GDK_WINDOWING_X11
#include <gdk/gdkx.h>
#endif

#include "flutter/generated_plugin_registrant.h"

void RegisterLinuxContextMenu(FlView* view);

struct _MyApplication {
  GtkApplication parent_instance;
  char **dart_entrypoint_arguments;
  int last_width;
  int last_height;
};

G_DEFINE_TYPE(MyApplication, my_application, GTK_TYPE_APPLICATION)

static gboolean pen_back_key_cb(GtkWidget *, GdkEventKey *event, gpointer) {
  if (!g_getenv("PILIPLUS_PEN") || event->keyval != GDK_KEY_Back) return FALSE;
  // The desktop delivers XF86Back. PiliPlus already routes Escape through
  // its dialog, PopScope and Navigator back handler.
  if (event->type == GDK_KEY_PRESS) g_message("PILIPLUS_BACK received");
  event->keyval = GDK_KEY_Escape;
  event->hardware_keycode = 9;  // evdev KEY_ESC + XKB offset.
  return FALSE;
}

static gboolean pen_touch_event_cb(GtkWidget*, GdkEvent* event, gpointer data) {
  if (event->type == GDK_TOUCH_CANCEL ||
      (event->type == GDK_FOCUS_CHANGE && !event->focus_change.in)) {
    fl_method_channel_invoke_method(FL_METHOD_CHANNEL(data), "cancel", nullptr,
                                    nullptr, nullptr, nullptr);
  }
  return FALSE;
}

static void watch_pen_touch(GtkWidget* widget, gpointer channel) {
  if (GTK_IS_EVENT_BOX(widget)) {
    g_signal_connect_object(widget, "event", G_CALLBACK(pen_touch_event_cb),
                            G_OBJECT(channel), G_CONNECT_DEFAULT);
  } else if (GTK_IS_CONTAINER(widget)) {
    gtk_container_foreach(GTK_CONTAINER(widget), watch_pen_touch, channel);
  }
}

static void log_gl_renderer(GtkWidget *widget, gpointer) {
  if (GTK_IS_GL_AREA(widget)) {
    gtk_gl_area_make_current(GTK_GL_AREA(widget));
    if (!gtk_gl_area_get_error(GTK_GL_AREA(widget))) {
      auto get_string = reinterpret_cast<const unsigned char *(*)(unsigned)>(
          dlsym(RTLD_DEFAULT, "glGetString"));
      if (get_string) g_message("PILIPLUS_GL renderer=%s version=%s",
          get_string(0x1F01), get_string(0x1F02));
    }
  }
  if (GTK_IS_CONTAINER(widget))
    gtk_container_foreach(GTK_CONTAINER(widget), log_gl_renderer, nullptr);
}

// Called when first Flutter frame received.
static void first_frame_cb(MyApplication *self, FlView *view) {
  (void)self;
  g_message("PILIPLUS_FIRST_FRAME width=%d height=%d",
            gtk_widget_get_allocated_width(GTK_WIDGET(view)),
            gtk_widget_get_allocated_height(GTK_WIDGET(view)));
  log_gl_renderer(GTK_WIDGET(view), nullptr);
  gtk_widget_show(gtk_widget_get_toplevel(GTK_WIDGET(view)));
}

static void size_allocate_cb(GtkWidget *widget, GtkAllocation *allocation,
                             gpointer data) {
  (void)widget;
  MyApplication *self = MY_APPLICATION(data);
  if (self->last_width == allocation->width &&
      self->last_height == allocation->height) return;
  self->last_width = allocation->width;
  self->last_height = allocation->height;
  g_message("PILIPLUS_VIEWPORT width=%d height=%d", allocation->width,
            allocation->height);
}

// Implements GApplication::activate.
static void my_application_activate(GApplication *application) {
  MyApplication *self = MY_APPLICATION(application);

  // A repeated launch is forwarded to this unique application instance.
  GList *windows = gtk_application_get_windows(GTK_APPLICATION(application));
  if (windows != nullptr) {
    GtkWindow *window = GTK_WINDOW(windows->data);
    gtk_widget_show(GTK_WIDGET(window));
    gtk_window_present(window);
    return;
  }

  GtkWindow *window =
      GTK_WINDOW(gtk_application_window_new(GTK_APPLICATION(application)));
  g_signal_connect(window, "key-press-event", G_CALLBACK(pen_back_key_cb), nullptr);
  g_signal_connect(window, "key-release-event", G_CALLBACK(pen_back_key_cb), nullptr);

  // Use a header bar when running in GNOME as this is the common style used
  // by applications and is the setup most users will be using (e.g. Ubuntu
  // desktop).
  // If running on X and not using GNOME then just use a traditional title bar
  // in case the window manager does more exotic layout, e.g. tiling.
  // If running on Wayland assume the header bar will work (may need changing
  // if future cases occur).

  const gboolean use_header_bar = [window]() -> gboolean {
    if (g_getenv("PILIPLUS_PEN")) return FALSE;
    if (g_file_test(g_build_filename(g_get_user_data_dir(),
                                     "com.example.piliplus", "use_ssd", NULL),
                    G_FILE_TEST_EXISTS))
      return FALSE;

#ifdef GDK_WINDOWING_X11
    GdkScreen *screen = gtk_window_get_screen(window);
    if (GDK_IS_X11_SCREEN(screen)) {
      const gchar *wm_name = gdk_x11_screen_get_window_manager_name(screen);
      if (g_strcmp0(wm_name, "GNOME Shell") != 0) {
        return FALSE;
      }
    }
#endif
    return TRUE;
  }();

  if (use_header_bar) {
    GtkHeaderBar *header_bar = GTK_HEADER_BAR(gtk_header_bar_new());
    gtk_widget_show(GTK_WIDGET(header_bar));
    gtk_header_bar_set_title(header_bar, "piliplus");
    gtk_header_bar_set_show_close_button(header_bar, TRUE);
    gtk_window_set_titlebar(window, GTK_WIDGET(header_bar));
  } else {
    gtk_window_set_title(window, "piliplus");
  }

  if (g_getenv("PILIPLUS_PEN")) {
    // Let the compositor's visible output and rotation determine the size.
    gtk_window_set_decorated(window, FALSE);
    gtk_window_fullscreen(window);
  } else {
    gtk_window_set_default_size(window, 1280, 720);
  }

  g_autoptr(FlDartProject) project = fl_dart_project_new();
  fl_dart_project_set_enable_impeller(project, FALSE);// Disable Impeller on Linux due to current stability issues.

  fl_dart_project_set_dart_entrypoint_arguments(
      project, self->dart_entrypoint_arguments);

  FlView *view = fl_view_new(project);
  if (g_getenv("PILIPLUS_PEN")) {
    g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
    FlMethodChannel* channel = fl_method_channel_new(
        fl_engine_get_binary_messenger(fl_view_get_engine(view)),
        "piliplus/pen_touch", FL_METHOD_CODEC(codec));
    g_object_set_data_full(G_OBJECT(view), "pen-touch-channel", channel, g_object_unref);
    watch_pen_touch(GTK_WIDGET(view), channel);
    g_signal_connect_object(window, "focus-out-event", G_CALLBACK(pen_touch_event_cb),
                            G_OBJECT(channel), G_CONNECT_DEFAULT);
  }
  g_signal_connect(view, "size-allocate", G_CALLBACK(size_allocate_cb), self);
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
  RegisterLinuxContextMenu(view);

  gtk_widget_grab_focus(GTK_WIDGET(view));
}

// Implements GApplication::local_command_line.
static gboolean my_application_local_command_line(GApplication *application,
                                                  gchar ***arguments,
                                                  int *exit_status) {
  MyApplication *self = MY_APPLICATION(application);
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

  return FALSE;
}

// Implements GApplication::startup.
static void my_application_startup(GApplication *application) {
  // MyApplication* self = MY_APPLICATION(object);

  // Perform any actions required at application startup.

  G_APPLICATION_CLASS(my_application_parent_class)->startup(application);
}

// Implements GApplication::shutdown.
static void my_application_shutdown(GApplication *application) {
  // MyApplication* self = MY_APPLICATION(object);

  // Perform any actions required at application shutdown.

  G_APPLICATION_CLASS(my_application_parent_class)->shutdown(application);
}

// Implements GObject::dispose.
static void my_application_dispose(GObject *object) {
  MyApplication *self = MY_APPLICATION(object);
  g_clear_pointer(&self->dart_entrypoint_arguments, g_strfreev);
  G_OBJECT_CLASS(my_application_parent_class)->dispose(object);
}

static void my_application_class_init(MyApplicationClass *klass) {
  G_APPLICATION_CLASS(klass)->activate = my_application_activate;
  G_APPLICATION_CLASS(klass)->local_command_line =
      my_application_local_command_line;
  G_APPLICATION_CLASS(klass)->startup = my_application_startup;
  G_APPLICATION_CLASS(klass)->shutdown = my_application_shutdown;
  G_OBJECT_CLASS(klass)->dispose = my_application_dispose;
}

static void my_application_init(MyApplication *self) {}

MyApplication *my_application_new() {
  // Set the program name to the application ID, which helps various systems
  // like GTK and desktop environments map this running application to its
  // corresponding .desktop file. This ensures better integration by allowing
  // the application to be recognized beyond its binary name.
  g_set_prgname(APPLICATION_ID);

  return MY_APPLICATION(g_object_new(
      my_application_get_type(), "application-id", APPLICATION_ID, "flags",
      static_cast<GApplicationFlags>(G_APPLICATION_HANDLES_COMMAND_LINE |
                                     G_APPLICATION_HANDLES_OPEN),
      nullptr));
}
