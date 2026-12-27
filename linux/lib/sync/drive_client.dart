import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'google_auth.dart';

class DriveException implements Exception {
  final int code;
  DriveException(this.code);
  @override
  String toString() => 'Drive HTTP $code';
}

/// Drive `appDataFolder` üzerinde dosya listeleme, indirme, yükleme ve silme.
class DriveClient {
  static const _api = 'https://www.googleapis.com/drive/v3';
  static const _upload = 'https://www.googleapis.com/upload/drive/v3';

  final GoogleAuth auth;
  DriveClient(this.auth);

  Future<Map<String, String>> _headers() async => {'Authorization': 'Bearer ${await auth.validAccessToken()}'};

  void _check(http.BaseResponse r, {bool allow404 = false}) {
    if (r.statusCode >= 200 && r.statusCode < 300) return;
    if (allow404 && r.statusCode == 404) return;
    throw DriveException(r.statusCode);
  }

  /// ad -> dosya kimliği (aynı adlı ilk/en yeni dosya).
  Future<Map<String, String>> listFiles() async {
    final out = <String, String>{};
    String? token;
    do {
      final uri = Uri.parse('$_api/files').replace(queryParameters: {
        'spaces': 'appDataFolder',
        'fields': 'nextPageToken,files(id,name)',
        'orderBy': 'modifiedTime desc',
        'pageSize': '1000',
        if (token != null) 'pageToken': token,
      });
      final r = await http.get(uri, headers: await _headers());
      _check(r);
      final j = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
      for (final f in (j['files'] as List? ?? [])) {
        out.putIfAbsent(f['name'] as String, () => f['id'] as String);
      }
      token = j['nextPageToken'] as String?;
    } while (token != null);
    return out;
  }

  Future<String> download(String id) async {
    final r = await http.get(Uri.parse('$_api/files/$id?alt=media'), headers: await _headers());
    _check(r);
    return utf8.decode(r.bodyBytes);
  }

  Future<void> downloadToFile(String id, File dest, {void Function(double part)? onProgress}) async {
    final req = http.Request('GET', Uri.parse('$_api/files/$id?alt=media'))..headers.addAll(await _headers());
    final client = http.Client();
    try {
      final resp = await client.send(req);
      _check(resp);
      final sink = dest.openWrite();
      final total = resp.contentLength ?? 0;
      await (onProgress == null || total <= 0 ? resp.stream : _counted(resp.stream, total, onProgress)).pipe(sink);
    } finally {
      client.close();
    }
  }

  /// Akıştan geçen baytları sayıp oranı (0..1) bildirir.
  static Stream<List<int>> _counted(Stream<List<int>> s, int total, void Function(double) onProgress) {
    var sent = 0;
    return s.map((chunk) {
      sent += chunk.length;
      onProgress(sent / total);
      return chunk;
    });
  }

  Future<void> delete(String id) async {
    final r = await http.delete(Uri.parse('$_api/files/$id'), headers: await _headers());
    _check(r, allow404: true);
  }

  /// JSON yükler: varsa günceller, yoksa `appDataFolder` içinde oluşturur.
  Future<void> uploadJson(String name, String? existingId, String payload) async {
    final headers = await _headers();
    if (existingId != null) {
      final r = await http.patch(Uri.parse('$_upload/files/$existingId?uploadType=media'),
          headers: {...headers, 'Content-Type': 'application/json; charset=utf-8'}, body: utf8.encode(payload));
      _check(r);
      return;
    }
    final boundary = 'sync-${DateTime.now().microsecondsSinceEpoch}';
    final meta = jsonEncode({'name': name, 'parents': ['appDataFolder']});
    final body = '--$boundary\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n$meta\r\n'
        '--$boundary\r\nContent-Type: application/json\r\n\r\n$payload\r\n--$boundary--';
    final r = await http.post(Uri.parse('$_upload/files?uploadType=multipart'),
        headers: {...headers, 'Content-Type': 'multipart/related; boundary=$boundary'}, body: utf8.encode(body));
    _check(r);
  }

  /// Devam ettirilebilir (resumable) yükleme; dosya diskten akıtılır.
  Future<void> uploadFile(String name, String? existingId, File file, String mime, {void Function(double part)? onProgress}) async {
    final headers = await _headers();
    final startUri = existingId != null
        ? Uri.parse('$_upload/files/$existingId?uploadType=resumable')
        : Uri.parse('$_upload/files?uploadType=resumable');
    final start = http.Request(existingId != null ? 'PATCH' : 'POST', startUri)
      ..headers.addAll({...headers, 'Content-Type': 'application/json; charset=UTF-8', 'X-Upload-Content-Type': mime})
      ..body = existingId != null ? '{}' : jsonEncode({'name': name, 'parents': ['appDataFolder']});
    final startResp = await http.Response.fromStream(await start.send());
    _check(startResp);
    final location = startResp.headers['location'];
    if (location == null) throw Exception('Yükleme adresi alınamadı');
    final len = await file.length();
    final put = http.StreamedRequest('PUT', Uri.parse(location))
      ..headers['Content-Type'] = mime
      ..contentLength = len;
    final done = put.send();
    unawaited(put.sink.addStream(onProgress == null || len <= 0 ? file.openRead() : _counted(file.openRead(), len, onProgress)).then((_) => put.sink.close()));
    final resp = await http.Response.fromStream(await done);
    _check(resp);
  }
}
