import 'dart:io';

import 'package:path/path.dart' as p;

import '../core/json_file.dart';

/// API anahtarları ve Google belirteçleri. Yalnızca kullanıcıya özel (0600) bir dosyada tutulur; koda gömülmez.
class Secrets {
  static const claudeKey = 'anthropic_api_key';
  static const geminiKey = 'gemini_api_key';
  static const googleRefresh = 'google_refresh_token';
  static const googleAccess = 'google_access_token';
  static const googleEmail = 'google_user_email';
  static const googleClientId = 'google_client_id';
  static const googleClientSecret = 'google_client_secret';

  final File _file;
  Map<String, String> _m = {};

  Secrets(Directory dir) : _file = File(p.join(dir.path, 'secrets.json'));

  Future<void> load() async {
    final j = await JsonFile(_file).read();
    if (j is Map) _m = {for (final e in j.entries) '${e.key}': '${e.value}'};
  }

  String? get(String key) {
    final v = _m[key];
    return (v == null || v.isEmpty) ? null : v;
  }

  Future<void> set(String key, String? value) async {
    final v = value?.trim() ?? '';
    if (v.isEmpty) {
      _m.remove(key);
    } else {
      _m[key] = v;
    }
    await JsonFile(_file).write(_m);
    try {
      await Process.run('chmod', ['600', _file.path]);
    } catch (_) {}
  }
}
