import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../model/enums.dart';

enum QuoteTemplate {
  classic('Klasik (okuma temam)'),
  minimal('Minimal'),
  gradient('Gradyan'),
  paper('Kâğıt'),
  night('Gece'),
  poster('Poster');

  final String title;
  const QuoteTemplate(this.title);
}

enum QuoteFormat {
  square('Kare 1:1', 1080, 1080),
  portrait('Dikey 4:5', 1080, 1350),
  story('Hikâye 9:16', 1080, 1920),
  landscape('Yatay 1.91:1', 1200, 630);

  final String title;
  final int width, minHeight;
  const QuoteFormat(this.title, this.width, this.minHeight);

  /// Kare ve sabit oranlı biçimlerde yükseklik sabittir; kare/klasik gibi serbest uzayabilenler için null.
  bool get fixed => this != QuoteFormat.square;
}

enum QuoteFont {
  serif('Serif', 'serif'),
  sans('Sans', 'sans-serif'),
  mono('Mono', 'monospace');

  final String title, family;
  const QuoteFont(this.title, this.family);
}

class QuoteCardOptions {
  final QuoteTemplate template;
  final QuoteFormat format;
  final QuoteFont font;
  final bool showNote, showCover;
  const QuoteCardOptions({this.template = QuoteTemplate.classic, this.format = QuoteFormat.square, this.font = QuoteFont.serif, this.showNote = false, this.showCover = false});

  QuoteCardOptions copyWith({QuoteTemplate? template, QuoteFormat? format, QuoteFont? font, bool? showNote, bool? showCover}) => QuoteCardOptions(
        template: template ?? this.template,
        format: format ?? this.format,
        font: font ?? this.font,
        showNote: showNote ?? this.showNote,
        showCover: showCover ?? this.showCover,
      );
}

class _Palette {
  final Color bg, fg, accent;
  final Color? bg2;
  const _Palette(this.bg, this.fg, this.accent, [this.bg2]);
}

/// Vurguyu paylaşmak için alıntı kartı: şablon, boyut, yazı tipi, not ve kapak seçenekleriyle PNG üretir.
class QuoteCard {
  static _Palette _palette(QuoteTemplate t, ReaderTheme theme) {
    Color hex(String h) => Color(0xFF000000 | int.parse(h.substring(1), radix: 16));
    switch (t) {
      case QuoteTemplate.classic:
        return _Palette(theme.bg, theme.text, hex(theme.translationHex));
      case QuoteTemplate.minimal:
        return const _Palette(Color(0xFFFFFFFF), Color(0xFF111111), Color(0xFF111111));
      case QuoteTemplate.gradient:
        return const _Palette(Color(0xFF4F46E5), Color(0xFFFFFFFF), Color(0xFFFDE68A), Color(0xFFDB2777));
      case QuoteTemplate.paper:
        return const _Palette(Color(0xFFF3EAD7), Color(0xFF3B2F1E), Color(0xFF8A4B08));
      case QuoteTemplate.night:
        return const _Palette(Color(0xFF0B0D12), Color(0xFFE8E6E1), Color(0xFFE0B65A));
      case QuoteTemplate.poster:
        return const _Palette(Color(0xFFFFD60A), Color(0xFF111111), Color(0xFF111111));
    }
  }

  static TextPainter _tp(String text, TextStyle style, double maxWidth, {int? maxLines, TextAlign align = TextAlign.left}) =>
      TextPainter(text: TextSpan(text: text, style: style), textDirection: TextDirection.ltr, textAlign: align, maxLines: maxLines, ellipsis: '…')..layout(maxWidth: maxWidth);

  static Future<Uint8List> render(
    String text,
    String title,
    String author,
    ReaderTheme readerTheme, {
    QuoteCardOptions options = const QuoteCardOptions(),
    String note = '',
    Uint8List? coverBytes,
  }) async {
    final pal = _palette(options.template, readerTheme);
    final f = options.format;
    final w = f.width.toDouble();
    final pad = w * 0.083;
    final family = options.font.family;
    final poster = options.template == QuoteTemplate.poster;
    final align = poster ? TextAlign.left : TextAlign.left;
    final quote = poster ? text.toUpperCase() : text;

    // Kapak (isteğe bağlı)
    ui.Image? cover;
    if (options.showCover && coverBytes != null) {
      try {
        cover = (await (await ui.instantiateImageCodec(coverBytes, targetWidth: 240)).getNextFrame()).image;
      } catch (_) {}
    }

    final footerH = 150.0;
    final noteStyle = TextStyle(color: pal.fg.withValues(alpha: 0.75), fontSize: 34, fontFamily: family, fontStyle: FontStyle.italic, height: 1.3);
    final notePainter = (options.showNote && note.trim().isNotEmpty) ? _tp('✎ ${note.trim()}', noteStyle, w - 2 * pad, maxLines: 4) : null;
    final noteH = notePainter == null ? 0.0 : notePainter.height + 40;
    final markH = options.template == QuoteTemplate.minimal || poster ? 0.0 : 150.0;

    // Sabit oranlı biçimlerde metin sığana kadar yazıyı küçült; kare/klasikte yükseklik uzayabilir.
    double size = quote.length < 120 ? 68 : (quote.length < 260 ? 56 : 46);
    if (poster) size += 8;
    TextPainter body;
    double h;
    if (f.fixed) {
      h = f.minHeight.toDouble();
      final avail = h - 2 * pad - footerH - markH - noteH;
      body = _tp(quote, TextStyle(color: pal.fg, fontSize: size, fontFamily: family, height: 1.25, fontWeight: poster ? FontWeight.w800 : FontWeight.normal), w - 2 * pad, align: align);
      while (body.height > avail && size > 22) {
        size -= 2;
        body = _tp(quote, TextStyle(color: pal.fg, fontSize: size, fontFamily: family, height: 1.25, fontWeight: poster ? FontWeight.w800 : FontWeight.normal), w - 2 * pad, align: align);
      }
    } else {
      body = _tp(quote, TextStyle(color: pal.fg, fontSize: size, fontFamily: family, height: 1.25, fontWeight: poster ? FontWeight.w800 : FontWeight.normal), w - 2 * pad, align: align);
      h = math.max(f.minHeight.toDouble(), pad + markH + body.height + noteH + 60 + footerH + pad);
    }

    final titleP = _tp(title.length > 52 ? '${title.substring(0, 51)}…' : title, TextStyle(color: pal.fg, fontSize: 36, fontFamily: family, fontWeight: FontWeight.bold), w - 2 * pad - (cover != null ? 120 : 0), maxLines: 2);
    final authorP = _tp(author.length > 48 ? author.substring(0, 48) : author, TextStyle(color: pal.fg.withValues(alpha: 0.7), fontSize: 30, fontFamily: family), w - 2 * pad - (cover != null ? 120 : 0), maxLines: 1);

    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    final rect = Rect.fromLTWH(0, 0, w, h);
    if (pal.bg2 != null) {
      c.drawRect(rect, Paint()..shader = ui.Gradient.linear(Offset.zero, Offset(w, h), [pal.bg, pal.bg2!]));
    } else {
      c.drawRect(rect, Paint()..color = pal.bg);
    }
    if (options.template == QuoteTemplate.paper) {
      c.drawRect(rect.deflate(28), Paint()
        ..color = pal.accent.withValues(alpha: 0.45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3);
    }
    var y = pad;
    if (markH > 0) {
      final mark = _tp('“', TextStyle(color: pal.accent, fontSize: 220, fontFamily: family, fontWeight: FontWeight.bold), w);
      mark.paint(c, Offset(pad, y - 40));
      y += markH - 40;
    }
    // Sabit biçimde metni dikey ortala
    if (f.fixed) {
      final avail = h - 2 * pad - footerH - markH - noteH;
      y += math.max(0, (avail - body.height) / 2);
    }
    body.paint(c, Offset(pad, y));
    y += body.height;
    notePainter?.paint(c, Offset(pad, y + 28));

    final footerTop = h - pad - footerH + 30;
    c.drawRect(Rect.fromLTWH(pad, footerTop, 80, 5), Paint()..color = pal.accent);
    var tx = pad;
    if (cover != null) {
      final ch = 110.0, cw = ch * cover.width / cover.height;
      final dst = Rect.fromLTWH(pad, footerTop + 18, cw, ch);
      c.drawImageRect(cover, Rect.fromLTWH(0, 0, cover.width.toDouble(), cover.height.toDouble()), dst, Paint());
      tx = pad + cw + 20;
    }
    titleP.paint(c, Offset(tx, footerTop + 18));
    if (author.isNotEmpty) authorP.paint(c, Offset(tx, footerTop + 18 + titleP.height + 6));

    final img = await rec.endRecording().toImage(w.toInt(), h.toInt());
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  }

  static Future<Directory> _outDir() async => await getDownloadsDirectory() ?? await getApplicationDocumentsDirectory();

  static Future<File> saveBytes(Uint8List bytes, {String? name, Directory? dir}) async {
    final d = dir ?? await _outDir();
    await d.create(recursive: true);
    final f = File(p.join(d.path, name ?? 'alinti-${DateTime.now().millisecondsSinceEpoch}.png'));
    await f.writeAsBytes(bytes);
    return f;
  }

  /// PNG'yi panoya görsel olarak kopyalar (`wl-copy` ya da `xclip` gerekir).
  static Future<bool> copyToClipboard(Uint8List bytes) async {
    for (final cmd in const [
      ['wl-copy', '--type', 'image/png'],
      ['xclip', '-selection', 'clipboard', '-t', 'image/png', '-i'],
    ]) {
      try {
        final pr = await Process.start(cmd.first, cmd.sublist(1));
        pr.stdin.add(bytes);
        await pr.stdin.close();
        if (await pr.exitCode == 0) return true;
      } catch (_) {}
    }
    return false;
  }

  /// Seçenekler penceresiyle tek bir kart (önizlemeli).
  static Future<void> show(BuildContext context, {required String text, required String title, required String author, String note = '', File? cover, required ReaderTheme theme}) =>
      showDialog<void>(context: context, builder: (_) => QuoteCardDialog(items: [QuoteItem(text, title, author, note, cover)], theme: theme));

  /// Eski API: varsayılan seçeneklerle doğrudan kaydeder.
  static Future<void> save(BuildContext context, String text, String title, String author, ReaderTheme theme) => show(context, text: text, title: title, author: author, theme: theme);
}

class QuoteItem {
  final String text, title, author, note;
  final File? cover;
  const QuoteItem(this.text, this.title, this.author, this.note, this.cover);
}

/// Alıntı kartı seçenekleri + canlı önizleme; birden çok vurgu için toplu dışa aktarma.
class QuoteCardDialog extends StatefulWidget {
  final List<QuoteItem> items;
  final ReaderTheme theme;
  const QuoteCardDialog({super.key, required this.items, required this.theme});

  @override
  State<QuoteCardDialog> createState() => _QuoteCardDialogState();
}

class _QuoteCardDialogState extends State<QuoteCardDialog> {
  QuoteCardOptions _o = const QuoteCardOptions();
  Uint8List? _preview;
  Timer? _debounce;
  bool _busy = false;
  String? _msg;
  int _gen = 0;

  @override
  void initState() {
    super.initState();
    _renderPreview();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  Future<Uint8List> _renderItem(QuoteItem it) async => QuoteCard.render(it.text, it.title, it.author, widget.theme,
      options: _o, note: it.note, coverBytes: it.cover != null && it.cover!.existsSync() ? await it.cover!.readAsBytes() : null);

  void _renderPreview() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 150), () async {
      final gen = ++_gen;
      final b = await _renderItem(widget.items.first);
      if (mounted && gen == _gen) setState(() => _preview = b);
    });
  }

  void _set(QuoteCardOptions o) {
    setState(() => _o = o);
    _renderPreview();
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _msg = null;
    });
    try {
      if (widget.items.length == 1) {
        final f = await QuoteCard.saveBytes(_preview ?? await _renderItem(widget.items.first));
        _msg = 'Kaydedildi: ${f.path}';
      } else {
        final base = await getDownloadsDirectory() ?? await getApplicationDocumentsDirectory();
        final dir = Directory(p.join(base.path, 'alinti-kartlari-${DateTime.now().millisecondsSinceEpoch}'));
        var n = 0;
        for (final it in widget.items) {
          n++;
          await QuoteCard.saveBytes(await _renderItem(it), name: 'alinti-${n.toString().padLeft(2, '0')}.png', dir: dir);
        }
        _msg = '${widget.items.length} kart kaydedildi: ${dir.path}';
      }
    } catch (e) {
      _msg = 'Kart oluşturulamadı: $e';
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _copy() async {
    final ok = await QuoteCard.copyToClipboard(_preview ?? await _renderItem(widget.items.first));
    if (mounted) setState(() => _msg = ok ? 'Panoya kopyalandı' : 'Panoya kopyalamak için `wl-copy` ya da `xclip` gerekir.');
  }

  @override
  Widget build(BuildContext context) {
    Widget chips<T>(List<T> v, T cur, String Function(T) t, ValueChanged<T> f) => Wrap(spacing: 8, runSpacing: 4, children: [for (final e in v) ChoiceChip(label: Text(t(e)), selected: e == cur, onSelected: (_) => f(e))]);
    final multi = widget.items.length > 1;
    return AlertDialog(
      title: Text(multi ? 'Alıntı kartları (${widget.items.length})' : 'Alıntı kartı'),
      content: SizedBox(
        width: 860,
        height: 560,
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            flex: 5,
            child: Container(
              alignment: Alignment.center,
              color: Colors.black12,
              child: _preview == null ? const CircularProgressIndicator() : Image.memory(_preview!, fit: BoxFit.contain, gaplessPlayback: true),
            ),
          ),
          const SizedBox(width: 20),
          Expanded(
            flex: 4,
            child: ListView(children: [
              Text('Şablon', style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 6),
              chips<QuoteTemplate>(QuoteTemplate.values, _o.template, (e) => e.title, (v) => _set(_o.copyWith(template: v))),
              const SizedBox(height: 14),
              Text('Boyut', style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 6),
              chips<QuoteFormat>(QuoteFormat.values, _o.format, (e) => e.title, (v) => _set(_o.copyWith(format: v))),
              const SizedBox(height: 14),
              Text('Yazı tipi', style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 6),
              chips<QuoteFont>(QuoteFont.values, _o.font, (e) => e.title, (v) => _set(_o.copyWith(font: v))),
              SwitchListTile(dense: true, contentPadding: EdgeInsets.zero, title: const Text('Notumu ekle'), value: _o.showNote, onChanged: (v) => _set(_o.copyWith(showNote: v))),
              SwitchListTile(dense: true, contentPadding: EdgeInsets.zero, title: const Text('Kitap kapağını ekle'), value: _o.showCover, onChanged: (v) => _set(_o.copyWith(showCover: v))),
              if (_msg != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_msg!, style: Theme.of(context).textTheme.bodySmall)),
            ]),
          ),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Kapat')),
        if (!multi) TextButton(onPressed: _busy ? null : _copy, child: const Text('Panoya kopyala')),
        FilledButton(onPressed: _busy ? null : _save, child: Text(multi ? 'Hepsini kaydet' : 'PNG olarak kaydet')),
      ],
    );
  }
}
