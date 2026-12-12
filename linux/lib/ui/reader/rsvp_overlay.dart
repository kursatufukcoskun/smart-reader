import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../model/settings.dart';
import '../../reader/epub_reader_model.dart';

/// Hız okuma (RSVP): kelimeler tek tek, sabit bir "odak harfi" (ORP) etrafında gösterilir.
class RsvpOverlay extends StatefulWidget {
  final EpubReaderModel model;
  const RsvpOverlay({super.key, required this.model});

  @override
  State<RsvpOverlay> createState() => _RsvpOverlayState();
}

class _RsvpOverlayState extends State<RsvpOverlay> {
  List<String> _words = [];
  int _i = 0;
  bool _playing = false, _loading = true, _finished = false;
  Timer? _timer;
  int _sinceSave = 0;
  final _focus = FocusNode();

  EpubReaderModel get m => widget.model;
  int get _wpm => context.read<ReaderSettings>().state.rsvpWpm;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final (w, start) = await m.rsvpWords();
    if (!mounted) return;
    setState(() {
      _words = w;
      _i = start;
      _loading = false;
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _focus.dispose();
    super.dispose();
  }

  /// Odak harfinin sırası: kelime uzadıkça sağa kayar.
  static int _orp(String w) {
    final n = w.runes.length;
    if (n <= 1) return 0;
    if (n <= 5) return 1;
    if (n <= 9) return 2;
    if (n <= 13) return 3;
    return 4;
  }

  Duration _delayFor(String w) {
    final base = 60000 / _wpm;
    var f = 1.0;
    final len = w.runes.length;
    if (len > 8) f += 0.25;
    if (len > 12) f += 0.25;
    if (RegExp(r'[.!?…]["”’)]?$').hasMatch(w)) {
      f += 1.2;
    } else if (RegExp(r'[,;:—–]["”’)]?$').hasMatch(w)) {
      f += 0.5;
    }
    return Duration(milliseconds: (base * f).round());
  }

  void _play() {
    if (_words.isEmpty) return;
    if (_finished) {
      _finished = false;
      _i = 0;
    }
    setState(() => _playing = true);
    _schedule();
  }

  void _pause() {
    _timer?.cancel();
    setState(() => _playing = false);
    _persist();
  }

  void _schedule() {
    _timer?.cancel();
    if (!_playing || _i >= _words.length) return;
    _timer = Timer(_delayFor(_words[_i]), _tick);
  }

  Future<void> _tick() async {
    if (!mounted || !_playing) return;
    if (_i + 1 >= _words.length) {
      final next = await m.rsvpNextChapter();
      if (!mounted) return;
      if (next == null || next.isEmpty) {
        setState(() {
          _playing = false;
          _finished = true;
        });
        _persist();
        return;
      }
      setState(() {
        _words = next;
        _i = 0;
      });
      _schedule();
      return;
    }
    setState(() => _i++);
    if (++_sinceSave >= 25) _persist();
    _schedule();
  }

  void _persist() {
    _sinceSave = 0;
    if (_words.isEmpty) return;
    m.rsvpProgress(_i / _words.length);
  }

  void _seek(int delta) {
    setState(() => _i = (_i + delta).clamp(0, _words.isEmpty ? 0 : _words.length - 1));
    if (_playing) _schedule();
  }

  /// Önceki cümlenin başına döner.
  void _prevSentence() {
    var j = (_i - 2).clamp(0, _words.length - 1);
    while (j > 0 && !RegExp(r'[.!?…]["”’)]?$').hasMatch(_words[j - 1])) {
      j--;
    }
    setState(() => _i = j);
    if (_playing) _schedule();
  }

  void _setWpm(int v) {
    context.read<ReaderSettings>().update((s) => s.copyWith(rsvpWpm: v.clamp(100, 1000)));
    if (_playing) _schedule();
    setState(() {});
  }

  void _close() {
    _timer?.cancel();
    m.closeRsvp(_words.isEmpty ? m.scrollFraction : _i / _words.length);
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.watch<ReaderSettings>().state.theme;
    final wpm = context.watch<ReaderSettings>().state.rsvpWpm;
    final fg = theme.text;
    final word = _words.isEmpty ? '' : _words[_i.clamp(0, _words.length - 1)];
    final runes = word.runes.toList();
    final o = runes.isEmpty ? 0 : _orp(word).clamp(0, runes.length - 1);
    final left = String.fromCharCodes(runes.take(o));
    final pivot = runes.isEmpty ? '' : String.fromCharCode(runes[o]);
    final right = String.fromCharCodes(runes.skip(o + 1));
    final style = TextStyle(fontSize: 54, color: fg, fontFamily: 'serif', height: 1.2);
    final remainingMin = _words.isEmpty ? 0.0 : (_words.length - _i) / wpm;
    final ctxStart = (_i - 12).clamp(0, _words.length);
    final ctxEnd = (_i + 14).clamp(0, _words.length);

    return Focus(
      focusNode: _focus,
      autofocus: true,
      onKeyEvent: (_, e) {
        if (e is! KeyDownEvent) return KeyEventResult.ignored;
        final k = e.logicalKey;
        if (k == LogicalKeyboardKey.space) {
          _playing ? _pause() : _play();
        } else if (k == LogicalKeyboardKey.arrowLeft) {
          _seek(-1);
        } else if (k == LogicalKeyboardKey.arrowRight) {
          _seek(1);
        } else if (k == LogicalKeyboardKey.arrowUp) {
          _setWpm(wpm + 25);
        } else if (k == LogicalKeyboardKey.arrowDown) {
          _setWpm(wpm - 25);
        } else if (k == LogicalKeyboardKey.escape) {
          _close();
        } else {
          return KeyEventResult.ignored;
        }
        return KeyEventResult.handled;
      },
      child: Container(
        color: theme.bg,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : Column(children: [
                Align(
                  alignment: Alignment.centerRight,
                  child: Padding(padding: const EdgeInsets.all(8), child: IconButton(tooltip: 'Hız okumadan çık (Esc)', icon: Icon(Icons.close, color: fg), onPressed: _close)),
                ),
                Expanded(
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    SizedBox(
                      height: 100,
                      child: Stack(alignment: Alignment.center, children: [
                        Positioned.fill(child: Align(alignment: Alignment.topCenter, child: Container(width: 2, height: 14, color: Colors.redAccent))),
                        Positioned.fill(child: Align(alignment: Alignment.bottomCenter, child: Container(width: 2, height: 14, color: Colors.redAccent))),
                        Row(children: [
                          Expanded(child: Text(left, textAlign: TextAlign.right, style: style, maxLines: 1, overflow: TextOverflow.clip)),
                          Text(pivot, style: style.copyWith(color: Colors.redAccent, fontWeight: FontWeight.bold)),
                          Expanded(child: Text(right, textAlign: TextAlign.left, style: style, maxLines: 1, overflow: TextOverflow.clip)),
                        ]),
                      ]),
                    ),
                    const SizedBox(height: 28),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 720),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        child: Text.rich(
                          TextSpan(children: [
                            TextSpan(text: '${_words.sublist(ctxStart, _i.clamp(0, _words.length)).join(' ')} '),
                            TextSpan(text: word, style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.redAccent)),
                            TextSpan(text: ' ${_words.sublist((_i + 1).clamp(0, _words.length), ctxEnd).join(' ')}'),
                          ]),
                          textAlign: TextAlign.center,
                          style: TextStyle(color: fg.withValues(alpha: 0.45), fontSize: 15, height: 1.5),
                        ),
                      ),
                    ),
                    if (_finished) Padding(padding: const EdgeInsets.only(top: 20), child: Text('Kitabın sonu 🎉', style: TextStyle(color: fg, fontSize: 18))),
                  ]),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
                  child: Column(children: [
                    Slider(value: _words.isEmpty ? 0 : _i.toDouble(), min: 0, max: (_words.length - 1).clamp(1, 1 << 30).toDouble(), onChanged: (v) => setState(() => _i = v.round()), onChangeEnd: (_) => _persist()),
                    Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      IconButton(tooltip: 'Önceki cümle', icon: Icon(Icons.skip_previous, color: fg), onPressed: _prevSentence),
                      IconButton(tooltip: '10 kelime geri', icon: Icon(Icons.replay_10, color: fg), onPressed: () => _seek(-10)),
                      IconButton.filled(iconSize: 32, tooltip: _playing ? 'Duraklat (Boşluk)' : 'Başlat (Boşluk)', icon: Icon(_playing ? Icons.pause : Icons.play_arrow), onPressed: _playing ? _pause : _play),
                      IconButton(tooltip: '10 kelime ileri', icon: Icon(Icons.forward_10, color: fg), onPressed: () => _seek(10)),
                      const SizedBox(width: 24),
                      IconButton(tooltip: 'Yavaşlat (↓)', icon: Icon(Icons.remove, color: fg), onPressed: () => _setWpm(wpm - 25)),
                      Text('$wpm klm/dk', style: TextStyle(color: fg, fontWeight: FontWeight.w600)),
                      IconButton(tooltip: 'Hızlandır (↑)', icon: Icon(Icons.add, color: fg), onPressed: () => _setWpm(wpm + 25)),
                    ]),
                    Text('Bölümde ~${remainingMin < 1 ? '<1' : remainingMin.round()} dk kaldı · Boşluk: oynat/duraklat · ←/→: kelime · ↑/↓: hız', style: TextStyle(color: fg.withValues(alpha: 0.6), fontSize: 12)),
                  ]),
                ),
              ]),
      ),
    );
  }
}
