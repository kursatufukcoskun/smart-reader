/// ISO-8601 UTC, saniye hassasiyetinde (`2026-11-06T01:30:00Z`): iOS ve Android ile birebir uyumlu.
class IsoDate {
  static String fromDateTime(DateTime d) {
    final u = d.toUtc();
    String p(int n, [int w = 2]) => n.toString().padLeft(w, '0');
    return '${p(u.year, 4)}-${p(u.month)}-${p(u.day)}T${p(u.hour)}:${p(u.minute)}:${p(u.second)}Z';
  }

  static String now() => fromDateTime(DateTime.now());

  static DateTime? tryParse(String? s) {
    if (s == null || s.trim().isEmpty) return null;
    return DateTime.tryParse(s)?.toUtc();
  }

  static final epoch = DateTime.utc(1970);

  static DateTime parse(String? s) => tryParse(s) ?? epoch;

  static String dayKey([DateTime? d]) {
    final x = d ?? DateTime.now();
    String p(int n) => n.toString().padLeft(2, '0');
    return '${x.year.toString().padLeft(4, '0')}-${p(x.month)}-${p(x.day)}';
  }
}
