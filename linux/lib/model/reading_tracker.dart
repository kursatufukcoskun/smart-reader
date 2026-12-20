import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../core/iso_date.dart';
import '../core/json_file.dart';
import 'book.dart';

class ReadingEntry {
  final String day; // yyyy-MM-dd
  final String bookID;
  final double seconds;
  final int words;
  final int sessions;
  final String? device;

  const ReadingEntry({required this.day, required this.bookID, this.seconds = 0, this.words = 0, this.sessions = 0, this.device});

  String get id => '$day|${bookID.toUpperCase()}|${device ?? ''}';

  ReadingEntry copyWith({double? seconds, int? words, int? sessions, String? bookID, String? device}) => ReadingEntry(
        day: day,
        bookID: bookID ?? this.bookID,
        seconds: seconds ?? this.seconds,
        words: words ?? this.words,
        sessions: sessions ?? this.sessions,
        device: device ?? this.device,
      );

  Map<String, dynamic> toJson() => {
        'day': day,
        'bookID': bookID,
        'seconds': seconds,
        'words': words,
        'sessions': sessions,
        if (device != null) 'device': device,
      };

  factory ReadingEntry.fromJson(Map<String, dynamic> j) => ReadingEntry(
        day: j['day'] as String,
        bookID: j['bookID'] as String,
        seconds: (j['seconds'] as num?)?.toDouble() ?? 0,
        words: (j['words'] as num?)?.toInt() ?? 0,
        sessions: (j['sessions'] as num?)?.toInt() ?? 0,
        device: j['device'] as String?,
      );
}

enum StatsPeriod {
  week('Hafta'),
  month('Ay'),
  year('Yıl');

  final String title;
  const StatsPeriod(this.title);
}

class StatBucket {
  final DateTime start;
  final double seconds;
  final int words;
  final Map<String, double> byBook;
  const StatBucket(this.start, this.seconds, this.words, this.byBook);
  double get pages => words / Book.wordsPerPage;
}

String durationText(double seconds) {
  final m = (seconds / 60).round();
  if (seconds < 30) return '<1 dk';
  if (m < 60) return '${math.max(m, 1)} dk';
  final h = m ~/ 60, r = m % 60;
  return r == 0 ? '$h sa' : '$h sa $r dk';
}

/// Aktif okuma süresi, okunan kelime ve oturum sayacı (reading-log.json).
class ReadingTracker extends ChangeNotifier {
  static const _tick = 5.0;
  static const _idleLimit = Duration(seconds: 120);

  final Directory dir;
  final String deviceID;
  List<ReadingEntry> entries = [];

  String? _book;
  String? get currentBook => _book;
  DateTime _lastActivity = DateTime.now();
  double? _lastPos;
  Timer? _timer, _saveTimer;
  bool appActive = true;

  ReadingTracker(this.dir, this.deviceID);

  File get _file => File(p.join(dir.path, 'reading-log.json'));

  Future<void> load() async {
    final j = await JsonFile(_file).read();
    if (j is List) {
      entries = j.map((e) {
        final r = ReadingEntry.fromJson(e as Map<String, dynamic>);
        return r.copyWith(bookID: r.bookID.toUpperCase(), device: r.device ?? deviceID);
      }).toList();
    }
    notifyListeners();
  }

  void begin(String bookID, double position) {
    end();
    _book = bookID.toUpperCase();
    _lastPos = position;
    _lastActivity = DateTime.now();
    _bump(_book!, (e) => e.copyWith(sessions: e.sessions + 1));
    _timer = Timer.periodic(const Duration(seconds: 5), (_) => _onTick());
  }

  void end() {
    _timer?.cancel();
    _timer = null;
    _book = null;
    _lastPos = null;
    save();
  }

  void touch() => _lastActivity = DateTime.now();

  /// Okur son iki dakikada etkin miydi (boşta değil)?
  bool get isActive => appActive && DateTime.now().difference(_lastActivity) < _idleLimit;

  /// Okuma konumu değişti (kelime cinsinden). Yalnızca makul ileri adımlar "okunan" sayılır.
  void moved(double to) {
    touch();
    final b = _book;
    if (b == null) return;
    final last = _lastPos;
    if (last != null) {
      final d = to - last;
      if (d > 0 && d <= 1500) _bump(b, (e) => e.copyWith(words: e.words + d.round()));
    }
    _lastPos = to;
  }

  /// Atlama (içindekiler, bölüm değiştirme): okunan kelime sayılmaz.
  void jumped(double to) {
    _lastPos = to;
    touch();
  }

  void _onTick() {
    final b = _book;
    if (b == null || !appActive) return;
    if (DateTime.now().difference(_lastActivity) >= _idleLimit) return;
    _bump(b, (e) => e.copyWith(seconds: e.seconds + _tick));
  }

  void _bump(String bookID, ReadingEntry Function(ReadingEntry) change) {
    final day = IsoDate.dayKey();
    final i = entries.indexWhere((e) => e.day == day && e.bookID.toUpperCase() == bookID.toUpperCase() && e.device == deviceID);
    if (i >= 0) {
      entries[i] = change(entries[i]);
    } else {
      entries.add(change(ReadingEntry(day: day, bookID: bookID.toUpperCase(), device: deviceID)));
    }
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(seconds: 3), save);
    notifyListeners();
  }

  double get totalSeconds => entries.fold<double>(0, (a, e) => a + e.seconds);
  int get totalWords => entries.fold<int>(0, (a, e) => a + e.words);

  List<ReadingEntry> _recent30() {
    final cutoff = IsoDate.dayKey(DateTime.now().subtract(const Duration(days: 30)));
    return entries.where((e) => e.day.compareTo(cutoff) >= 0).toList();
  }

  /// Son 30 günün okuma hızı (kelime/dk); veri azsa 200.
  double get wordsPerMinute {
    final r = _recent30();
    final sec = r.fold<double>(0, (a, e) => a + e.seconds);
    final words = r.fold<int>(0, (a, e) => a + e.words);
    if (sec < 180 || words < 100) return 200;
    return (words / (sec / 60)).clamp(80.0, 600.0);
  }

  bool get hasSpeedData {
    final r = _recent30();
    return r.fold<double>(0, (a, e) => a + e.seconds) >= 180 && r.fold<int>(0, (a, e) => a + e.words) >= 100;
  }

  double get todaySeconds {
    final k = IsoDate.dayKey();
    return entries.where((e) => e.day == k).fold<double>(0, (a, e) => a + e.seconds);
  }

  double secondsToRead(double words) => math.max(0, words) / wordsPerMinute * 60;

  List<ReadingEntry> entriesFor(String? bookID) =>
      bookID == null ? entries : entries.where((e) => e.bookID.toUpperCase() == bookID.toUpperCase()).toList();

  List<StatBucket> buckets(StatsPeriod period, String? bookID, [DateTime? now]) {
    final list = entriesFor(bookID);
    final t = now ?? DateTime.now();
    final today = DateTime(t.year, t.month, t.day);
    final monthly = period == StatsPeriod.year;
    final starts = <DateTime>[];
    if (monthly) {
      for (var i = 11; i >= 0; i--) {
        starts.add(DateTime(today.year, today.month - i, 1));
      }
    } else {
      final n = period == StatsPeriod.week ? 7 : 30;
      for (var i = n - 1; i >= 0; i--) {
        starts.add(DateTime(today.year, today.month, today.day - i));
      }
    }
    return starts.map((s) {
      final e = monthly ? DateTime(s.year, s.month + 1, 1) : DateTime(s.year, s.month, s.day + 1);
      final k1 = IsoDate.dayKey(s), k2 = IsoDate.dayKey(e);
      final inRange = list.where((x) => x.day.compareTo(k1) >= 0 && x.day.compareTo(k2) < 0).toList();
      final by = <String, double>{};
      for (final x in inRange) {
        by[x.bookID.toUpperCase()] = (by[x.bookID.toUpperCase()] ?? 0) + x.seconds;
      }
      return StatBucket(s, inRange.fold<double>(0, (a, x) => a + x.seconds), inRange.fold<int>(0, (a, x) => a + x.words), by);
    }).toList();
  }

  /// Ardışık okunan gün sayısı (bugün henüz okunmadıysa dünden sayılır).
  int streak([String? bookID]) {
    final byDay = <String, double>{};
    for (final e in entriesFor(bookID)) {
      byDay[e.day] = (byDay[e.day] ?? 0) + e.seconds;
    }
    final days = byDay.entries.where((e) => e.value >= 60).map((e) => e.key).toSet();
    var d = DateTime.now();
    if (!days.contains(IsoDate.dayKey(d))) d = DateTime(d.year, d.month, d.day - 1);
    var n = 0;
    while (days.contains(IsoDate.dayKey(d))) {
      n++;
      d = DateTime(d.year, d.month, d.day - 1);
    }
    return n;
  }

  /// Aynı anahtarda büyük `seconds` kazanır (sayaç yalnızca artar).
  List<ReadingEntry> mergeRemote(List<ReadingEntry> remote) {
    final map = {for (final e in entries) e.id: e};
    for (final r in remote) {
      final n = r.copyWith(bookID: r.bookID.toUpperCase());
      final l = map[n.id];
      if (l == null || n.seconds > l.seconds || (n.seconds == l.seconds && n.words > l.words)) map[n.id] = n;
    }
    entries = map.values.toList();
    notifyListeners();
    save();
    return entries;
  }

  Future<void> save() => JsonFile(_file).write(entries.map((e) => e.toJson()).toList());
}
