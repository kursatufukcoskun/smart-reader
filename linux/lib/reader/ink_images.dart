import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

/// Beyaz (ya da saydam) zemin üstüne siyah-beyaz çizilmiş küçük resimleri bulur:
/// kitaplardaki resim formüller. Okuyucu bunları sayfa rengine uydurur.
class InkImages {
  static const _maxFileBytes = 200000;
  static const _maxWidth = 2000, _maxHeight = 400;

  final Map<String, bool> _cache = {};

  /// Bölümdeki formül resimlerinin `src` değerleri (HTML'de yazıldığı gibi).
  Future<List<String>> find(File chapter) async {
    final String html;
    try {
      html = await chapter.readAsString();
    } catch (_) {
      return const [];
    }
    final out = <String>[];
    for (final src in sources(html)) {
      final uri = Uri.tryParse(src);
      if (uri == null || uri.hasScheme) continue;
      try {
        final path = p.normalize(p.join(chapter.parent.path, Uri.decodeComponent(uri.path)));
        if (_cache[path] ??= await _check(File(path))) out.add(src);
      } catch (_) {
        // Okunamayan resim olduğu gibi kalır.
      }
    }
    return out;
  }

  static Set<String> sources(String html) => {
        for (final m in RegExp(r'''<img\b[^>]*?\ssrc\s*=\s*(["'])(.*?)\1''', caseSensitive: false).allMatches(html))
          m.group(2)!.replaceAll('&amp;', '&'),
      };

  Future<bool> _check(File f) async {
    if (await f.length() > _maxFileBytes) return false;
    final buffer = await ui.ImmutableBuffer.fromUint8List(await f.readAsBytes());
    final desc = await ui.ImageDescriptor.encoded(buffer);
    try {
      if (desc.width > _maxWidth || desc.height > _maxHeight) return false;
      final codec = await desc.instantiateCodec();
      final image = (await codec.getNextFrame()).image;
      final data = await image.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
      image.dispose();
      codec.dispose();
      return data != null && isInk(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
    } finally {
      desc.dispose();
      buffer.dispose();
    }
  }

  /// Renksiz ve çoğu beyaz/saydam mı? Fotoğraflar ve renkli şekiller elenir.
  @visibleForTesting
  static bool isInk(Uint8List rgba) {
    final total = rgba.length ~/ 4;
    if (total == 0) return false;
    var paper = 0, ink = 0, coloured = 0;
    for (var i = 0; i + 3 < rgba.length; i += 4) {
      final a = rgba[i + 3];
      // Saydam pikseller beyaz kâğıt üstünde sayılır.
      int over(int c) => (c * a + 255 * (255 - a)) ~/ 255;
      final r = over(rgba[i]), g = over(rgba[i + 1]), b = over(rgba[i + 2]);
      final hi = r > g ? (r > b ? r : b) : (g > b ? g : b);
      final lo = r < g ? (r < b ? r : b) : (g < b ? g : b);
      if (hi - lo > 32) coloured++;
      if (lo > 230) paper++;
      if (hi < 128) ink++;
    }
    return coloured < total * 0.02 && paper > total * 0.5 && ink > 0;
  }
}
