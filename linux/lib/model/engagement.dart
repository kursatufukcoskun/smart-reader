/// Okurken sıkılmayı/zorlanmayı fark eden ve ara soru zamanını sayan saf mantık (arayüzden bağımsız, test edilebilir).
/// Android `Engagement.kt` ve iOS `Engagement.swift` ile aynı eşikler.
library;

import 'dart:math' as math;

enum StruggleKind {
  /// Okuma hızı alışılmışın çok üstünde: göz gezdiriliyor.
  skimming,

  /// Kısa sürede birkaç kez geri dönüldü: kısım zor.
  rereading,

  /// Etkin olunduğu halde ilerleme çok yavaş.
  slow,
}

class _Sample {
  final DateTime t;
  final double pos;
  const _Sample(this.t, this.pos);
}

/// Konum örneklerinden (kelime cinsinden) zorlanma işaretlerini çıkarır.
class EngagementMonitor {
  static const idleGap = Duration(seconds: 120);
  static const window = Duration(seconds: 180);
  static const skimWindow = Duration(seconds: 60);
  static const cooldown = Duration(minutes: 8);
  static const maxPerSession = 3;

  final List<_Sample> _samples = [];
  final List<DateTime> _backs = [];
  DateTime? _lastFired;
  int _fired = 0;

  /// Bölüm değişimi, içindekilerden atlama vb.: örnekler sıfırlanır (geri dönüş sayılmaz).
  void jumped() {
    _samples.clear();
    _backs.clear();
  }

  /// Öneri kapatıldı ya da kullanıldı: bekleme süresi yeniden başlar.
  void acknowledged(DateTime t) => _lastFired = t;

  /// Yeni konum örneği. [wpm]: okurun alışılmış hızı (kelime/dk). Bir işaret varsa döner (bekleme süresi ve oturum sınırı uygulanır).
  StruggleKind? record(DateTime t, double pos, double wpm) {
    if (_samples.isNotEmpty) {
      final last = _samples.last;
      if (t.difference(last.t) >= idleGap) {
        jumped();
      } else {
        final d = pos - last.pos;
        // Küçük geri adımlar yeniden okumadır; büyük geri sıçramalar atlamadır.
        if (d < -15 && d > -600) _backs.add(t);
        if (d.abs() > 3000) jumped();
      }
    }
    _samples.add(_Sample(t, pos));
    _samples.removeWhere((s) => t.difference(s.t) > window);
    _backs.removeWhere((b) => t.difference(b) > window);

    final kind = _detect(t, math.max(wpm, 80));
    if (kind == null) return null;
    if (_fired >= maxPerSession) return null;
    final lf = _lastFired;
    if (lf != null && t.difference(lf) < cooldown) return null;
    _lastFired = t;
    _fired++;
    _samples.clear();
    _backs.clear();
    return kind;
  }

  StruggleKind? _detect(DateTime t, double wpm) {
    if (_backs.length >= 3) return StruggleKind.rereading;
    if (_samples.length < 2) return null;
    final first = _samples.first, last = _samples.last;
    final span = last.t.difference(first.t).inSeconds;

    // Göz gezdirme: son 60 sn içinde alışılmış hızın 2.5 katından fazla ilerleme.
    final recent = _samples.where((s) => t.difference(s.t) <= skimWindow).toList();
    if (recent.length >= 2) {
      final rs = recent.last.t.difference(recent.first.t).inSeconds;
      final rd = recent.last.pos - recent.first.pos;
      if (rs >= 40 && rd >= 400 && rd > 2.5 * wpm * rs / 60) return StruggleKind.skimming;
    }

    // Yavaş: en az 150 sn etkin, beklenenin %25'inden az ilerleme.
    if (span >= 150) {
      final d = last.pos - first.pos;
      if (d < 0.25 * wpm * span / 60) return StruggleKind.slow;
    }
    return null;
  }
}

/// Ara soru için okunan kelimeleri sayar; [every] kelimede bir `true` döner.
class CheckpointCounter {
  int every;
  double _acc = 0;
  double? _last;
  CheckpointCounter(this.every);

  double get accumulated => _acc;

  bool record(double pos) {
    final last = _last;
    _last = pos;
    if (last == null || every <= 0) return false;
    final d = pos - last;
    if (d > 0 && d <= 1500) _acc += d;
    if (_acc >= every) {
      _acc = 0;
      return true;
    }
    return false;
  }

  void jumped(double pos) => _last = pos;
  void reset() => _acc = 0;
}

/// İyi bırakma yeri önerisi: odak süresi biterken en yakın doğal ara (sahne arası / başlık / bölüm sonu).
enum StopAdvice {
  /// Ara, kalan süre içinde: orada bırakmak iyi.
  withinTime,

  /// Ara biraz ileride: süreyi uzatmayı öner.
  extend,

  /// Ara uzakta: kaldığın yeri işaretlemeyi öner.
  far,
}

class StopHint {
  final StopAdvice advice;
  final double seconds;
  final bool isChapterEnd;
  final int extendMinutes;
  const StopHint(this.advice, this.seconds, this.isChapterEnd, this.extendMinutes);
}

/// [breakSeconds]: sonraki sahne arası/başlığa okuma süresi (yoksa null); [chapterSeconds]: bölüm sonuna süre.
StopHint planStop({required double? breakSeconds, required double chapterSeconds, required int remainingSeconds}) {
  final useBreak = breakSeconds != null && breakSeconds < chapterSeconds;
  final secs = useBreak ? breakSeconds : chapterSeconds;
  if (secs <= remainingSeconds + 20) return StopHint(StopAdvice.withinTime, secs, !useBreak, 0);
  final extra = ((secs - remainingSeconds) / 60).ceil();
  if (extra <= 10) return StopHint(StopAdvice.extend, secs, !useBreak, extra < 1 ? 1 : extra);
  return StopHint(StopAdvice.far, secs, !useBreak, 0);
}
