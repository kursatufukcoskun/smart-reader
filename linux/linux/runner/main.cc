#include <webview_cef/webview_cef_plugin.h>
#include <glib.h>
#include <string>
#include <vector>
#include "my_application.h"

int main(int argc, char** argv) {
  // CEF'e kendi profil klasörünü ver: varsayılan (~/.config/chromium) kullanılırsa,
  // açık olan Chromium/Chrome'a devredilir ve her açılışta tarayıcı penceresi çıkar.
  std::string dir = std::string(g_get_user_data_dir()) + "/smart-reader/cef";
  g_mkdir_with_parents(dir.c_str(), 0700);
  std::string flag = "--user-data-dir=" + dir;
  std::vector<char*> cef_argv(argv, argv + argc);
  cef_argv.push_back(const_cast<char*>(flag.c_str()));
  cef_argv.push_back(nullptr);

  int rc = initCEFProcesses(argc + 1, cef_argv.data());
  if (rc >= 0) {
    return rc;
  }
  int exit_code = initCEFProcesses(argc, argv);
  if (exit_code >= 0) {
    return exit_code;
  }
  g_autoptr(MyApplication) app = my_application_new();
  return g_application_run(G_APPLICATION(app), argc, argv);
}
