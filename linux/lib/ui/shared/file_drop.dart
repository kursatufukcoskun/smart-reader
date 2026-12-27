import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

import '../../app/app_state.dart';
import '../../model/book.dart';
import '../open_book.dart';
import 'book_dialogs.dart';

/// Bırakılan `text/uri-list` girdilerini yerel yollara ve web adreslerine ayırır.
({List<String> paths, List<String> urls}) splitDropped(Iterable<String> uris) {
  final paths = <String>[], urls = <String>[];
  for (final raw in uris) {
    final u = Uri.tryParse(raw.trim());
    if (u == null) continue;
    if (u.isScheme('file')) {
      try {
        paths.add(Uri(scheme: 'file', path: u.path).toFilePath(windows: false));
      } catch (_) {}
    } else if (u.isScheme('http') || u.isScheme('https')) {
      urls.add(u.toString());
    }
  }
  return (paths: paths, urls: urls);
}

/// Klasörleri içindeki EPUB/PDF dosyalarına açar; tek tek bırakılan dosyalar olduğu gibi kalır (tür içe aktarırken denetlenir).
Future<List<File>> expandDropped(List<String> paths) async {
  final out = <File>[];
  for (final path in paths) {
    if (await FileSystemEntity.isDirectory(path)) {
      final found = <File>[];
      await for (final e in Directory(path).list(recursive: true, followLinks: false).handleError((_) {})) {
        if (e is File && const ['.epub', '.pdf'].contains(p.extension(e.path).toLowerCase())) found.add(e);
      }
      out.addAll(found..sort((a, b) => a.path.compareTo(b.path)));
    } else {
      out.add(File(path));
    }
  }
  return out;
}

/// Pencerenin herhangi bir yerine bırakılan EPUB/PDF dosyalarını (klasör ve web bağlantısı da olur) kitaplığa ekler.
/// Sürükleme olaylarını GTK tarafı gönderir (linux/runner/my_application.cc).
class FileDropHost extends StatefulWidget {
  final GlobalKey<NavigatorState> navigatorKey;
  final Widget child;
  const FileDropHost({super.key, required this.navigatorKey, required this.child});

  @override
  State<FileDropHost> createState() => _FileDropHostState();
}

class _FileDropHostState extends State<FileDropHost> {
  static const _channel = MethodChannel('smart_reader/file_drop');
  bool _hover = false, _busy = false;
  int _done = 0, _total = 0;

  @override
  void initState() {
    super.initState();
    _channel.setMethodCallHandler(_onCall);
  }

  @override
  void dispose() {
    _channel.setMethodCallHandler(null);
    super.dispose();
  }

  Future<void> _onCall(MethodCall call) async {
    switch (call.method) {
      case 'enter':
        if (!_hover) setState(() => _hover = true);
      case 'leave':
        if (_hover) setState(() => _hover = false);
      case 'drop':
        setState(() => _hover = false);
        await _import([for (final u in (call.arguments as List? ?? [])) '$u']);
    }
  }

  Future<void> _import(List<String> uris) async {
    final app = context.read<AppState>();
    final messenger = ScaffoldMessenger.of(context);
    if (_busy) {
      messenger.showSnackBar(const SnackBar(content: Text('Önceki kitaplar ekleniyor; bitince yeniden bırak.')));
      return;
    }
    setState(() {
      _busy = true;
      _done = 0;
      _total = 0;
    });
    final added = <Book>[], errors = <String>[];
    try {
      final dropped = splitDropped(uris);
      final files = await expandDropped(dropped.paths);
      final total = files.length + dropped.urls.length;
      if (total == 0) {
        messenger.showSnackBar(const SnackBar(content: Text('Eklenecek EPUB ya da PDF bulunamadı.')));
        return;
      }
      if (total > 20 && !await _confirm(total)) return;
      if (mounted) setState(() => _total = total);
      Future<void> one(String name, Future<Book> Function() run) async {
        try {
          added.add(await run());
        } catch (e) {
          errors.add('$name: $e');
        }
        if (mounted) setState(() => _done++);
      }

      for (final f in files) {
        await one(p.basename(f.path), () => app.library.importFile(f));
      }
      for (final u in dropped.urls) {
        await one(u, () => app.importArticle(u));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (added.isNotEmpty) {
      final nav = widget.navigatorKey.currentState;
      // Okuyucu açıkken üstüne ikinci bir okuyucu açma
      final canOpen = added.length == 1 && nav != null && !nav.canPop();
      messenger.showSnackBar(SnackBar(
        persist: false, // eylemli bildirim de kendiliğinden kapansın
        content: Text(added.length == 1 ? '“${added.single.title}” kitaplığa eklendi' : '${added.length} kitap kitaplığa eklendi'),
        action: canOpen
            ? SnackBarAction(
                label: 'Aç',
                onPressed: () {
                  final ctx = widget.navigatorKey.currentContext;
                  if (ctx != null) openBook(ctx, added.single.id);
                })
            : null,
      ));
    }
    final ctx = widget.navigatorKey.currentContext;
    if (errors.isNotEmpty && ctx != null && ctx.mounted) {
      final shown = errors.take(12).join('\n');
      await showInfoDialog(ctx, 'Eklenemeyenler', errors.length > 12 ? '$shown\n… ve ${errors.length - 12} dosya daha' : shown);
    }
  }

  Future<bool> _confirm(int n) async {
    final ctx = widget.navigatorKey.currentContext;
    if (ctx == null) return false;
    return await showDialog<bool>(
          context: ctx,
          builder: (c) => AlertDialog(
            title: Text('$n dosya eklensin mi?'),
            content: const Text('Bıraktığın klasörlerde bulunan tüm EPUB ve PDF dosyaları kitaplığa kopyalanacak.'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Vazgeç')),
              FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Ekle')),
            ],
          ),
        ) ??
        false;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Stack(children: [
      widget.child,
      if (_hover)
        Positioned.fill(
          child: IgnorePointer(
            child: Container(
              color: scheme.surface.withValues(alpha: 0.82),
              padding: const EdgeInsets.all(24),
              child: DecoratedBox(
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), border: Border.all(color: scheme.primary, width: 3)),
                child: Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.library_add_outlined, size: 64, color: scheme.primary),
                    const SizedBox(height: 12),
                    Text('Kitaplığa eklemek için bırak', style: Theme.of(context).textTheme.headlineSmall),
                    const SizedBox(height: 4),
                    Text('EPUB, PDF, klasör ya da web bağlantısı', style: Theme.of(context).textTheme.bodyMedium),
                  ]),
                ),
              ),
            ),
          ),
        ),
      if (_busy && _total > 0)
        Positioned(
          left: 0,
          right: 0,
          top: 12,
          child: IgnorePointer(
            child: Center(
              child: Material(
                elevation: 6,
                borderRadius: BorderRadius.circular(20),
                color: scheme.surfaceContainerHigh,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                    const SizedBox(width: 12),
                    Text('Kitaplar ekleniyor ($_done/$_total)'),
                  ]),
                ),
              ),
            ),
          ),
        ),
    ]);
  }
}
