import 'dart:io';

import 'package:flutter/material.dart';

import '../../model/enums.dart';

/// Telaffuz 🔊: sistemde kurulu bir TTS (speech-dispatcher `spd-say` ya da `espeak-ng`) ile okur.
class Speaker {
  static Process? _p;

  static Future<bool> speak(String text, {String? lang}) async {
    await stop();
    for (final cmd in [
      ['spd-say', '-w', if (lang != null) ...['-l', lang], text],
      ['espeak-ng', if (lang != null) ...['-v', lang], text],
    ]) {
      try {
        _p = await Process.start(cmd.first, cmd.sublist(1));
        return true;
      } catch (_) {}
    }
    return false;
  }

  static Future<void> stop() async {
    _p?.kill();
    _p = null;
  }
}

class PronounceButton extends StatelessWidget {
  final String word, paragraph;
  const PronounceButton(this.word, this.paragraph, {super.key});

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: 'Telaffuz',
        icon: const Icon(Icons.volume_up_outlined),
        onPressed: () async {
          final messenger = ScaffoldMessenger.of(context);
          final lang = _guess('$word $paragraph');
          final ok = await Speaker.speak(word, lang: lang);
          if (!ok) messenger.showSnackBar(const SnackBar(content: Text('Sesli okuma için `speech-dispatcher` ya da `espeak-ng` kurulu olmalı.')));
        },
      );

  /// Çok hafif dil tahmini (yazı sistemi + Türkçe harfler); emin değilse İngilizce.
  static String? _guess(String text) {
    if (RegExp(r'[Ѐ-ӿ]').hasMatch(text)) return 'ru';
    if (RegExp(r'[぀-ヿ]').hasMatch(text)) return 'ja';
    if (RegExp(r'[가-힯]').hasMatch(text)) return 'ko';
    if (RegExp(r'[一-鿿]').hasMatch(text)) return 'zh';
    if (RegExp(r'[؀-ۿ]').hasMatch(text)) return 'ar';
    if (RegExp('[ğışİĞŞ]').hasMatch(text)) return 'tr';
    final t = LanguageState.target;
    return t == TargetLanguage.en ? 'tr' : 'en';
  }
}
