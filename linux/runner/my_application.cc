#include "my_application.h"

#include <cerrno>
#include <clocale>
#include <cstdlib>
#include <cstring>
#include <unistd.h>

#include <flutter_linux/flutter_linux.h>
#include <flutter_linux/fl_method_channel.h>
#include <flutter_linux/fl_standard_method_codec.h>

#ifdef GDK_WINDOWING_X11
#include <gdk/gdkx.h>
#endif

#include "flutter/generated_plugin_registrant.h"

struct _MyApplication {
  GtkApplication parent_instance;

  char** dart_entrypoint_arguments;

  FlEngine* flutter_engine;
  FlMethodChannel* notification_channel;

  gchar* pending_notification_event_id;
  gchar* pending_call_action;
  gboolean flutter_ready;

  // Started for a push or a notification's button, with no app to show
  gboolean headless;
};

G_DEFINE_TYPE(MyApplication, my_application, GTK_TYPE_APPLICATION)

static void my_application_activate(GApplication* application);

static const gchar* CALL_ACTION_ARG = "--call-action=";
static const gchar* NOTIFICATION_EVENT_ARG = "--notification-event=";
static const gchar* SERVICE_ARG = "--gapplication-service";

// A headless run can't show Nexus, so asked to, it restarts as a normal one,
// passing on the call action or notification it was opened for. The D-Bus
// connection closes on exec, freeing the app's name for the new one.
static void restart_with_window(
    const gchar* call_target,
    const gchar* event_id) {
  g_autofree gchar* exe =
      g_file_read_link("/proc/self/exe", nullptr);
  if (exe == nullptr) {
    g_warning("Couldn't find Nexus to restart it");
    return;
  }

  g_autoptr(GPtrArray) argv =
      g_ptr_array_new_with_free_func(g_free);
  g_ptr_array_add(argv, g_strdup(exe));
  if (call_target != nullptr) {
    g_ptr_array_add(
        argv,
        g_strconcat(CALL_ACTION_ARG, call_target, nullptr));
  }
  if (event_id != nullptr) {
    g_ptr_array_add(
        argv,
        g_strconcat(NOTIFICATION_EVENT_ARG, event_id, nullptr));
  }
  g_ptr_array_add(argv, nullptr);

  g_unsetenv("FLUTTER_HEADLESS");
  execv(
      exe,
      reinterpret_cast<gchar**>(argv->pdata));
  g_warning(
      "Couldn't restart Nexus: %s",
      g_strerror(errno));
}

static void send_notification_event_to_flutter(
    MyApplication* self,
    const gchar* event_id) {
  if (self->notification_channel == nullptr ||
      !self->flutter_ready) {
    g_free(self->pending_notification_event_id);
    self->pending_notification_event_id = g_strdup(event_id);
    return;
  }

  g_autoptr(FlValue) args =
      fl_value_new_string(event_id);

  fl_method_channel_invoke_method(
      self->notification_channel,
      "notificationClicked",
      args,
      nullptr,
      nullptr,
      nullptr);
}

// Call notification buttons, like answering, whose target is the action and
// the call it's for
static void send_call_action_to_flutter(
    MyApplication* self,
    const gchar* target) {
  if (self->notification_channel == nullptr ||
      !self->flutter_ready) {
    g_free(self->pending_call_action);
    self->pending_call_action = g_strdup(target);
    return;
  }

  g_autoptr(FlValue) args =
      fl_value_new_string(target);

  fl_method_channel_invoke_method(
      self->notification_channel,
      "callAction",
      args,
      nullptr,
      nullptr,
      nullptr);
}

static void notification_call_action(
    GSimpleAction* action,
    GVariant* parameter,
    gpointer user_data) {
  MyApplication* self =
      MY_APPLICATION(user_data);

  if (parameter == nullptr ||
      !g_variant_is_of_type(
          parameter,
          G_VARIANT_TYPE_STRING)) {
    g_warning(
        "Call notification action invoked without a string target");
    return;
  }

  const gchar* target =
      g_variant_get_string(parameter, nullptr);

  // Only answering and opening the call show Nexus, the rest, like
  // declining, start it headless if it isn't running
  gboolean shows_window =
      g_str_has_prefix(target, "call|answer|") ||
      g_str_has_prefix(target, "call|open|");

  GList* windows =
      gtk_application_get_windows(
          GTK_APPLICATION(self));

  if (windows == nullptr) {
    if (!shows_window) {
      g_setenv(
          "FLUTTER_HEADLESS",
          "1",
          TRUE);
    }

    my_application_activate(
        G_APPLICATION(self));
  } else if (shows_window && self->headless) {
    restart_with_window(target, nullptr);
    return;
  } else if (shows_window) {
    gtk_window_present(
        GTK_WINDOW(windows->data));
  }

  send_call_action_to_flutter(
      self,
      target);
}

static void notification_event_action(
    GSimpleAction* action,
    GVariant* parameter,
    gpointer user_data) {
  MyApplication* self =
      MY_APPLICATION(user_data);

  if (parameter == nullptr) {
    g_warning(
        "Notification event action invoked without a target");
    return;
  }

  if (!g_variant_is_of_type(
          parameter,
          G_VARIANT_TYPE_STRING)) {
    g_warning(
        "Notification event action received unexpected parameter type: %s",
        g_variant_get_type_string(parameter));
    return;
  }

  const gchar* event_id =
      g_variant_get_string(parameter, nullptr);

  g_message(
      "Notification event activated: %s",
      event_id);

  GList* windows =
      gtk_application_get_windows(
          GTK_APPLICATION(self));

  if (windows != nullptr && self->headless) {
    restart_with_window(nullptr, event_id);
    return;
  }

  send_notification_event_to_flutter(
      self,
      event_id);

  if (windows != nullptr) {
    gtk_window_present(
        GTK_WINDOW(windows->data));
  } else {
    my_application_activate(
        G_APPLICATION(self));
  }
}

static void flush_pending_actions(
    MyApplication* self) {
  self->flutter_ready = TRUE;

  if (self->pending_notification_event_id != nullptr) {
    gchar* event_id =
        self->pending_notification_event_id;

    self->pending_notification_event_id = nullptr;

    send_notification_event_to_flutter(
        self,
        event_id);

    g_free(event_id);
  }

  if (self->pending_call_action != nullptr) {
    gchar* target =
        self->pending_call_action;

    self->pending_call_action = nullptr;

    send_call_action_to_flutter(
        self,
        target);

    g_free(target);
  }
}

static void first_frame_cb(
    MyApplication* self,
    FlView* view) {
  gtk_widget_show(
      gtk_widget_get_toplevel(
          GTK_WIDGET(view)));

  flush_pending_actions(self);
}

// Dart says it's ready for actions, which headless runs need, as their hidden
// window never draws a first frame
static void notification_method_call(
    FlMethodChannel* channel,
    FlMethodCall* method_call,
    gpointer user_data) {
  MyApplication* self =
      MY_APPLICATION(user_data);

  if (g_strcmp0(
          fl_method_call_get_name(method_call),
          "ready") == 0) {
    flush_pending_actions(self);
    fl_method_call_respond_success(
        method_call,
        nullptr,
        nullptr);
  } else {
    fl_method_call_respond_not_implemented(
        method_call,
        nullptr);
  }
}

static void my_application_activate(
    GApplication* application) {
  MyApplication* self =
      MY_APPLICATION(application);

  GList* windows =
      gtk_application_get_windows(
          GTK_APPLICATION(application));

  if (windows != nullptr) {
    if (MY_APPLICATION(application)->headless) {
      restart_with_window(nullptr, nullptr);
    } else {
      gtk_window_present(
          GTK_WINDOW(windows->data));
    }
    return;
  }

  GtkWindow* window =
      GTK_WINDOW(
          gtk_application_window_new(
              GTK_APPLICATION(application)));

  gboolean use_header_bar = TRUE;

#ifdef GDK_WINDOWING_X11
  GdkScreen* screen =
      gtk_window_get_screen(window);

  if (GDK_IS_X11_SCREEN(screen)) {
    const gchar* wm_name =
        gdk_x11_screen_get_window_manager_name(screen);

    if (g_strcmp0(wm_name, "GNOME Shell") != 0) {
      use_header_bar = FALSE;
    }
  }
#endif

  if (use_header_bar) {
    GtkHeaderBar* header_bar =
        GTK_HEADER_BAR(
            gtk_header_bar_new());

    gtk_widget_show(
        GTK_WIDGET(header_bar));

    gtk_header_bar_set_title(
        header_bar,
        "nexus");

    gtk_header_bar_set_show_close_button(
        header_bar,
        TRUE);

    gtk_window_set_titlebar(
        window,
        GTK_WIDGET(header_bar));
  } else {
    gtk_window_set_title(
        window,
        "nexus");
  }

  gtk_window_set_default_size(
      window,
      1280,
      720);

  g_autoptr(FlDartProject) project =
      fl_dart_project_new();

  fl_dart_project_set_dart_entrypoint_arguments(
      project,
      self->dart_entrypoint_arguments);

  FlView* view =
      fl_view_new(project);

  self->flutter_engine =
      fl_view_get_engine(view);

  g_autoptr(FlStandardMethodCodec) codec =
      fl_standard_method_codec_new();

  self->notification_channel =
      fl_method_channel_new(
          fl_engine_get_binary_messenger(
              self->flutter_engine),
          "nexus/notifications",
          FL_METHOD_CODEC(codec));

  fl_method_channel_set_method_call_handler(
      self->notification_channel,
      notification_method_call,
      self,
      nullptr);

  GdkRGBA background_color;

  gdk_rgba_parse(
      &background_color,
      "#000000");

  fl_view_set_background_color(
      view,
      &background_color);

  gtk_widget_show(
      GTK_WIDGET(view));

  self->headless =
      std::getenv("FLUTTER_HEADLESS") != nullptr;
  if (self->headless) {
    gtk_widget_hide(
        GTK_WIDGET(window));
  }

  gtk_container_add(
      GTK_CONTAINER(window),
      GTK_WIDGET(view));

  g_signal_connect_swapped(
      view,
      "first-frame",
      G_CALLBACK(first_frame_cb),
      self);

  gtk_widget_realize(
      GTK_WIDGET(view));

  fl_register_plugins(
      FL_PLUGIN_REGISTRY(view));

  gtk_widget_grab_focus(
      GTK_WIDGET(view));
}

static gboolean my_application_local_command_line(
    GApplication* application,
    gchar*** arguments,
    int* exit_status) {
  MyApplication* self =
      MY_APPLICATION(application);

  // What a headless run restarted for, which Dart gets once it's ready
  g_autoptr(GPtrArray) dart_arguments =
      g_ptr_array_new_with_free_func(g_free);
  gboolean service = FALSE;
  for (gchar** argument = *arguments + 1; *argument != nullptr; argument++) {
    if (g_strcmp0(*argument, SERVICE_ARG) == 0) {
      service = TRUE;
    } else if (g_str_has_prefix(*argument, CALL_ACTION_ARG)) {
      g_free(self->pending_call_action);
      self->pending_call_action =
          g_strdup(*argument + strlen(CALL_ACTION_ARG));
    } else if (g_str_has_prefix(*argument, NOTIFICATION_EVENT_ARG)) {
      g_free(self->pending_notification_event_id);
      self->pending_notification_event_id =
          g_strdup(*argument + strlen(NOTIFICATION_EVENT_ARG));
    } else {
      g_ptr_array_add(dart_arguments, g_strdup(*argument));
    }
  }
  g_ptr_array_add(dart_arguments, nullptr);
  self->dart_entrypoint_arguments =
      reinterpret_cast<gchar**>(g_ptr_array_free(
          static_cast<GPtrArray*>(g_steal_pointer(&dart_arguments)),
          FALSE));

  // Started by D-Bus, for a notification's button, a launcher, or a link,
  // which say what they want once it's registered, so it shouldn't show
  // Nexus until then, as declining a call runs headless. GApplication keeps
  // services running for a while to get it.
  if (service) {
    g_application_set_flags(
        application,
        static_cast<GApplicationFlags>(
            g_application_get_flags(application) |
            G_APPLICATION_IS_SERVICE));
  }

  g_autoptr(GError) error = nullptr;

  if (!g_application_register(
          application,
          nullptr,
          &error)) {
    g_warning(
        "Failed to register: %s",
        error->message);

    *exit_status = 1;
    return TRUE;
  }

  *exit_status = 0;

  if (service) {
    return TRUE;
  }

  g_application_activate(application);

  return FALSE;
}

static void my_application_startup(
    GApplication* application) {
  g_message(
      "GApplication application-id: %s",
      g_application_get_application_id(
          application));

  g_message(
      "GApplication is remote: %d",
      g_application_get_is_remote(
          application));

  g_message(
      "GApplication is registered: %d",
      g_application_get_is_registered(
          application));

  g_message(
      "prgname: %s",
      g_get_prgname());

  G_APPLICATION_CLASS(
      my_application_parent_class)
      ->startup(application);

  // mpv hates normal locales
  setlocale(LC_NUMERIC, "C");
}

static void my_application_shutdown(
    GApplication* application) {
  G_APPLICATION_CLASS(
      my_application_parent_class)
      ->shutdown(application);
}

static void my_application_dispose(
    GObject* object) {
  MyApplication* self =
      MY_APPLICATION(object);

  g_clear_pointer(
      &self->dart_entrypoint_arguments,
      g_strfreev);

  g_clear_pointer(
      &self->pending_notification_event_id,
      g_free);

  g_clear_pointer(
      &self->pending_call_action,
      g_free);

  g_clear_object(
      &self->notification_channel);

  self->flutter_engine = nullptr;

  G_OBJECT_CLASS(
      my_application_parent_class)
      ->dispose(object);
}

static void my_application_class_init(
    MyApplicationClass* klass) {
  G_APPLICATION_CLASS(klass)->activate =
      my_application_activate;

  G_APPLICATION_CLASS(klass)->local_command_line =
      my_application_local_command_line;

  G_APPLICATION_CLASS(klass)->startup =
      my_application_startup;

  G_APPLICATION_CLASS(klass)->shutdown =
      my_application_shutdown;

  G_OBJECT_CLASS(klass)->dispose =
      my_application_dispose;
}

static void my_application_init(
    MyApplication* self) {
  self->dart_entrypoint_arguments = nullptr;
  self->flutter_engine = nullptr;
  self->notification_channel = nullptr;
  self->pending_notification_event_id = nullptr;
  self->pending_call_action = nullptr;
  self->flutter_ready = FALSE;
  self->headless = FALSE;

  GSimpleAction* action =
      g_simple_action_new(
          "event",
          G_VARIANT_TYPE_STRING);

  g_signal_connect(
      action,
      "activate",
      G_CALLBACK(notification_event_action),
      self);

  g_action_map_add_action(
      G_ACTION_MAP(self),
      G_ACTION(action));

  g_object_unref(action);

  GSimpleAction* call_action =
      g_simple_action_new(
          "call",
          G_VARIANT_TYPE_STRING);

  g_signal_connect(
      call_action,
      "activate",
      G_CALLBACK(notification_call_action),
      self);

  g_action_map_add_action(
      G_ACTION_MAP(self),
      G_ACTION(call_action));

  g_object_unref(call_action);
}

MyApplication* my_application_new() {
  g_set_prgname(APPLICATION_ID);

  return MY_APPLICATION(
      g_object_new(
          my_application_get_type(),
          "application-id",
          APPLICATION_ID,
          "flags",
          G_APPLICATION_HANDLES_COMMAND_LINE |
              G_APPLICATION_HANDLES_OPEN,
          nullptr));
}