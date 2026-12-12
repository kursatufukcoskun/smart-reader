import 'dart:convert';
import 'dart:io';

/// Küçük JSON dosyaları için atomik yazma/okuma.
class JsonFile {
  final File file;
  JsonFile(this.file);

  Future<dynamic> read() async {
    try {
      if (await file.exists()) return jsonDecode(await file.readAsString());
    } catch (_) {}
    return null;
  }

  Future<void> write(Object? value) async {
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(jsonEncode(value));
    await tmp.rename(file.path);
  }
}

/// Anahtarları sıralı, null alanları atılmış kanonik JSON (SYNC.md: "anahtarlar sıralı").
Object? canonical(Object? v) {
  if (v is Map) {
    final keys = v.keys.map((k) => '$k').toList()..sort();
    return {
      for (final k in keys)
        if (v[k] != null) k: canonical(v[k]),
    };
  }
  if (v is List) return v.map(canonical).toList();
  return v;
}

String canonicalJson(Object? v) => jsonEncode(canonical(v));
