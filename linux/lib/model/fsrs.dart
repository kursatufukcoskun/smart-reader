import 'dart:math' as math;

/// FSRS-4.5 aralıklı tekrar algoritması (Free Spaced Repetition Scheduler).
/// Kart durumu: kararlılık (stability, gün) ve zorluk (difficulty, 1–10). Hatırlanma olasılığı R(t, S) = (1 + F·t/S)^-0.5.
class Fsrs {
  static const w = <double>[0.4872, 1.4003, 3.7145, 13.8206, 5.1618, 1.2298, 0.8975, 0.031, 1.6474, 0.1367, 1.0461, 2.1072, 0.0793, 0.3246, 1.587, 0.2272, 2.8755];
  static const _decay = -0.5;
  static const _factor = 19 / 81;

  /// Hedeflenen hatırlama oranı: aralık, bu orana inene kadar geçen süredir.
  static const defaultRetention = 0.9;

  static double clampD(double d) => d.clamp(1.0, 10.0);

  static double retrievability(double elapsedDays, double stability) =>
      math.pow(1 + _factor * math.max(0, elapsedDays) / math.max(stability, 0.01), _decay).toDouble();

  /// Verilen kararlılık için, hedef hatırlama oranına karşılık gelen aralık (gün).
  static double interval(double stability, [double retention = defaultRetention]) =>
      math.max(1, stability / _factor * (math.pow(retention, 1 / _decay) - 1));

  static double initialStability(int grade) => math.max(0.1, w[grade - 1]);
  static double initialDifficulty(int grade) => clampD(w[4] - (grade - 3) * w[5]);

  static double nextDifficulty(double d, int grade) {
    final next = d - w[6] * (grade - 3);
    // Ortalamaya dönüş: zorluk, "Biliyorum" için başlangıç değerine doğru çekilir.
    return clampD(w[7] * initialDifficulty(3) + (1 - w[7]) * next);
  }

  static double nextRecallStability(double d, double s, double r, int grade) {
    final hardPenalty = grade == 2 ? w[15] : 1.0;
    final easyBonus = grade == 4 ? w[16] : 1.0;
    return s * (1 + math.exp(w[8]) * (11 - d) * math.pow(s, -w[9]) * (math.exp((1 - r) * w[10]) - 1) * hardPenalty * easyBonus);
  }

  static double nextForgetStability(double d, double s, double r) =>
      w[11] * math.pow(d, -w[12]) * (math.pow(s + 1, w[13]) - 1) * math.exp((1 - r) * w[14]);

  /// Bir tekrar sonrası yeni durum. [grade]: 1 Bilmiyorum, 2 Zor, 3 Biliyorum, 4 Kolay.
  /// [stability]/[difficulty] null ise kart ilk kez görülüyor demektir.
  static ({double stability, double difficulty, double intervalDays, bool relearn}) review({
    required int grade,
    double? stability,
    double? difficulty,
    required double elapsedDays,
    double retention = defaultRetention,
  }) {
    if (stability == null || difficulty == null) {
      final s = initialStability(grade);
      return (stability: s, difficulty: initialDifficulty(grade), intervalDays: grade == 1 ? 0 : interval(s, retention), relearn: grade == 1);
    }
    final r = retrievability(elapsedDays, stability);
    final nd = nextDifficulty(difficulty, grade);
    if (grade == 1) {
      final s = math.min(nextForgetStability(difficulty, stability, r), stability);
      return (stability: math.max(0.1, s), difficulty: nd, intervalDays: 0, relearn: true);
    }
    final s = nextRecallStability(difficulty, stability, r, grade);
    var days = interval(s, retention);
    // Zor/Biliyorum/Kolay aralıkları sıralı kalsın.
    if (grade == 2) days = math.max(1, math.min(days, stability * 1.2));
    return (stability: s, difficulty: nd, intervalDays: days, relearn: false);
  }

  /// Eski Leitner kutusundan (0–5) başlangıç kararlılığı: kartın şimdiye dek yaşadığı aralık.
  static double stabilityFromBox(int box) => const [0.4, 1.0, 3.0, 7.0, 16.0, 35.0][box.clamp(0, 5)];

  /// Yeni aralıktan eski istemcilerin göreceği Leitner kutusu (senkron uyumluluğu için).
  static int boxFromInterval(double days) => days < 1 ? 0 : days < 3 ? 1 : days < 7 ? 2 : days < 16 ? 3 : days < 35 ? 4 : 5;
}
