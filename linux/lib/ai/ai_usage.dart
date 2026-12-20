import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../core/json_file.dart';

class AiUsageSummary {
  final int requests;
  final int inputTokens;
  final int outputTokens;
  final int cacheReadTokens;
  final double costUsd;

  const AiUsageSummary({
    this.requests = 0,
    this.inputTokens = 0,
    this.outputTokens = 0,
    this.cacheReadTokens = 0,
    this.costUsd = 0,
  });

  int get totalTokens => inputTokens + outputTokens;

  AiUsageSummary operator +(AiUsageSummary o) => AiUsageSummary(
        requests: requests + o.requests,
        inputTokens: inputTokens + o.inputTokens,
        outputTokens: outputTokens + o.outputTokens,
        cacheReadTokens: cacheReadTokens + o.cacheReadTokens,
        costUsd: costUsd + o.costUsd,
      );
}

class AiModelUsage {
  final String key;
  final AiUsageSummary summary;
  const AiModelUsage(this.key, this.summary);
}

/// LLM API çağrılarının token ve tahmini USD maliyetini `ai-usage.json` dosyasında tutar.
class AiUsageStore extends ChangeNotifier {
  final File _file;
  // { "YYYY-MM-DD": { "provider:model": { "req": n, "in": n, "out": n, "cache": n, "usd": d } } }
  Map<String, Map<String, Map<String, num>>> _days = {};
  bool _loaded = false;

  AiUsageStore(Directory dir) : _file = File(p.join(dir.path, 'ai-usage.json'));

  Future<void> load() async {
    _loaded = true;
    final raw = await JsonFile(_file).read();
    final next = <String, Map<String, Map<String, num>>>{};
    if (raw is Map) {
      raw.forEach((dayKey, models) {
        if (models is! Map) return;
        final mMap = <String, Map<String, num>>{};
        models.forEach((modelKey, stats) {
          if (stats is! Map) return;
          mMap['$modelKey'] = {
            'req': (stats['req'] as num?) ?? 0,
            'in': (stats['in'] as num?) ?? 0,
            'out': (stats['out'] as num?) ?? 0,
            'cache': (stats['cache'] as num?) ?? 0,
            'usd': (stats['usd'] as num?) ?? 0,
          };
        });
        if (mMap.isNotEmpty) next['$dayKey'] = mMap;
      });
    }
    _days = next;
    notifyListeners();
  }

  /// Milyon token başına tahmini `(inputUSD, outputUSD)` fiyatları.
  /// Model adı tam eşleşmezse aile bazlı makul bir varsayılan kullanılır.
  static (double, double) pricePerMillion(String model) {
    final m = model.toLowerCase();
    if (m.contains('haiku')) return (0.80, 4.00);
    if (m.contains('sonnet')) return (3.00, 15.00);
    if (m.contains('opus')) return (15.00, 75.00);
    if (m.contains('fable')) return (3.00, 15.00);
    if (m.contains('flash-lite')) return (0.10, 0.40);
    if (m.contains('flash')) return (0.30, 2.50);
    if (m.contains('gemini') && m.contains('pro')) return (1.25, 10.00);
    return (1.00, 4.00);
  }

  static double estimateUsd(String model, int inputTokens, int outputTokens, {int cacheReadTokens = 0}) {
    final (inPrice, outPrice) = pricePerMillion(model);
    final cachePrice = inPrice * 0.1;
    return (inputTokens * inPrice + cacheReadTokens * cachePrice + outputTokens * outPrice) / 1000000.0;
  }

  static String _dayKey(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static String _monthKey(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}';

  void record({
    required String provider,
    required String model,
    required int inputTokens,
    required int outputTokens,
    int cacheReadTokens = 0,
  }) {
    if (inputTokens <= 0 && outputTokens <= 0 && cacheReadTokens <= 0) return;
    final day = _dayKey(DateTime.now());
    final modelKey = '$provider:$model';
    final usd = estimateUsd(model, inputTokens, outputTokens, cacheReadTokens: cacheReadTokens);

    final dayMap = _days.putIfAbsent(day, () => {});
    final cur = dayMap.putIfAbsent(modelKey, () => {'req': 0, 'in': 0, 'out': 0, 'cache': 0, 'usd': 0});
    cur['req'] = (cur['req'] ?? 0) + 1;
    cur['in'] = (cur['in'] ?? 0) + inputTokens;
    cur['out'] = (cur['out'] ?? 0) + outputTokens;
    cur['cache'] = (cur['cache'] ?? 0) + cacheReadTokens;
    cur['usd'] = (cur['usd'] ?? 0) + usd;

    if (_loaded) unawaited(JsonFile(_file).write(_days));
    notifyListeners();
  }

  AiUsageSummary _sumEntry(Map<String, num> s) => AiUsageSummary(
        requests: (s['req'] ?? 0).toInt(),
        inputTokens: (s['in'] ?? 0).toInt(),
        outputTokens: (s['out'] ?? 0).toInt(),
        cacheReadTokens: (s['cache'] ?? 0).toInt(),
        costUsd: (s['usd'] ?? 0).toDouble(),
      );

  AiUsageSummary get todaySummary {
    final dayMap = _days[_dayKey(DateTime.now())];
    if (dayMap == null) return const AiUsageSummary();
    var acc = const AiUsageSummary();
    for (final s in dayMap.values) {
      acc = acc + _sumEntry(s);
    }
    return acc;
  }

  AiUsageSummary get monthSummary {
    final prefix = _monthKey(DateTime.now());
    var acc = const AiUsageSummary();
    _days.forEach((day, models) {
      if (!day.startsWith(prefix)) return;
      for (final s in models.values) {
        acc = acc + _sumEntry(s);
      }
    });
    return acc;
  }

  AiUsageSummary get totalSummary {
    var acc = const AiUsageSummary();
    for (final models in _days.values) {
      for (final s in models.values) {
        acc = acc + _sumEntry(s);
      }
    }
    return acc;
  }

  List<AiModelUsage> get modelBreakdownThisMonth {
    final prefix = _monthKey(DateTime.now());
    final agg = <String, AiUsageSummary>{};
    _days.forEach((day, models) {
      if (!day.startsWith(prefix)) return;
      models.forEach((k, s) {
        agg[k] = (agg[k] ?? const AiUsageSummary()) + _sumEntry(s);
      });
    });
    final list = [for (final e in agg.entries) AiModelUsage(e.key, e.value)];
    list.sort((a, b) => b.summary.costUsd.compareTo(a.summary.costUsd));
    return list;
  }

  Future<void> reset() async {
    _days = {};
    await JsonFile(_file).write(_days);
    notifyListeners();
  }

  static String formatTokens(int n) {
    if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(2)}M';
    if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)}K';
    return '$n';
  }

  static String formatUsd(double usd) {
    if (usd == 0) return '\$0.00';
    if (usd < 0.01) return '\$${usd.toStringAsFixed(4)}';
    return '\$${usd.toStringAsFixed(2)}';
  }
}
