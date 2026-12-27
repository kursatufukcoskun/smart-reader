import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:smart_reader/model/book.dart';
import 'package:smart_reader/model/book_cards.dart';
import 'package:smart_reader/model/bookmark.dart';
import 'package:smart_reader/model/highlight.dart';
import 'package:smart_reader/model/journal.dart';
import 'package:smart_reader/model/known_words.dart';
import 'package:smart_reader/model/library_store.dart';
import 'package:smart_reader/model/reading_tracker.dart';
import 'package:smart_reader/model/secrets.dart';
import 'package:smart_reader/model/settings.dart';
import 'package:smart_reader/model/vocab.dart';
import 'package:smart_reader/model/vocab_recall.dart';
import 'package:smart_reader/sync/google_auth.dart';
import 'package:smart_reader/sync/sync_manager.dart';

class _Auth extends GoogleAuth {
  _Auth(super.secrets);
  @override
  bool get isSignedIn => true;
  @override
  Future<String> validAccessToken() async => 'test';
}

/// Bellekte tutulan Drive `appDataFolder`.
class _Drive {
  final files = <String, List<int>>{};

  Future<http.StreamedResponse> handle(http.BaseRequest r, http.ByteStream body) async {
    final path = r.url.path, bytes = await body.toBytes();
    http.StreamedResponse ok(List<int> b, [Map<String, String> h = const {}]) =>
        http.StreamedResponse(Stream.fromIterable([for (var i = 0; i < b.length; i += 1000) b.sublist(i, (i + 1000).clamp(0, b.length))]), 200, contentLength: b.length, headers: h);
    if (r.method == 'GET' && path.endsWith('/files')) {
      return ok(utf8.encode(jsonEncode({'files': [for (final n in files.keys) {'id': n, 'name': n}]})));
    }
    if (r.method == 'GET') return ok(files[Uri.decodeComponent(r.url.pathSegments.last)]!);
    if (r.method == 'PUT') {
      files[r.url.queryParameters['name']!] = bytes;
      return ok(const []);
    }
    if (r.url.queryParameters['uploadType'] == 'resumable') {
      final name = (jsonDecode(utf8.decode(bytes)) as Map)['name'] as String;
      return ok(const [], {'location': 'https://upload.test/put?name=$name'});
    }
    if (r.method == 'PATCH') {
      files[r.url.pathSegments.last] = bytes;
      return ok(const []);
    }
    final parts = utf8.decode(bytes).split('\r\n');
    files[(jsonDecode(parts.firstWhere((l) => l.startsWith('{"name"'))) as Map)['name'] as String] = utf8.encode(parts[parts.length - 2]);
    return ok(const []);
  }
}

(SyncManager, LibraryStore, EncounterStore) _device(Directory dir, String name) {
  final lib = LibraryStore(dir), enc = EncounterStore(dir);
  final sync = SyncManager(
      auth: _Auth(Secrets(dir)),
      library: lib,
      highlights: HighlightStore(dir),
      vocab: VocabStore(dir),
      knownWords: KnownWordStore(dir),
      bookCards: BookCardStore(dir),
      journal: JournalStore(dir),
      encounters: enc,
      bookmarks: BookmarkStore(dir),
      tracker: ReadingTracker(dir, name),
      settings: ReaderSettings(dir),
      dir: dir);
  return (sync, lib, enc);
}

void main() {
  test('senkron: yüzde iki aşamada da ilerler, bitince kalkar; karşılaşmalar öbür cihaza geçer', () async {
    final drive = _Drive();
    final a = Directory.systemTemp.createTempSync('syncA'), b = Directory.systemTemp.createTempSync('syncB');
    await http.runWithClient(() async {
      final (sync, lib, enc) = _device(a, 'a');
      lib.books = [
        for (final id in ['K1', 'K2']) Book(id: id, title: 'Kitap $id', kind: 'pdf', addedAt: '2026-12-01T00:00:00Z')
      ];
      for (final k in lib.books) {
        lib.pdfFile(k)
          ..parent.createSync(recursive: true)
          ..writeAsBytesSync(List.filled(400000, 7));
      }
      enc.record('v1', 'k1', 4);

      final seen = <String>[];
      sync.addListener(() {
        final t = sync.progress?.text;
        if (t != null && (seen.isEmpty || seen.last != t)) seen.add(t);
      });
      await sync.syncNow();
      expect(sync.error, isNull);
      expect(sync.state, SyncState.idle);
      expect(sync.progress, isNull);

      List<int> pct(String p) => [for (final t in seen.where((t) => t.startsWith(p))) int.parse(t.split('%').last)];
      final data = pct('Senkronlanıyor'), books = pct('Kitaplar');
      expect(data, [...data]..sort());
      expect(data.length, greaterThan(8));
      expect(data.last, inInclusiveRange(85, 99));
      expect(books, [...books]..sort());
      expect(books.first, 0);
      expect(books.last, 100);
      expect(books.where((p) => p > 0 && p < 50), isNotEmpty); // dosya içinde de ilerliyor
      expect(drive.files['book-K1.pdf']!.length, 400000);

      final (sync2, lib2, enc2) = _device(b, 'b');
      await sync2.syncNow();
      expect(sync2.error, isNull);
      expect(enc2.items.single.chapters, [4]);
      final parts = <double>[];
      await sync2.downloadBook('K2', onProgress: parts.add);
      expect(parts.last, 1.0);
      expect(parts.length, greaterThan(10));
      expect(lib2.book('K2')!.isRemoteOnly, isFalse);
      await Future<void>.delayed(const Duration(milliseconds: 600)); // bekleyen kayıtlar
    }, () => MockClient.streaming(drive.handle));
    a.deleteSync(recursive: true);
    b.deleteSync(recursive: true);
  });
}
