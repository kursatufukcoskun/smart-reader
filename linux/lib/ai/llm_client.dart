import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import '../core/json_file.dart';
import '../model/enums.dart';
import '../model/secrets.dart';
import 'ai_usage.dart';

class LLMException implements Exception {
  final String message;
  LLMException(this.message);
  factory LLMException.missingKey() =>
      LLMException('Seçili sağlayıcının API anahtarı yok. Ayarlar bölümünden ekleyin.');
  factory LLMException.http(int code, String msg) => LLMException('API hatası ($code): $msg');
  factory LLMException.badResponse() => LLMException("API'den beklenmeyen yanıt geldi.");
  @override
  String toString() => message;
}

class ChatTurn {
  final bool isUser;
  final String text;
  const ChatTurn(this.isUser, this.text);
}

class LLMConfig {
  final LLMProvider provider;
  final String model;
  const LLMConfig(this.provider, this.model);

  String get baseID => '${provider.name}:$model';

  /// Yanıtın dili hedef dile bağlı olduğundan önbellek anahtarına dil eklenir.
  String get cacheID => baseID + LanguageState.target.cacheSuffix;
}

String apiMessage(String body) {
  try {
    final msg = (jsonDecode(body) as Map)['error']?['message'];
    if (msg is String && msg.isNotEmpty) return msg;
  } catch (_) {}
  return body.length > 300 ? body.substring(0, 300) : body;
}

/// SSE satırlarını (`data: …`) JSON nesnelerine çevirir.
Stream<Map<String, dynamic>> _sse(http.StreamedResponse resp) async* {
  await for (final line in resp.stream.transform(utf8.decoder).transform(const LineSplitter())) {
    if (!line.startsWith('data:')) continue;
    final payload = line.substring(5).trim();
    if (payload.isEmpty || payload == '[DONE]') continue;
    try {
      yield jsonDecode(payload) as Map<String, dynamic>;
    } catch (_) {}
  }
}

/// İptal edilebilir akış: dönen akış iptal edilince HTTP isteği de kapatılır.
class LLMClient {
  final Secrets secrets;
  final AiUsageStore? usage;
  LLMClient(this.secrets, {this.usage});

  String _key(LLMProvider p) {
    final k = secrets.get(p == LLMProvider.claude ? Secrets.claudeKey : Secrets.geminiKey);
    if (k == null) throw LLMException.missingKey();
    return k;
  }

  // ---- Claude ----

  Map<String, dynamic> _claudeBody(String model, String system, List<Map<String, dynamic>> messages, int maxTokens, bool stream) => {
        'model': model,
        'max_tokens': maxTokens,
        'stream': stream,
        'messages': messages,
        if (system.isNotEmpty) 'system': system,
      };

  Map<String, String> _claudeHeaders() => {
        'x-api-key': _key(LLMProvider.claude),
        'anthropic-version': '2023-06-01',
        'content-type': 'application/json',
      };

  // ---- Gemini ----

  Uri _geminiUri(String model, bool stream) {
    final name = model.startsWith('models/') ? model.substring(7) : model;
    return Uri.parse('https://generativelanguage.googleapis.com/v1beta/models/$name:${stream ? 'streamGenerateContent?alt=sse' : 'generateContent'}');
  }

  Map<String, dynamic> _geminiBody(String system, List<Map<String, dynamic>> contents, int maxTokens) => {
        'contents': contents,
        'generationConfig': {'maxOutputTokens': (maxTokens * 4).clamp(0, 32768)},
        if (system.isNotEmpty)
          'systemInstruction': {
            'parts': [
              {'text': system}
            ]
          },
      };

  String _geminiText(Map<String, dynamic> obj) {
    final reason = obj['promptFeedback']?['blockReason'];
    if (reason is String && reason.isNotEmpty) throw LLMException.http(0, 'İstek Gemini tarafından engellendi ($reason).');
    final cands = obj['candidates'] as List?;
    if (cands == null || cands.isEmpty) return '';
    final parts = cands.first['content']?['parts'] as List?;
    if (parts == null) return '';
    final sb = StringBuffer();
    for (final part in parts) {
      if (part is! Map || part['thought'] == true) continue;
      final t = part['text'];
      if (t is String) sb.write(t);
    }
    return sb.toString();
  }

  // ---- Ortak ----

  List<Map<String, dynamic>> _claudeUser(String user, {String? imageBase64, String imageMime = 'image/png'}) => [
        {
          'role': 'user',
          'content': imageBase64 == null
              ? user
              : [
                  {
                    'type': 'image',
                    'source': {'type': 'base64', 'media_type': imageMime, 'data': imageBase64}
                  },
                  {'type': 'text', 'text': user},
                ],
        }
      ];

  List<Map<String, dynamic>> _geminiUser(String user, {String? imageBase64, String imageMime = 'image/png'}) => [
        {
          'role': 'user',
          'parts': [
            if (imageBase64 != null)
              {
                'inline_data': {'mime_type': imageMime, 'data': imageBase64}
              },
            {'text': user},
          ]
        }
      ];

  Stream<String> stream(LLMConfig c, {required String system, required String user, int maxTokens = 2048, String? imageBase64, String imageMime = 'image/png'}) =>
      c.provider == LLMProvider.claude
          ? _claudeStream(c.model, system, _claudeUser(user, imageBase64: imageBase64, imageMime: imageMime), maxTokens)
          : _geminiStream(c.model, system, _geminiUser(user, imageBase64: imageBase64, imageMime: imageMime), maxTokens);

  Stream<String> streamChat(LLMConfig c,
      {required String system, required String context, required List<ChatTurn> turns, int maxTokens = 2048}) {
    if (c.provider == LLMProvider.claude) {
      final msgs = <Map<String, dynamic>>[];
      for (var i = 0; i < turns.length; i++) {
        final t = turns[i];
        if (t.isUser && i == 0 && context.isNotEmpty) {
          msgs.add({
            'role': 'user',
            'content': [
              {'type': 'text', 'text': context, 'cache_control': {'type': 'ephemeral'}},
              {'type': 'text', 'text': t.text},
            ]
          });
        } else {
          msgs.add({'role': t.isUser ? 'user' : 'assistant', 'content': t.text});
        }
      }
      return _claudeStream(c.model, system, msgs, maxTokens);
    }
    final contents = <Map<String, dynamic>>[];
    for (var i = 0; i < turns.length; i++) {
      final t = turns[i];
      if (t.isUser && i == 0 && context.isNotEmpty) {
        contents.add({
          'role': 'user',
          'parts': [
            {'text': context},
            {'text': t.text},
          ]
        });
      } else {
        contents.add({
          'role': t.isUser ? 'user' : 'model',
          'parts': [
            {'text': t.text}
          ]
        });
      }
    }
    return _geminiStream(c.model, system, contents, maxTokens);
  }

  Stream<String> _claudeStream(String model, String system, List<Map<String, dynamic>> messages, int maxTokens) async* {
    final client = http.Client();
    var inTok = 0, outTok = 0, cacheTok = 0;
    try {
      final req = http.Request('POST', Uri.parse('https://api.anthropic.com/v1/messages'))
        ..headers.addAll(_claudeHeaders())
        ..body = jsonEncode(_claudeBody(model, system, messages, maxTokens, true));
      final resp = await client.send(req);
      if (resp.statusCode != 200) throw LLMException.http(resp.statusCode, apiMessage(await resp.stream.bytesToString()));
      await for (final obj in _sse(resp)) {
        switch (obj['type']) {
          case 'message_start':
            final u = obj['message']?['usage'];
            if (u is Map) {
              inTok = (u['input_tokens'] as num?)?.toInt() ?? inTok;
              cacheTok = (u['cache_read_input_tokens'] as num?)?.toInt() ?? cacheTok;
            }
          case 'message_delta':
            final u = obj['usage'];
            if (u is Map) {
              outTok = (u['output_tokens'] as num?)?.toInt() ?? outTok;
            }
          case 'content_block_delta':
            final t = obj['delta']?['text'];
            if (t is String && t.isNotEmpty) yield t;
          case 'error':
            throw LLMException.http(0, '${obj['error']?['message'] ?? 'bilinmeyen hata'}');
        }
      }
    } finally {
      usage?.record(provider: 'claude', model: model, inputTokens: inTok, outputTokens: outTok, cacheReadTokens: cacheTok);
      client.close();
    }
  }

  Stream<String> _geminiStream(String model, String system, List<Map<String, dynamic>> contents, int maxTokens) async* {
    final client = http.Client();
    var inTok = 0, outTok = 0, cacheTok = 0;
    try {
      final req = http.Request('POST', _geminiUri(model, true))
        ..headers.addAll({'x-goog-api-key': _key(LLMProvider.gemini), 'content-type': 'application/json'})
        ..body = jsonEncode(_geminiBody(system, contents, maxTokens));
      final resp = await client.send(req);
      if (resp.statusCode != 200) throw LLMException.http(resp.statusCode, apiMessage(await resp.stream.bytesToString()));
      await for (final obj in _sse(resp)) {
        final u = obj['usageMetadata'];
        if (u is Map) {
          inTok = (u['promptTokenCount'] as num?)?.toInt() ?? inTok;
          outTok = (u['candidatesTokenCount'] as num?)?.toInt() ?? outTok;
          cacheTok = (u['cachedContentTokenCount'] as num?)?.toInt() ?? cacheTok;
        }
        final chunk = _geminiText(obj);
        if (chunk.isNotEmpty) yield chunk;
      }
    } finally {
      usage?.record(provider: 'gemini', model: model, inputTokens: inTok, outputTokens: outTok, cacheReadTokens: cacheTok);
      client.close();
    }
  }

  Future<String> complete(LLMConfig c, {required String system, required String user, int maxTokens = 4096}) async {
    if (c.provider == LLMProvider.claude) {
      final r = await http.post(Uri.parse('https://api.anthropic.com/v1/messages'),
          headers: _claudeHeaders(), body: jsonEncode(_claudeBody(c.model, system, _claudeUser(user), maxTokens, false)));
      final body = utf8.decode(r.bodyBytes);
      if (r.statusCode != 200) throw LLMException.http(r.statusCode, apiMessage(body));
      final obj = jsonDecode(body) as Map;
      final u = obj['usage'];
      if (u is Map) {
        usage?.record(
          provider: 'claude',
          model: c.model,
          inputTokens: (u['input_tokens'] as num?)?.toInt() ?? 0,
          outputTokens: (u['output_tokens'] as num?)?.toInt() ?? 0,
          cacheReadTokens: (u['cache_read_input_tokens'] as num?)?.toInt() ?? 0,
        );
      }
      final content = obj['content'] as List?;
      if (content == null) throw LLMException.badResponse();
      return content.map((e) => (e is Map ? e['text'] : null) as String? ?? '').join();
    }
    final r = await http.post(_geminiUri(c.model, false),
        headers: {'x-goog-api-key': _key(LLMProvider.gemini), 'content-type': 'application/json'},
        body: jsonEncode(_geminiBody(system, _geminiUser(user), maxTokens)));
    final body = utf8.decode(r.bodyBytes);
    if (r.statusCode != 200) throw LLMException.http(r.statusCode, apiMessage(body));
    final obj = jsonDecode(body) as Map<String, dynamic>;
    final u = obj['usageMetadata'];
    if (u is Map) {
      usage?.record(
        provider: 'gemini',
        model: c.model,
        inputTokens: (u['promptTokenCount'] as num?)?.toInt() ?? 0,
        outputTokens: (u['candidatesTokenCount'] as num?)?.toInt() ?? 0,
        cacheReadTokens: (u['cachedContentTokenCount'] as num?)?.toInt() ?? 0,
      );
    }
    return _geminiText(obj);
  }

  /// Sağlayıcının model listesini API'den çeker.
  Future<List<String>> listModels(LLMProvider provider, String keyRaw) async {
    final key = keyRaw.trim();
    if (key.isEmpty) throw LLMException.missingKey();
    final r = provider == LLMProvider.claude
        ? await http.get(Uri.parse('https://api.anthropic.com/v1/models?limit=100'),
            headers: {'x-api-key': key, 'anthropic-version': '2023-06-01'})
        : await http.get(Uri.parse('https://generativelanguage.googleapis.com/v1beta/models?pageSize=200'), headers: {'x-goog-api-key': key});
    final body = utf8.decode(r.bodyBytes);
    if (r.statusCode != 200) throw LLMException.http(r.statusCode, apiMessage(body));
    final obj = jsonDecode(body) as Map<String, dynamic>;
    final ids = <String>[];
    if (provider == LLMProvider.claude) {
      for (final m in (obj['data'] as List? ?? [])) {
        final id = m['id'];
        if (id is String && id.isNotEmpty) ids.add(id);
      }
    } else {
      for (final m in (obj['models'] as List? ?? [])) {
        final name = '${m['name']}';
        final methods = (m['supportedGenerationMethods'] as List?) ?? [];
        if (name.startsWith('models/gemini') && methods.contains('generateContent')) ids.add(name.substring(7));
      }
    }
    if (ids.isEmpty) throw LLMException.badResponse();
    return ids;
  }
}

/// Aynı isteği iki kez ödememek için disk önbelleği (llm-cache.json).
class ResponseCache {
  final File _file;
  Map<String, String> _store = {};
  bool _loaded = false;

  ResponseCache(Directory dir) : _file = File(p.join(dir.path, 'llm-cache.json'));

  static String key(List<String> parts) => sha256.convert(utf8.encode(parts.join('\u001F'))).toString();

  void _ensure() {
    if (_loaded) return;
    _loaded = true;
    try {
      if (_file.existsSync()) {
        _store = (jsonDecode(_file.readAsStringSync()) as Map).map((k, v) => MapEntry('$k', '$v'));
      }
    } catch (_) {}
  }

  String? get(String key) {
    _ensure();
    return _store[key];
  }

  void set(String key, String value) {
    _ensure();
    _store[key] = value;
    unawaited(JsonFile(_file).write(_store));
  }
}

/// Varsayılan modeller; canlı liste `listModels` ile çekilip saklanır.
class ModelCatalog {
  static const presets = {
    LLMProvider.claude: ['claude-haiku-5-5', 'claude-sonnet-5-5', 'claude-opus-5-5', 'claude-fable-5-1'],
    LLMProvider.gemini: ['gemini-2.5-flash-lite', 'gemini-2.5-flash', 'gemini-2.5-pro'],
  };
}
