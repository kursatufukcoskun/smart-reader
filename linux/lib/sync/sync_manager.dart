import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../core/iso_date.dart';
import '../core/json_file.dart';
import '../epub/epub_zip.dart';
import '../model/book_cards.dart';
import '../model/bookmark.dart';
import '../model/enums.dart';
import '../model/highlight.dart';
import '../model/journal.dart';
import '../model/known_words.dart';
import '../model/library_store.dart';
import '../model/reading_tracker.dart';
import '../model/settings.dart';
import '../model/synced_store.dart';
import '../model/vocab.dart';
import '../model/vocab_recall.dart';
import 'drive_client.dart';
import 'google_auth.dart';
import 'sync_progress.dart';

enum SyncState { signedOut, idle, syncing, error }

/// Google Drive `appDataFolder` ile senkron (bkz. SYNC.md). Android SyncManager'ın karşılığı.
class SyncManager extends ChangeNotifier {
  final GoogleAuth auth;
  final DriveClient drive;
  final LibraryStore library;
  final HighlightStore highlights;
  final VocabStore vocab;
  final KnownWordStore knownWords;
  final BookCardStore bookCards;
  final JournalStore journal;
  final EncounterStore encounters;
  final BookmarkStore bookmarks;
  final ReadingTracker tracker;
  final ReaderSettings settings;
  final Directory dir;

  /// Bu cihazın insan okunur adı (progress.json `device`).
  String deviceLabel;

  SyncState state = SyncState.signedOut;
  String? error;
  String? lastSync;
  String? transferNote;

  /// Süren senkronun/aktarımın yüzdesi; iş yoksa null.
  SyncProgress? progress;

  bool _busy = false, _transferring = false, _pendingResync = false;
  Timer? _debounce;

  SyncManager({
    required this.auth,
    required this.library,
    required this.highlights,
    required this.vocab,
    required this.knownWords,
    required this.bookCards,
    required this.journal,
    required this.encounters,
    required this.bookmarks,
    required this.tracker,
    required this.settings,
    required this.dir,
    this.deviceLabel = 'Linux',
  }) : drive = DriveClient(auth) {
    state = auth.isSignedIn ? SyncState.idle : SyncState.signedOut;
    auth.addListener(() {
      if (auth.isSignedIn && state == SyncState.signedOut) {
        state = SyncState.idle;
        notifyListeners();
        syncSoon();
      } else if (!auth.isSignedIn && state != SyncState.signedOut) {
        state = SyncState.signedOut;
        notifyListeners();
      }
    });
    settings.onSettingsChanged = syncSoon;
    highlights.onChanged = syncSoon;
    vocab.onChanged = syncSoon;
    knownWords.onChanged = syncSoon;
    bookCards.onChanged = syncSoon;
    journal.onChanged = syncSoon;
    encounters.onChanged = syncSoon;
    bookmarks.onChanged = syncSoon;
    library.onChanged = syncSoon;
    JsonFile(File(p.join(dir.path, 'sync-state.json'))).read().then((j) {
      if (j is Map) {
        lastSync = j['lastSync'] as String?;
        notifyListeners();
      }
    });
  }

  /// Değişikliklerden kısa süre sonra (art arda değişiklikleri toplayarak) senkron başlatır.
  void syncSoon() {
    if (!auth.isSignedIn) return;
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 2), () => syncNow());
  }

  void _set(SyncState s, {String? err}) {
    state = s;
    error = err;
    notifyListeners();
  }

  void _progress(SyncProgress? p) {
    // Yalnızca görünen metin değişince bildir (her veri parçasında arayüzü yeniden çizme).
    if (p?.text == progress?.text) return;
    progress = p;
    notifyListeners();
  }

  /// Ek tur gerekirse (`_pendingResync`) yüzde geri gitmez.
  void _dataStep(int done, int total) {
    final p = SyncProgress.data(done, total);
    if (_transferring) return;
    if (progress == null || p.fraction > progress!.fraction) _progress(p);
  }

  Future<T?> _fetch<T>(String name, Map<String, String> files, T Function(Map<String, dynamic>) parse, void Function(String?) raw) async {
    final id = files[name];
    if (id == null) {
      raw(null);
      return null;
    }
    final text = await drive.download(id);
    raw(text);
    try {
      return parse(jsonDecode(text) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  Future<void> _push(Object value, String name, Map<String, String> files, String? remoteRaw) async {
    final payload = canonicalJson(value);
    if (remoteRaw != null) {
      if (payload == remoteRaw) return;
      try {
        if (canonicalJson(jsonDecode(remoteRaw)) == payload) return;
      } catch (_) {}
    }
    await drive.uploadJson(name, files[name], payload);
  }

  Future<void> _syncItems<T extends Syncable>({
    required String name,
    required Map<String, String> files,
    required SyncedStore<T> store,
    required T Function(Map<String, dynamic>) fromJson,
  }) async {
    String? raw;
    final remote = await _fetch<Map<String, dynamic>>(name, files, (j) => j, (r) => raw = r);
    final remoteItems = <T>[
      for (final e in (remote?['items'] as List? ?? [])) fromJson(e as Map<String, dynamic>),
    ];
    final remoteDeleted = {for (final e in ((remote?['deleted'] as Map?) ?? {}).entries) '${e.key}': '${e.value}'};
    final (items, del) = SyncMerge.items<T>(
      local: store.items,
      remote: remoteItems,
      localDeleted: store.deleted,
      remoteDeleted: remoteDeleted,
      idOf: (e) => e.id,
      stampOf: (e) => e.stamp,
    );
    store.replaceFromSync(items, del);
    await _push({'version': 1, 'items': items.map((e) => e.toJson()).toList(), 'deleted': del}, name, files, raw);
  }

  Future<void> syncNow() async {
    if (!auth.isSignedIn) return;
    // Bir senkron sürerken yeni istek gelirse bitince bir tur daha yapılır.
    if (_busy) {
      _pendingResync = true;
      return;
    }
    _busy = true;
    // Kitap aktarımı sürüyorsa onun yüzdesi görünmeye devam eder.
    if (!_transferring) progress = SyncProgress.data(0, 1);
    _set(SyncState.syncing);
    var files = <String, String>{};
    try {
      do {
        _pendingResync = false;
        files = await drive.listFiles();

        final steps = <Future<void> Function()>[
          () => _syncItems<Highlight>(name: 'highlights.json', files: files, store: highlights, fromJson: Highlight.fromJson),
          () => _syncItems<VocabEntry>(name: 'vocab.json', files: files, store: vocab, fromJson: VocabEntry.fromJson),
          () => _syncItems<KnownWord>(name: 'known-words.json', files: files, store: knownWords, fromJson: KnownWord.fromJson),
          () => _syncItems<BookCard>(name: 'bookcards.json', files: files, store: bookCards, fromJson: BookCard.fromJson),
          () => _syncItems<JournalEntry>(name: 'journal.json', files: files, store: journal, fromJson: JournalEntry.fromJson),
          () => _syncItems<VocabEncounter>(name: 'encounters.json', files: files, store: encounters, fromJson: VocabEncounter.fromJson),
          () => _syncItems<Bookmark>(name: 'bookmarks.json', files: files, store: bookmarks, fromJson: Bookmark.fromJson),
          () => _syncLibrary(files),
          () => _syncProgress(files),
          () => _syncReadingLog(files),
          () => _syncSettings(files),
        ];
        for (var i = 0; i < steps.length; i++) {
          _dataStep(i + 1, steps.length + 1);
          await steps[i]();
        }
      } while (_pendingResync);

      lastSync = IsoDate.now();
      await JsonFile(File(p.join(dir.path, 'sync-state.json'))).write({'lastSync': lastSync});
      if (!_transferring) progress = null;
      _set(SyncState.idle);
    } catch (e) {
      _busy = false;
      if (!_transferring) progress = null;
      _set(SyncState.error, err: '$e');
      return;
    }
    _busy = false;

    // Büyük dosya aktarımları ayrı çalışır; sürerken vurgu/ilerleme senkronu engellenmez.
    if (_transferring) return;
    _transferring = true;
    try {
      await _syncBookFiles(files);
    } catch (e) {
      _set(SyncState.error, err: '$e');
    } finally {
      _transferring = false;
      transferNote = null;
      progress = null;
      notifyListeners();
    }
  }

  Future<void> _syncLibrary(Map<String, String> files) async {
    const name = 'library.json';
    String? raw;
    final remote = await _fetch<Map<String, dynamic>>(name, files, (j) => j, (r) => raw = r);
    final remoteItems = [for (final e in (remote?['items'] as List? ?? [])) Map<String, dynamic>.from(e as Map)];
    final remoteDeleted = {for (final e in ((remote?['deleted'] as Map?) ?? {}).entries) '${e.key}': '${e.value}'};
    final (items, del) = SyncMerge.items<Map<String, dynamic>>(
      local: library.books.map((b) => b.toSyncEntry()).toList(),
      remote: remoteItems,
      localDeleted: library.deleted,
      remoteDeleted: remoteDeleted,
      idOf: (e) => e['id'] as String,
      stampOf: (e) => IsoDate.parse(e['updatedAt'] as String?),
    );
    await library.applyRemoteLibrary(items, del);
    await _push({'version': 1, 'items': items, 'deleted': del}, name, files, raw);
  }

  Future<void> _syncProgress(Map<String, String> files) async {
    const name = 'progress.json';
    String? raw;
    final remote = await _fetch<Map<String, dynamic>>(name, files, (j) => j, (r) => raw = r);
    final merged = <String, Map<String, dynamic>>{
      for (final e in ((remote?['books'] as Map?) ?? {}).entries) '${e.key}'.toUpperCase(): Map<String, dynamic>.from(e.value as Map),
    };
    for (final b in library.books) {
      final key = b.id.toUpperCase();
      final localStamp = IsoDate.tryParse(b.progressUpdatedAt) ?? IsoDate.epoch;
      final r = merged[key];
      final remoteStamp = r == null ? null : IsoDate.parse(r['updatedAt'] as String?);
      if (r != null && remoteStamp != null && remoteStamp.isAfter(localStamp)) {
        final pos = (r['position'] as num).toInt();
        final frac = (r['scrollFraction'] as num).toDouble();
        // Bu cihazda hiç okunmadıysa ya da fark önemsizse sessizce uygula; aksi halde sor.
        if (b.progressUpdatedAt == null || !library.isSignificant(b, pos, frac)) {
          library.clearRemoteOffer(b.id);
          library.applyRemoteProgress(b.id, pos, frac, r['updatedAt'] as String);
        } else {
          library.offerRemoteProgress(
              b.id,
              RemoteProgressOffer(pos, frac, (r['progress'] as num?)?.toDouble() ?? 0, r['updatedAt'] as String,
                  device: r['device'] as String?, snippet: r['snippet'] as String?));
        }
      } else {
        library.clearRemoteOffer(b.id);
        if (b.progressUpdatedAt != null && !(r != null && remoteStamp == localStamp)) {
          merged[key] = {
            'position': b.position,
            'scrollFraction': b.scrollFraction,
            'progress': b.progress,
            'updatedAt': b.progressUpdatedAt,
            'device': deviceLabel,
            if (b.snippet != null) 'snippet': b.snippet,
          };
        }
      }
    }
    await _push({'version': 1, 'books': merged}, name, files, raw);
  }

  Future<void> _syncReadingLog(Map<String, String> files) async {
    const name = 'reading-log.json';
    String? raw;
    final remote = await _fetch<Map<String, dynamic>>(name, files, (j) => j, (r) => raw = r);
    final entries = [for (final e in (remote?['entries'] as List? ?? [])) ReadingEntry.fromJson(e as Map<String, dynamic>)];
    final merged = tracker.mergeRemote(entries)..sort((a, b) => a.id.compareTo(b.id));
    await _push({'version': 1, 'entries': merged.map((e) => e.toJson()).toList()}, name, files, raw);
  }

  Future<void> _syncSettings(Map<String, String> files) async {
    const name = 'settings.json';
    String? raw;
    final remote = await _fetch<Map<String, dynamic>>(name, files, (j) => j, (r) => raw = r);
    final localStamp = IsoDate.tryParse(settings.settingsStamp) ?? IsoDate.epoch;
    final remoteStamp = remote == null ? null : IsoDate.parse(remote['updatedAt'] as String?);
    if (remote != null && remoteStamp != null && remoteStamp.isAfter(localStamp)) {
      // Yalnızca vurgu rengi uygulanır; okuma görünümü cihaza özeldir.
      settings.applyFromRemote(remote['updatedAt'] as String, (cur) => cur.copyWith(highlightColor: HighlightColor.from(remote['highlightColor'] as String?)));
    } else if (localStamp.isAfter(IsoDate.epoch) && (remoteStamp == null || localStamp.isAfter(remoteStamp))) {
      final s = settings.state;
      await _push({
        'version': 1,
        'updatedAt': settings.settingsStamp ?? IsoDate.now(),
        'theme': s.theme.name,
        'font': s.font.name,
        'fontScale': s.fontScale,
        'lineHeight': s.lineHeight,
        'margin': s.margin,
        'readingMode': s.readingMode.name,
        'columns': s.columns.name,
        'warmth': s.warmth,
        'edgeTap': s.edgeTap,
        'highlightColor': s.highlightColor.name,
      }, name, files, raw);
    }
  }

  /// Kitap ve kapak dosyalarını yükler/indirir; her yerden silinenleri Drive'dan kaldırır.
  Future<void> _syncBookFiles(Map<String, String> files) async {
    for (final id in library.deleted.keys) {
      for (final kind in const ['epub', 'pdf']) {
        final f = files[LibraryStore.driveBookName(id, kind)];
        if (f != null) await drive.delete(f);
      }
      final c = files[LibraryStore.driveCoverName(id)];
      if (c != null) await drive.delete(c);
    }
    final local = library.books.where((b) => !b.isRemoteOnly).toList();
    final pending = local.where((b) => files[LibraryStore.driveBookName(b.id, b.kind)] == null).length;
    var sent = 0;
    for (final b in local) {
      final name = LibraryStore.driveBookName(b.id, b.kind);
      if (files[name] == null) {
        final index = sent++;
        _progress(SyncProgress.books(index, pending, 0));
        File? tmp;
        try {
          File? file;
          String mime;
          if (b.isEpub) {
            transferNote = 'Yükleniyor: ${b.title}';
            notifyListeners();
            tmp = File(p.join(Directory.systemTemp.path, 'up-${DateTime.now().microsecondsSinceEpoch}.epub'));
            await zipEpubDirectory(library.epubRoot(b), tmp);
            file = tmp;
            mime = 'application/epub+zip';
          } else {
            file = library.pdfFile(b);
            mime = 'application/pdf';
          }
          if (await file.exists()) {
            transferNote = 'Yükleniyor: ${b.title}';
            notifyListeners();
            await drive.uploadFile(name, null, file, mime, onProgress: (f) => _progress(SyncProgress.books(index, pending, f)));
          }
        } finally {
          if (tmp != null && await tmp.exists()) await tmp.delete();
        }
      }
      final cover = library.coverOf(b);
      if (files[LibraryStore.driveCoverName(b.id)] == null && cover != null && await cover.exists()) {
        await drive.uploadFile(LibraryStore.driveCoverName(b.id), null, cover, 'image/jpeg');
      }
    }
    for (final b in library.books.where((b) => b.coverFile == null)) {
      final fid = files[LibraryStore.driveCoverName(b.id)];
      if (fid == null) continue;
      final local = '${b.id}-cover.jpg';
      await drive.downloadToFile(fid, File(p.join(library.base.path, local)));
      library.setCover(b.id, local);
    }
  }

  /// Bulutta duran kitabı bu cihaza indirir (kitaba dokununca çağrılır).
  Future<void> downloadBook(String id, {void Function(double part)? onProgress}) async {
    final b = library.book(id);
    if (b == null || !b.isRemoteOnly) return;
    if (!auth.isSignedIn) throw Exception("Google oturumu kapalı. Ayarlar'dan yeniden bağlanın.");
    final files = await drive.listFiles();
    final fid = files[LibraryStore.driveBookName(b.id, b.kind)];
    if (fid == null) throw Exception('Kitap dosyası Drive\'da bulunamadı. Diğer cihazın yüklemesini bekleyin.');
    final tmp = File(p.join(Directory.systemTemp.path, 'dl-${DateTime.now().microsecondsSinceEpoch}'));
    try {
      await drive.downloadToFile(fid, tmp, onProgress: onProgress);
      await library.installDownloaded(b.id, tmp);
    } finally {
      if (await tmp.exists()) await tmp.delete();
    }
  }

  Future<void> signOut() async {
    await auth.signOut();
    _set(SyncState.signedOut);
  }
}
