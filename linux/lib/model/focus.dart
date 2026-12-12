import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../core/iso_date.dart';
import '../core/json_file.dart';
import 'book.dart';
import 'highlight.dart';
import 'reading_tracker.dart';

enum FocusPhase { idle, focus, onBreak }

/// Biten bir odak oturumunun özeti.
class FocusSession {
  final String start, end;
  final int minutes;
  final String? bookID;
  final double readSeconds;
  final int words, highlights;
  const FocusSession({required this.start, required this.end, required this.minutes, this.bookID, this.readSeconds = 0, this.words = 0, this.highlights = 0});

  double get pages => words / Book.wordsPerPage;

  Map<String, dynamic> toJson() => {
        'start': start,
        'end': end,
        'minutes': minutes,
        if (bookID != null) 'bookID': bookID,
        'readSeconds': readSeconds,
        'words': words,
        'highlights': highlights,
      };

  factory FocusSession.fromJson(Map<String, dynamic> j) => FocusSession(
        start: j['start'] as String,
        end: j['end'] as String,
        minutes: (j['minutes'] as num).toInt(),
        bookID: j['bookID'] as String?,
        readSeconds: (j['readSeconds'] as num?)?.toDouble() ?? 0,
        words: (j['words'] as num?)?.toInt() ?? 0,
        highlights: (j['highlights'] as num?)?.toInt() ?? 0,
      );
}

/// Odak modu (Pomodoro): belirli süre kesintisiz okuma, ardından mola. Oturumlar yerelde saklanır (senkronlanmaz).
class FocusController extends ChangeNotifier {
  final Directory dir;
  final ReadingTracker tracker;
  final HighlightStore highlights;
  FocusController(this.dir, this.tracker, this.highlights);

  FocusPhase phase = FocusPhase.idle;
  bool paused = false;
  int focusMinutes = 25, breakMinutes = 5;
  Duration remaining = Duration.zero;
  List<FocusSession> sessions = [];

  /// Dinleyen arayüz bir kez gösterip temizler.
  FocusSession? finished;
  bool breakFinished = false;

  Timer? _timer;
  DateTime? _startedAt;
  double _secAtStart = 0;
  int _wordsAtStart = 0, _hlAtStart = 0;
  String? _book;

  File get _file => File(p.join(dir.path, 'focus-sessions.json'));

  Future<void> load() async {
    final j = await JsonFile(_file).read();
    if (j is List) sessions = j.map((e) => FocusSession.fromJson(e as Map<String, dynamic>)).toList();
    notifyListeners();
  }

  bool get isRunning => phase != FocusPhase.idle;
  double get progress {
    final total = (phase == FocusPhase.focus ? focusMinutes : breakMinutes) * 60;
    return total == 0 ? 0 : 1 - remaining.inSeconds / total;
  }

  String get clock {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(remaining.inMinutes)}:${two(remaining.inSeconds % 60)}';
  }

  void start({required int minutes, required int breakMin, String? bookID}) {
    _timer?.cancel();
    focusMinutes = minutes;
    breakMinutes = breakMin;
    phase = FocusPhase.focus;
    paused = false;
    remaining = Duration(minutes: minutes);
    _startedAt = DateTime.now().toUtc();
    _secAtStart = tracker.totalSeconds;
    _wordsAtStart = tracker.totalWords;
    _hlAtStart = highlights.items.length;
    _book = bookID ?? tracker.currentBook;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    notifyListeners();
  }

  void _tick() {
    if (paused) return;
    remaining -= const Duration(seconds: 1);
    if (remaining.inSeconds <= 0) {
      if (phase == FocusPhase.focus) {
        _completeFocus();
      } else {
        _completeBreak();
      }
      return;
    }
    notifyListeners();
  }

  void pauseResume() {
    paused = !paused;
    notifyListeners();
  }

  /// Oturumu erken bitirir; en az 1 dakika geçtiyse kaydedilir.
  void stop({bool save = true}) {
    if (phase == FocusPhase.focus && save) {
      final elapsed = Duration(minutes: focusMinutes) - remaining;
      if (elapsed.inSeconds >= 60) {
        _completeFocus(early: elapsed);
        return;
      }
    }
    _timer?.cancel();
    phase = FocusPhase.idle;
    paused = false;
    notifyListeners();
  }

  void skipBreak() => _completeBreak();

  void _completeFocus({Duration? early}) {
    final mins = ((early ?? Duration(minutes: focusMinutes)).inSeconds / 60).round();
    final s = FocusSession(
      start: IsoDate.fromDateTime(_startedAt ?? DateTime.now()),
      end: IsoDate.now(),
      minutes: mins,
      bookID: _book,
      readSeconds: tracker.totalSeconds - _secAtStart,
      words: tracker.totalWords - _wordsAtStart,
      highlights: (highlights.items.length - _hlAtStart).clamp(0, 1 << 30),
    );
    sessions = [...sessions, s];
    JsonFile(_file).write(sessions.map((e) => e.toJson()).toList());
    finished = s;
    _notify('Odak oturumu bitti 🎉', '$mins dakika okudun. ${early == null ? 'Mola zamanı.' : ''}');
    if (early != null) {
      _timer?.cancel();
      phase = FocusPhase.idle;
    } else if (breakMinutes > 0) {
      phase = FocusPhase.onBreak;
      remaining = Duration(minutes: breakMinutes);
    } else {
      _timer?.cancel();
      phase = FocusPhase.idle;
    }
    notifyListeners();
  }

  void _completeBreak() {
    _timer?.cancel();
    phase = FocusPhase.idle;
    breakFinished = true;
    _notify('Mola bitti', 'Yeni bir odak oturumuna hazır mısın?');
    notifyListeners();
  }

  void ackFinished() => finished = null;
  void ackBreak() => breakFinished = false;

  static void _notify(String title, String body) {
    try {
      Process.run('notify-send', ['-a', 'Smart Reader', title, body]);
    } catch (_) {}
  }

  // ---- İstatistik ----

  int minutesInLast(int days) {
    final cutoff = DateTime.now().toUtc().subtract(Duration(days: days));
    return sessions.where((s) => IsoDate.parse(s.end).isAfter(cutoff)).fold<int>(0, (a, s) => a + s.minutes);
  }

  int sessionsInLast(int days) {
    final cutoff = DateTime.now().toUtc().subtract(Duration(days: days));
    return sessions.where((s) => IsoDate.parse(s.end).isAfter(cutoff)).length;
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
