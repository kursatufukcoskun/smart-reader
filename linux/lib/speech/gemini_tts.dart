import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import '../ai/llm_client.dart';
import '../core/json_file.dart';
import '../model/secrets.dart';

/// Gemini ses üretimi (TTS). Üretilen sesler diske WAV olarak kaydedilir; aynı paragraf ikinci kez ücretlendirilmez.
class GeminiTts {
  static const sampleRate = 24000;
  static const voices = ['Kore', 'Puck', 'Charon', 'Aoede', 'Fenrir', 'Leda', 'Orus', 'Zephyr', 'Sulafat', 'Gacrux', 'Algieba', 'Achernar'];

  final Secrets secrets;
  final Directory dir;
  GeminiTts(this.secrets, Directory base) : dir = Directory(p.join(base.path, 'tts'));

  File cacheFile(String text, String voice, String model) => File(p.join(dir.path, '${ResponseCache.key(['gemini-tts', model, voice, text])}.wav'));

  /// Metni seslendirir ve önbellek dosyasını döndürür.
  Future<File> audioFile(String text, String voice, String model) async {
    final f = cacheFile(text, voice, model);
    if (await f.exists() && await f.length() > 0) return f;
    await dir.create(recursive: true);
    final pcm = await synthesize(text, voice, model);
    final tmp = File('${f.path}.part');
    await tmp.writeAsBytes(_wav(pcm));
    await tmp.rename(f.path);
    await addUsage(pcm.length / 2 / sampleRate);
    return f;
  }

  Future<Uint8List> synthesize(String text, String voice, String model) async {
    final key = secrets.get(Secrets.geminiKey);
    if (key == null) throw LLMException.missingKey();
    final name = model.startsWith('models/') ? model.substring(7) : model;
    final legacy = name.contains('2.5');
    final uri = legacy
        ? Uri.parse('https://generativelanguage.googleapis.com/v1beta/models/$name:generateContent')
        : Uri.parse('https://generativelanguage.googleapis.com/v1beta/interactions');
    final body = legacy
        ? {
            'contents': [
              {
                'parts': [
                  {'text': text}
                ]
              }
            ],
            'generationConfig': {
              'responseModalities': ['AUDIO'],
              'speechConfig': {
                'voiceConfig': {
                  'prebuiltVoiceConfig': {'voiceName': voice}
                }
              },
            },
          }
        : {
            'model': name,
            'input': [
              {
                'type': 'user_input',
                'content': [
                  {'type': 'text', 'text': text}
                ]
              }
            ],
            'response_format': {'type': 'audio'},
            'generation_config': {
              'speech_config': [
                {'voice': voice}
              ]
            },
          };
    final r = await http.post(uri, headers: {'x-goog-api-key': key, 'content-type': 'application/json'}, body: jsonEncode(body)).timeout(const Duration(minutes: 3));
    final text0 = utf8.decode(r.bodyBytes);
    if (r.statusCode != 200) throw LLMException.http(r.statusCode, apiMessage(text0));
    final b64 = _findAudio(jsonDecode(text0));
    if (b64 == null) throw LLMException.http(0, 'Gemini ses verisi döndürmedi.');
    return _stripWav(base64Decode(b64));
  }

  /// Yanıt ağacındaki base64 ses verisini bulur.
  static String? _findAudio(Object? any) {
    if (any is Map) {
      final d = any['data'];
      if (d is String && d.length > 400) return d;
      for (final v in any.values) {
        final f = _findAudio(v);
        if (f != null) return f;
      }
    } else if (any is List) {
      for (final v in any) {
        final f = _findAudio(v);
        if (f != null) return f;
      }
    }
    return null;
  }

  /// WAV başlığı varsa atar (24 kHz, mono, 16 bit PCM bekler).
  static Uint8List _stripWav(Uint8List d) {
    if (d.length <= 44 || ascii.decode(d.sublist(0, 4), allowInvalid: true) != 'RIFF') return d;
    var i = 12;
    final bd = ByteData.sublistView(d);
    while (i + 8 <= d.length) {
      final id = ascii.decode(d.sublist(i, i + 4), allowInvalid: true);
      final size = bd.getUint32(i + 4, Endian.little);
      if (id == 'data') return d.sublist(i + 8);
      i += 8 + size + (size & 1);
    }
    return d.sublist(44);
  }

  static Uint8List _wav(Uint8List pcm) {
    final h = ByteData(44);
    void s(int o, String t) {
      for (var i = 0; i < t.length; i++) {
        h.setUint8(o + i, t.codeUnitAt(i));
      }
    }

    s(0, 'RIFF');
    h.setUint32(4, 36 + pcm.length, Endian.little);
    s(8, 'WAVE');
    s(12, 'fmt ');
    h.setUint32(16, 16, Endian.little);
    h.setUint16(20, 1, Endian.little);
    h.setUint16(22, 1, Endian.little);
    h.setUint32(24, sampleRate, Endian.little);
    h.setUint32(28, sampleRate * 2, Endian.little);
    h.setUint16(32, 2, Endian.little);
    h.setUint16(34, 16, Endian.little);
    s(36, 'data');
    h.setUint32(40, pcm.length, Endian.little);
    return Uint8List.fromList([...h.buffer.asUint8List(), ...pcm]);
  }

  // ---- Önbellek ve kullanım ----

  Future<int> cacheSize() async {
    if (!await dir.exists()) return 0;
    var n = 0;
    await for (final e in dir.list()) {
      if (e is File) n += await e.length();
    }
    return n;
  }

  Future<void> clearCache() async {
    if (await dir.exists()) await dir.delete(recursive: true);
  }

  File get _usageFile => File(p.join(dir.parent.path, 'tts-usage.json'));

  static String get _month {
    final n = DateTime.now();
    return '${n.year}-${n.month.toString().padLeft(2, '0')}';
  }

  Future<double> secondsThisMonth() async {
    final j = await JsonFile(_usageFile).read();
    return j is Map ? (j[_month] as num?)?.toDouble() ?? 0 : 0;
  }

  Future<void> addUsage(double seconds) async {
    final j = await JsonFile(_usageFile).read();
    final m = j is Map ? Map<String, dynamic>.from(j) : <String, dynamic>{};
    m[_month] = ((m[_month] as num?)?.toDouble() ?? 0) + seconds;
    await JsonFile(_usageFile).write(m);
  }

  /// Ses çıktısı 25 token/sn; milyon token başına USD (resmi fiyat sayfasındaki değerler).
  static double dollarsPerHour(String model) {
    final after2027 = DateTime.now().year >= 2027;
    final perMillion = model.contains('flash-lite-tts')
        ? (after2027 ? 12.0 : 6.0)
        : model.contains('3.8-flash-tts')
            ? (after2027 ? 18.0 : 9.0)
            : (model.contains('pro') || model.contains('3.1'))
                ? 20.0
                : 10.0;
    return 3600.0 * 25 / 1000000 * perMillion;
  }

  Future<double> dollarsThisMonth(String model) async => await secondsThisMonth() / 3600 * dollarsPerHour(model);
}
