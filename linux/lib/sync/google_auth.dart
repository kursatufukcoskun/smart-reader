import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import '../model/secrets.dart';

class AuthException implements Exception {
  final String message;
  AuthException(this.message);
  @override
  String toString() => message;
}

/// Google OAuth 2.0 (masaüstü istemcisi): PKCE (S256) + loopback yönlendirmesi, `drive.appdata` kapsamı.
/// Google Cloud'da "Masaüstü uygulaması" tipinde bir OAuth istemcisi gerekir (bkz. README).
class GoogleAuth extends ChangeNotifier {
  static const driveAppDataScope = 'https://www.googleapis.com/auth/drive.appdata';
  static const _authEndpoint = 'https://accounts.google.com/o/oauth2/v2/auth';
  static const _tokenEndpoint = 'https://oauth2.googleapis.com/token';

  final Secrets secrets;
  String? _access;
  DateTime _expiry = DateTime.fromMillisecondsSinceEpoch(0);
  bool signingIn = false;

  GoogleAuth(this.secrets) {
    _access = secrets.get(Secrets.googleAccess);
  }

  bool get isSignedIn => secrets.get(Secrets.googleRefresh) != null || (_access != null && _access!.isNotEmpty);
  String? get email => secrets.get(Secrets.googleEmail);
  String get clientId => secrets.get(Secrets.googleClientId) ?? '';
  String get clientSecret => secrets.get(Secrets.googleClientSecret) ?? '';

  Future<void> setClient(String id, String secret) async {
    await secrets.set(Secrets.googleClientId, id);
    await secrets.set(Secrets.googleClientSecret, secret);
    notifyListeners();
  }

  static String _randomString(int n) {
    final r = Random.secure();
    const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~';
    return List.generate(n, (_) => chars[r.nextInt(chars.length)]).join();
  }

  /// Tarayıcıda Google girişini açar ve yetkiyi alır.
  Future<void> signIn() async {
    if (clientId.isEmpty) throw AuthException("Önce Ayarlar'dan Google istemci kimliğini girin.");
    signingIn = true;
    notifyListeners();
    HttpServer? server;
    try {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final redirect = 'http://127.0.0.1:${server.port}';
      final verifier = _randomString(64);
      final challenge = base64UrlEncode(sha256.convert(ascii.encode(verifier)).bytes).replaceAll('=', '');
      final state = _randomString(24);
      final url = Uri.parse(_authEndpoint).replace(queryParameters: {
        'client_id': clientId,
        'redirect_uri': redirect,
        'response_type': 'code',
        'scope': '$driveAppDataScope email',
        'code_challenge': challenge,
        'code_challenge_method': 'S256',
        'access_type': 'offline',
        'prompt': 'consent',
        'state': state,
      });
      if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
        throw AuthException('Tarayıcı açılamadı. Adres: $url');
      }
      final req = await server.first.timeout(const Duration(minutes: 5), onTimeout: () => throw AuthException('Giriş zaman aşımına uğradı.'));
      final q = req.uri.queryParameters;
      req.response
        ..headers.contentType = ContentType.html
        ..write('<html><meta charset="utf-8"><body style="font-family:sans-serif;text-align:center;margin-top:20vh">'
            '<h2>Smart Reader</h2><p>Giriş tamamlandı. Bu sekmeyi kapatıp uygulamaya dönebilirsiniz.</p></body></html>');
      await req.response.close();
      if (q['error'] != null) throw AuthException('Google girişi reddedildi: ${q['error']}');
      if (q['state'] != state || q['code'] == null) throw AuthException('Geçersiz yanıt.');

      final r = await http.post(Uri.parse(_tokenEndpoint), body: {
        'code': q['code']!,
        'client_id': clientId,
        if (clientSecret.isNotEmpty) 'client_secret': clientSecret,
        'redirect_uri': redirect,
        'grant_type': 'authorization_code',
        'code_verifier': verifier,
      });
      final j = jsonDecode(r.body) as Map<String, dynamic>;
      if (r.statusCode != 200) throw AuthException('Belirteç alınamadı: ${j['error_description'] ?? j['error'] ?? r.statusCode}');
      await _store(j);
      await _fetchEmail();
    } finally {
      await server?.close(force: true);
      signingIn = false;
      notifyListeners();
    }
  }

  Future<void> _store(Map<String, dynamic> j) async {
    _access = j['access_token'] as String?;
    _expiry = DateTime.now().add(Duration(seconds: ((j['expires_in'] as num?)?.toInt() ?? 3600) - 60));
    await secrets.set(Secrets.googleAccess, _access);
    final refresh = j['refresh_token'] as String?;
    if (refresh != null && refresh.isNotEmpty) await secrets.set(Secrets.googleRefresh, refresh);
    notifyListeners();
  }

  Future<void> _fetchEmail() async {
    try {
      final r = await http.get(Uri.parse('https://www.googleapis.com/oauth2/v2/userinfo'), headers: {'Authorization': 'Bearer $_access'});
      if (r.statusCode == 200) {
        final e = (jsonDecode(r.body) as Map)['email'] as String?;
        if (e != null && e.isNotEmpty) await secrets.set(Secrets.googleEmail, e);
      }
    } catch (_) {}
  }

  Future<void> signOut() async {
    _access = null;
    _expiry = DateTime.fromMillisecondsSinceEpoch(0);
    for (final k in [Secrets.googleAccess, Secrets.googleRefresh, Secrets.googleEmail]) {
      await secrets.set(k, null);
    }
    notifyListeners();
  }

  /// Geçerli erişim anahtarı; süresi dolmuşsa yenileme anahtarıyla yeniler.
  Future<String> validAccessToken() async {
    if (_access != null && _access!.isNotEmpty && DateTime.now().isBefore(_expiry)) return _access!;
    final refresh = secrets.get(Secrets.googleRefresh);
    if (refresh != null) {
      final r = await http.post(Uri.parse(_tokenEndpoint), body: {
        'client_id': clientId,
        if (clientSecret.isNotEmpty) 'client_secret': clientSecret,
        'refresh_token': refresh,
        'grant_type': 'refresh_token',
      });
      final j = jsonDecode(r.body) as Map<String, dynamic>;
      if (r.statusCode == 200) {
        await _store(j);
        return _access!;
      }
      if (j['error'] == 'invalid_grant') {
        await signOut();
        throw AuthException('Google oturumu sona erdi. Ayarlar\'dan yeniden bağlanın.');
      }
      throw AuthException('Erişim anahtarı yenilenemedi: ${j['error_description'] ?? r.statusCode}');
    }
    throw AuthException('Google oturumu açık değil.');
  }
}
