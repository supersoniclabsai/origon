#include <flutter_linux/flutter_linux.h>
#include <gtk/gtk.h>
#include <unistd.h>
#include <sys/stat.h>

static GtkWindow *window;
static void handler(FlMethodChannel*,FlMethodCall* call,gpointer) {
 const char *method=fl_method_call_get_name(call);
 auto *args=fl_method_call_get_args(call);
 bool folder=g_strcmp0(method,"folder")==0;bool save=g_strcmp0(method,"save")==0;
 if (!folder && !save && g_strcmp0(method,"open")!=0){fl_method_call_respond_not_implemented(call,nullptr);return;}
 auto *p=gtk_file_chooser_native_new(save?"Save":"Choose files",window,
    folder?GTK_FILE_CHOOSER_ACTION_SELECT_FOLDER:save?GTK_FILE_CHOOSER_ACTION_SAVE:GTK_FILE_CHOOSER_ACTION_OPEN,save?"Save":"Open","Cancel");
 auto *fc=GTK_FILE_CHOOSER(p);
 if(save){
    gtk_file_chooser_set_current_name(fc,fl_value_get_string(args));
    gtk_file_chooser_set_do_overwrite_confirmation(fc,TRUE);
 } else if(!folder) gtk_file_chooser_set_select_multiple(fc,fl_value_get_bool(args));
 g_autoptr(FlValue) r=(save||folder)?fl_value_new_null():fl_value_new_list();
 if(gtk_native_dialog_run(GTK_NATIVE_DIALOG(p))==GTK_RESPONSE_ACCEPT){
   GSList* files=gtk_file_chooser_get_filenames(fc);
   for(auto *i=files;i;i=i->next){
     auto *s=fl_value_new_string((const gchar*)i->data);
     if(save||folder){fl_value_unref(r);r=s;}else fl_value_append_take(r,s);
   }
   g_slist_free_full(files,g_free);
 }
 g_object_unref(p);
 fl_method_call_respond_success(call,r,nullptr);
}
static void activate(GtkApplication *app,gpointer){
 window=GTK_WINDOW(gtk_application_window_new(app));
 g_autofree gchar *exe=g_file_read_link("/proc/self/exe",nullptr);
 if(exe){
   g_autofree gchar *base=g_path_get_dirname(exe);
   g_autofree gchar *icon=g_build_filename(base,"data","Origon.png",nullptr);
   gtk_window_set_icon_from_file(window,icon,nullptr);
 }
 gtk_window_set_title(window,"Origon");gtk_window_set_default_size(window,1180,770);
 gtk_widget_set_size_request(GTK_WIDGET(window),820,590);
 g_autoptr(FlDartProject) project=fl_dart_project_new();
 FlView *view=fl_view_new(project);
 gtk_container_add(GTK_CONTAINER(window),GTK_WIDGET(view));
 gtk_widget_realize(GTK_WIDGET(view));
 FlEngine *engine=fl_view_get_engine(view);
 g_autoptr(FlStandardMethodCodec) codec=fl_standard_method_codec_new();
 auto *channel=fl_method_channel_new(fl_engine_get_binary_messenger(engine),"origon/desktop",FL_METHOD_CODEC(codec));
 fl_method_channel_set_method_call_handler(channel,handler,nullptr,nullptr);
 gtk_widget_show_all(GTK_WIDGET(window));gtk_widget_grab_focus(GTK_WIDGET(view));
}
int main(int argc,char**argv){
 umask(0077);
 g_set_prgname("origon");g_set_application_name("Origon");
 auto *app=gtk_application_new("local.origon.vault",G_APPLICATION_NON_UNIQUE);
 g_signal_connect(app,"activate",G_CALLBACK(activate),nullptr);
 int out=g_application_run(G_APPLICATION(app),argc,argv);
 g_object_unref(app);return out;
}
