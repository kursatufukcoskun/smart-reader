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

enum FocusGoalKind { timed, chapters, pages }

/// Biten bir odak oturumunun özeti.
class FocusSession {
  final String start, end;
  final int minutes;
  final String? bookID;
  final double readSeconds;
  final int words, highlights;
  final String goalLabel;
  const FocusSession({
    required this.start,
    required this.end,
    required this.minutes,
    this.bookID,
    this.readSeconds = 0,
    this.words = 0,
    this.highlights = 0,
    this.goalLabel = '',
  });

  double get pages => words / Book.wordsPerPage;

  Map<String, dynamic> toJson() => {
        'start': start,
        'end': end,
        'minutes': minutes,
        if (bookID != null) 'bookID': bookID,
        'readSeconds': readSeconds,
        'words': words,
        'highlights': highlights,
        if (goalLabel.isNotEmpty) 'goalLabel': goalLabel,
      };

  factory FocusSession.fromJson(Map<String, dynamic> j) => FocusSession(
        start: j['start'] as String,
        end: j['end'] as String,
        minutes: (j['minutes'] as num).toInt(),
        bookID: j['bookID'] as String?,
        readSeconds: (j['readSeconds'] as num?)?.toDouble() ?? 0,
        words: (j['words'] as num?)?.toInt() ?? 0,
        highlights: (j['highlights'] as num?)?.toInt() ?? 0,
        goalLabel: j['goalLabel'] as String? ?? '',
      );
}

/// Odak modu: belirli süre (Pomodoro) veya kitap ritimli hedef (bölüm sonu / N bölüm / N sayfa).
class FocusController extends ChangeNotifier {
  final Directory dir;
  final ReadingTracker tracker;
  final HighlightStore highlights;
  FocusController(this.dir, this.tracker, this.highlights);

  FocusPhase phase = FocusPhase.idle;
  FocusGoalKind goalKind = FocusGoalKind.timed;
  int goalTarget = 25;
  bool paused = false;
  int focusMinutes = 25, breakMinutes = 5;
  Duration remaining = Duration.zero;
  Duration elapsed = Duration.zero;
  List<FocusSession> sessions = [];

  /// Dinleyen arayüz bir kez gösterip temizler.
  FocusSession? finished;
  bool breakFinished = false;

  Timer? _timer;
  DateTime? _startedAt;
  double _secAtStart = 0;
  int _wordsAtStart = 0, _hlAtStart = 0;
  int _startChapter = 0, _chaptersDone = 0;
  String? _book;

  /// Her yeni oturumda artar (arayüz "bu oturum için gösterildi" takibi için).
  int runId = 0;

  File get _file => File(p.join(dir.path, 'focus-sessions.json'));

  Future<void> load() async {
    final j = await JsonFile(_file).read();
    if (j is List) sessions = j.map((e) => FocusSession.fromJson(e as Map<String, dynamic>)).toList();
    notifyListeners();
  }

  bool get isRunning => phase != FocusPhase.idle;
  double get currentPagesRead => ((tracker.totalWords - _wordsAtStart) / Book.wordsPerPage).clamp(0.0, 9999.0);

  double get progress {
    if (phase == FocusPhase.onBreak) {
      final total = breakMinutes * 60;
      return total == 0 ? 0 : 1 - remaining.inSeconds / total;
    }
    return switch (goalKind) {
      FocusGoalKind.timed => focusMinutes == 0 ? 0 : (1 - remaining.inSeconds / (focusMinutes * 60)).clamp(0.0, 1.0),
      FocusGoalKind.chapters => goalTarget == 0 ? 0 : (_chaptersDone / goalTarget).clamp(0.0, 1.0),
      FocusGoalKind.pages => goalTarget == 0 ? 0 : (currentPagesRead / goalTarget).clamp(0.0, 1.0),
    };
  }

  String _fmt(Duration d) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.inMinutes)}:${two(d.inSeconds % 60)}';
  }

  String get clock {
    if (phase == FocusPhase.onBreak || goalKind == FocusGoalKind.timed) return _fmt(remaining);
    return switch (goalKind) {
      FocusGoalKind.chapters => goalTarget == 1 ? 'Bölüm sonu · ${_fmt(elapsed)}' : '$_chaptersDone/$goalTarget bölüm · ${_fmt(elapsed)}',
      FocusGoalKind.pages => '${currentPagesRead.floor()}/$goalTarget s · ${_fmt(elapsed)}',
      FocusGoalKind.timed => _fmt(remaining),
    };
  }

  void _initRun({String? bookID, required int breakMin}) {
    _timer?.cancel();
    breakMinutes = breakMin;
    phase = FocusPhase.focus;
    paused = false;
    elapsed = Duration.zero;
    _startedAt = DateTime.now().toUtc();
    _secAtStart = tracker.totalSeconds;
    _wordsAtStart = tracker.totalWords;
    _hlAtStart = highlights.items.length;
    _book = bookID ?? tracker.currentBook;
    _chaptersDone = 0;
    runId++;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    notifyListeners();
  }

  void start({required int minutes, required int breakMin, String? bookID}) {
    goalKind = FocusGoalKind.timed;
    goalTarget = minutes;
    focusMinutes = minutes;
    remaining = Duration(minutes: minutes);
    _initRun(bookID: bookID, breakMin: breakMin);
  }

  /// Bölüm sonuna kadar (veya N bölüm bitene kadar) odak oturumu başlatır.
  void startChapterGoal({required int chapters, required int currentChapter, required int breakMin, String? bookID}) {
    goalKind = FocusGoalKind.chapters;
    goalTarget = chapters.clamp(1, 20);
    _startChapter = currentChapter;
    remaining = Duration.zero;
    _initRun(bookID: bookID, breakMin: breakMin);
  }

  /// Belirli sayfa sayısı (~250 kelime = 1 sayfa) okunana kadar odak oturumu başlatır.
  void startPageGoal({required int pages, required int breakMin, String? bookID}) {
    goalKind = FocusGoalKind.pages;
    goalTarget = pages.clamp(1, 200);
    remaining = Duration.zero;
    _initRun(bookID: bookID, breakMin: breakMin);
  }

  /// Okuyucu bölüm ilerlemesini bildirdiğinde bölüm hedefli oturumu değerlendirir.
  void onReadingProgress({required String bookID, required int chapterIndex, required bool atChapterEnd}) {
    if (phase != FocusPhase.focus || paused || goalKind != FocusGoalKind.chapters) return;
    if (_book != null && _book!.toUpperCase() != bookID.toUpperCase()) return;
    final passed = (chapterIndex - _startChapter) + (atChapterEnd ? 1 : 0);
    if (passed > _chaptersDone) {
      _chaptersDone = passed;
      if (_chaptersDone >= goalTarget && elapsed.inSeconds >= 20) {
        _completeFocus();
        return;
      }
      notifyListeners();
    }
  }

  void _tick() {
    if (paused) return;
    if (phase == FocusPhase.onBreak) {
      remaining -= const Duration(seconds: 1);
      if (remaining.inSeconds <= 0) {
        _completeBreak();
        return;
      }
      notifyListeners();
      return;
    }
    elapsed += const Duration(seconds: 1);
    if (goalKind == FocusGoalKind.timed) {
      remaining -= const Duration(seconds: 1);
      if (remaining.inSeconds <= 0) {
        _completeFocus();
        return;
      }
    } else if (goalKind == FocusGoalKind.pages) {
      if (currentPagesRead >= goalTarget && elapsed.inSeconds >= 15) {
        _completeFocus();
        return;
      }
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

  /// Süreli odak oturumunu uzatır (iyi bir bırakma yerine varmak için).
  void extend(int minutes) {
    if (phase != FocusPhase.focus || goalKind != FocusGoalKind.timed || minutes <= 0) return;
    focusMinutes += minutes;
    remaining += Duration(minutes: minutes);
    notifyListeners();
  }

  String get _goalLabel => switch (goalKind) {
        FocusGoalKind.timed => '$focusMinutes dk',
        FocusGoalKind.chapters => goalTarget == 1 ? 'Bölüm sonu' : '$goalTarget bölüm',
        FocusGoalKind.pages => '$goalTarget sayfa',
      };

  void _completeFocus({Duration? early}) {
    final dur = early ?? (goalKind == FocusGoalKind.timed ? Duration(minutes: focusMinutes) : elapsed);
    final mins = (dur.inSeconds / 60).round().clamp(1, 9999);
    final s = FocusSession(
      start: IsoDate.fromDateTime(_startedAt ?? DateTime.now()),
      end: IsoDate.now(),
      minutes: mins,
      bookID: _book,
      readSeconds: tracker.totalSeconds - _secAtStart,
      words: tracker.totalWords - _wordsAtStart,
      highlights: (highlights.items.length - _hlAtStart).clamp(0, 1 << 30),
      goalLabel: _goalLabel,
    );
    sessions = [...sessions, s];
    JsonFile(_file).write(sessions.map((e) => e.toJson()).toList());
    finished = s;
    _notify('Odak oturumu bitti 🎉', '${_goalLabel.isNotEmpty ? '$_goalLabel · ' : ''}$mins dakika okudun. ${early == null ? 'Mola zamanı.' : ''}');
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
