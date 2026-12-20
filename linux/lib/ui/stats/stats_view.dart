import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../ai/ai_usage.dart';
import '../../core/iso_date.dart';
import '../../model/book.dart';
import '../../model/focus.dart';
import '../../model/library_store.dart';
import '../../model/reading_tracker.dart';
import '../../model/settings.dart';

const _trMonths = ['Oca', 'Şub', 'Mar', 'Nis', 'May', 'Haz', 'Tem', 'Ağu', 'Eyl', 'Eki', 'Kas', 'Ara'];
const _trDays = ['Pzt', 'Sal', 'Çar', 'Per', 'Cum', 'Cmt', 'Paz'];
const _trMonthsLong = ['Ocak', 'Şubat', 'Mart', 'Nisan', 'Mayıs', 'Haziran', 'Temmuz', 'Ağustos', 'Eylül', 'Ekim', 'Kasım', 'Aralık'];

class StatsView extends StatefulWidget {
  const StatsView({super.key});

  @override
  State<StatsView> createState() => _StatsViewState();
}

class _StatsViewState extends State<StatsView> {
  StatsPeriod _period = StatsPeriod.week;
  bool _timeMetric = true;
  String? _bookId;
  int? _picked;

  @override
  Widget build(BuildContext context) {
    final tracker = context.watch<ReadingTracker>();
    final lib = context.watch<LibraryStore>();
    final settings = context.watch<ReaderSettings>();
    final focus = context.watch<FocusController>();
    final aiUsage = context.watch<AiUsageStore>();
    final books = lib.books;
    final buckets = tracker.buckets(_period, _bookId);
    final week = tracker.buckets(StatsPeriod.week, _bookId);
    final today = week.last;
    final weekSec = week.fold<double>(0, (a, b) => a + b.seconds);
    final weekPages = week.fold<double>(0, (a, b) => a + b.pages).round();
    final entries = tracker.entriesFor(_bookId);
    final totalSec = entries.fold<double>(0, (a, e) => a + e.seconds);
    final totalPages = (entries.fold<int>(0, (a, e) => a + e.words) / Book.wordsPerPage).round();
    final wpm = tracker.wordsPerMinute.round();
    final selected = books.where((b) => b.id.toUpperCase() == _bookId?.toUpperCase()).firstOrNull;

    Widget card(String title, String value, String sub, IconData icon, Color color) => Expanded(
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [Icon(icon, color: color, size: 18), const SizedBox(width: 6), Text(title, style: Theme.of(context).textTheme.labelMedium)]),
                const SizedBox(height: 6),
                Text(value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                Text(sub, style: Theme.of(context).textTheme.bodySmall),
              ]),
            ),
          ),
        );

    final values = buckets.map((b) => _timeMetric ? b.seconds / 60 : b.pages).toList();
    final maxVal = math.max(1.0, values.fold<double>(0, math.max));
    final fmt = _period == StatsPeriod.week
        ? (DateTime d) => _trDays[d.weekday - 1]
        : _period == StatsPeriod.month
            ? (DateTime d) => '${d.day}'
            : (DateTime d) => _trMonths[d.month - 1];

    return Scaffold(
      appBar: AppBar(title: const Text('Okuma İstatistikleri', style: TextStyle(fontWeight: FontWeight.bold))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        _YearlyGoalCard(lib: lib, tracker: tracker, settings: settings),
        const SizedBox(height: 12),
        _Heatmap(tracker: tracker, bookId: _bookId),
        const SizedBox(height: 12),
        Row(children: [
          card('Bugün', durationText(today.seconds), '${today.pages.round()} sayfa', Icons.wb_sunny, Colors.orange),
          card('Bu hafta', durationText(weekSec), '$weekPages sayfa', Icons.calendar_view_week, Colors.blue),
        ]),
        Row(children: [
          card('Seri', '${tracker.streak(_bookId)} gün', 'Günlük hedef: ${settings.state.dailyGoalMinutes} dk', Icons.local_fire_department, Colors.red),
          card('Okuma hızı', '$wpm klm/dk', tracker.hasSpeedData ? '~${math.max(1, (wpm / Book.wordsPerPage).round())} syf/dk' : 'Tahmini hız', Icons.speed, Colors.green),
        ]),
        Row(children: [
          card('Toplam süre', durationText(totalSec), '${books.where((b) => b.isFinished).length} biten kitap', Icons.schedule, Colors.purple),
          card('Toplam sayfa', '$totalPages', '~250 kelime/sayfa', Icons.menu_book, Colors.indigo),
        ]),
        Row(children: [
          card('Odak (7 gün)', '${focus.minutesInLast(7)} dk', '${focus.sessionsInLast(7)} oturum', Icons.timer_outlined, Colors.teal),
          card('Odak (toplam)', '${focus.sessions.fold<int>(0, (a, s) => a + s.minutes)} dk', '${focus.sessions.length} oturum', Icons.psychology_outlined, Colors.cyan),
        ]),
        const SizedBox(height: 12),
        _AiUsageCard(usage: aiUsage),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Aktivite', style: Theme.of(context).textTheme.titleMedium),
                    if (selected != null) Text(selected.title, style: TextStyle(color: Theme.of(context).colorScheme.primary, fontSize: 12)),
                  ]),
                ),
                SegmentedButton<bool>(
                  showSelectedIcon: false,
                  segments: const [ButtonSegment(value: true, label: Text('Süre (dk)')), ButtonSegment(value: false, label: Text('Sayfa'))],
                  selected: {_timeMetric},
                  onSelectionChanged: (s) => setState(() => _timeMetric = s.first),
                ),
              ]),
              const SizedBox(height: 8),
              SegmentedButton<StatsPeriod>(
                showSelectedIcon: false,
                segments: [for (final p in StatsPeriod.values) ButtonSegment(value: p, label: Text(p.title))],
                selected: {_period},
                onSelectionChanged: (s) => setState(() {
                  _period = s.first;
                  _picked = null;
                }),
              ),
              if (_picked != null && _picked! < buckets.length)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    Text(_period == StatsPeriod.year
                        ? '${_trMonthsLong[buckets[_picked!].start.month - 1]} ${buckets[_picked!].start.year}'
                        : '${buckets[_picked!].start.day} ${_trMonthsLong[buckets[_picked!].start.month - 1]} ${_trDays[buckets[_picked!].start.weekday - 1]}'),
                    Text(_timeMetric ? durationText(buckets[_picked!].seconds) : '${buckets[_picked!].pages.round()} sayfa', style: const TextStyle(fontWeight: FontWeight.w600)),
                  ]),
                ),
              const SizedBox(height: 12),
              SizedBox(
                height: 190,
                child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  for (var i = 0; i < buckets.length; i++)
                    Expanded(
                      child: InkWell(
                        onTap: () => setState(() => _picked = i),
                        child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                          Flexible(
                            child: FractionallySizedBox(
                              heightFactor: (values[i] / maxVal).clamp(0.03, 1.0),
                              widthFactor: 0.7,
                              child: Container(
                                decoration: BoxDecoration(
                                  color: _picked == i
                                      ? Theme.of(context).colorScheme.tertiary
                                      : values[i] > 0
                                          ? Theme.of(context).colorScheme.primary
                                          : Colors.grey.withValues(alpha: 0.25),
                                  borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          SizedBox(height: 14, child: (_period != StatsPeriod.month || i % 5 == 0) ? Text(fmt(buckets[i].start), style: const TextStyle(fontSize: 9)) : null),
                        ]),
                      ),
                    ),
                ]),
              ),
            ]),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                Text('Kitaplara göre', style: Theme.of(context).textTheme.titleMedium),
                if (_bookId != null) TextButton(onPressed: () => setState(() => _bookId = null), child: const Text('Tümünü göster')),
              ]),
              if (books.isEmpty) const Text('Henüz kitap yok.'),
              for (final b in books)
                Builder(builder: (context) {
                  final be = tracker.entriesFor(b.id);
                  final sec = be.fold<double>(0, (a, e) => a + e.seconds);
                  final pages = (be.fold<int>(0, (a, e) => a + e.words) / Book.wordsPerPage).round();
                  final left = math.max(0.0, b.totalWords - b.wordPosition);
                  final eta = left > 0 && !b.isFinished ? tracker.secondsToRead(left) : 0.0;
                  return ListTile(
                    selected: _bookId?.toUpperCase() == b.id.toUpperCase(),
                    onTap: () => setState(() => _bookId = _bookId == b.id ? null : b.id),
                    title: Text(b.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text('${durationText(sec)}  ${b.pageText ?? '$pages syf okundu'}${eta > 0 ? '  · bitmesine ~${durationText(eta)}' : ''}'),
                    trailing: Text('%${(b.progress * 100).round()}'),
                  );
                }),
            ]),
          ),
        ),
      ]),
    );
  }
}

class _YearlyGoalCard extends StatelessWidget {
  final LibraryStore lib;
  final ReadingTracker tracker;
  final ReaderSettings settings;
  const _YearlyGoalCard({required this.lib, required this.tracker, required this.settings});

  @override
  Widget build(BuildContext context) {
    final year = DateTime.now().year;
    final finished = <(Book, DateTime)>[];
    for (final b in lib.books) {
      if (b.progress < 0.98 || b.isRemoteOnly) continue;
      final days = tracker.entriesFor(b.id).map((e) => DateTime.tryParse(e.day)).whereType<DateTime>().toList()..sort();
      final day = days.isNotEmpty ? days.last : b.lastReadAt?.toLocal();
      if (day != null && day.year == year) finished.add((b, day));
    }
    finished.sort((a, b) => b.$2.compareTo(a.$2));
    final goal = settings.state.yearlyGoal;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Text(goal > 0 ? 'Bu yıl ${finished.length} / $goal kitap' : 'Bu yıl ${finished.length} kitap bitirdin', style: Theme.of(context).textTheme.titleMedium),
            Row(children: [
              TextButton(onPressed: () => settings.update((s) => s.copyWith(yearlyGoal: math.max(0, s.yearlyGoal - 1))), child: const Text('−')),
              TextButton(onPressed: () => settings.update((s) => s.copyWith(yearlyGoal: math.min(200, s.yearlyGoal + 1))), child: const Text('+')),
            ]),
          ]),
          if (goal > 0) ...[
            LinearProgressIndicator(value: (finished.length / goal).clamp(0.0, 1.0)),
            const SizedBox(height: 4),
            Text(finished.length >= goal ? 'Hedefe ulaştın 🎉' : 'Hedefe ${goal - finished.length} kitap kaldı · hedefi −/+ ile değiştirebilirsin', style: Theme.of(context).textTheme.bodySmall),
          ] else
            Text('Hedef kapalı. + ile bir yıllık hedef belirle.', style: Theme.of(context).textTheme.bodySmall),
          if (finished.isNotEmpty) ...[
            const Divider(),
            for (final (b, d) in finished.take(8))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(children: [
                  Text('✓ ', style: TextStyle(color: Theme.of(context).colorScheme.primary)),
                  Expanded(child: Text(b.title, maxLines: 1, overflow: TextOverflow.ellipsis)),
                  Text('${d.day}.${d.month}', style: Theme.of(context).textTheme.labelSmall),
                ]),
              ),
            if (finished.length > 8) Text('… ve ${finished.length - 8} kitap daha', style: Theme.of(context).textTheme.labelSmall),
          ],
        ]),
      ),
    );
  }
}

/// Son 52 haftanın her günü, okunan dakikaya göre açıktan koyuya renkli bir kare (GitHub tarzı yıllık takvim).
class _Heatmap extends StatelessWidget {
  final ReadingTracker tracker;
  final String? bookId;
  const _Heatmap({required this.tracker, required this.bookId});

  static int _level(double m) => m < 1 ? 0 : m < 10 ? 1 : m < 20 ? 2 : m < 40 ? 3 : 4;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final monday = today.subtract(Duration(days: today.weekday - 1));
    final start = DateTime(monday.year, monday.month, monday.day - 52 * 7);
    const weeks = 53;
    final minutes = <String, double>{};
    for (final e in tracker.entriesFor(bookId)) {
      minutes[e.day] = (minutes[e.day] ?? 0) + e.seconds / 60;
    }
    var active = 0;
    var total = 0.0;
    for (final e in minutes.entries) {
      final d = DateTime.tryParse(e.key);
      if (d == null || d.isBefore(start) || d.isAfter(today)) continue;
      if (e.value >= 1) active++;
      total += e.value;
    }
    final empty = Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.12);
    const green = Color(0xFF34C759);
    Color color(int l) => l == 0 ? empty : green.withValues(alpha: const [0.0, 0.3, 0.5, 0.75, 1.0][l]);
    const cell = 12.0, gap = 3.0;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Okuma takvimi', style: Theme.of(context).textTheme.titleMedium),
          Text('Son 365 günde $active gün okudun · ${total ~/ 60} saat', style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            reverse: true,
            child: CustomPaint(
              size: const Size((cell + gap) * weeks, 16 + (cell + gap) * 7),
              painter: _HeatPainter(start, today, weeks, minutes, color, Theme.of(context).colorScheme.onSurfaceVariant),
            ),
          ),
          const SizedBox(height: 6),
          Row(children: [
            Text('Az ', style: Theme.of(context).textTheme.labelSmall),
            for (var l = 0; l <= 4; l++) Container(width: 11, height: 11, margin: const EdgeInsets.only(right: 3), decoration: BoxDecoration(color: color(l), borderRadius: BorderRadius.circular(2))),
            Text(' Çok', style: Theme.of(context).textTheme.labelSmall),
          ]),
        ]),
      ),
    );
  }
}

class _HeatPainter extends CustomPainter {
  final DateTime start, today;
  final int weeks;
  final Map<String, double> minutes;
  final Color Function(int) color;
  final Color label;
  _HeatPainter(this.start, this.today, this.weeks, this.minutes, this.color, this.label);

  @override
  void paint(Canvas canvas, Size size) {
    const c = 12.0, g = 3.0, top = 16.0;
    for (var w = 0; w < weeks; w++) {
      final first = DateTime(start.year, start.month, start.day + w * 7);
      final prev = DateTime(start.year, start.month, start.day + (w - 1) * 7);
      if (w == 0 || first.month != prev.month) {
        final tp = TextPainter(text: TextSpan(text: _trMonths[first.month - 1], style: TextStyle(fontSize: 9, color: label)), textDirection: TextDirection.ltr)..layout();
        tp.paint(canvas, Offset(w * (c + g), 0));
      }
      for (var d = 0; d < 7; d++) {
        final date = DateTime(start.year, start.month, start.day + w * 7 + d);
        if (date.isAfter(today)) continue;
        final m = minutes[IsoDate.dayKey(date)] ?? 0;
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(w * (c + g), top + d * (c + g), c, c), const Radius.circular(c * 0.22)), Paint()..color = color(_Heatmap._level(m)));
      }
    }
  }

  @override
  bool shouldRepaint(covariant _HeatPainter old) => old.minutes != minutes || old.today != today;
}

class _AiUsageCard extends StatelessWidget {
  final AiUsageStore usage;
  const _AiUsageCard({required this.usage});

  @override
  Widget build(BuildContext context) {
    final today = usage.todaySummary;
    final month = usage.monthSummary;
    final total = usage.totalSummary;
    final breakdown = usage.modelBreakdownThisMonth;
    final theme = Theme.of(context);

    Widget stat(String label, AiUsageSummary s) => Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: theme.textTheme.labelMedium),
            const SizedBox(height: 4),
            Text(AiUsageStore.formatUsd(s.costUsd), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            Text('${AiUsageStore.formatTokens(s.totalTokens)} tok · ${s.requests} istek', style: theme.textTheme.bodySmall),
          ]),
        );

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.auto_awesome, color: Colors.amber, size: 18),
            const SizedBox(width: 6),
            Expanded(child: Text('AI Kullanımı ve Tahmini Maliyet', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold))),
            if (total.requests > 0)
              TextButton(
                onPressed: () async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (c) => AlertDialog(
                      title: const Text('AI istatistiklerini sıfırla'),
                      content: const Text('Kaydedilmiş token ve maliyet verileri silinecek.'),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Vazgeç')),
                        FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Sıfırla')),
                      ],
                    ),
                  );
                  if (ok == true) await usage.reset();
                },
                child: const Text('Sıfırla'),
              ),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            stat('Bugün', today),
            stat('Bu ay', month),
            stat('Toplam', total),
          ]),
          if (breakdown.isNotEmpty) ...[
            const Divider(height: 20),
            for (final item in breakdown)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(children: [
                  Expanded(
                    child: Text(item.key, style: theme.textTheme.bodySmall, overflow: TextOverflow.ellipsis),
                  ),
                  Text(
                    '${AiUsageStore.formatTokens(item.summary.inputTokens)}↑ ${AiUsageStore.formatTokens(item.summary.outputTokens)}↓ · ${AiUsageStore.formatUsd(item.summary.costUsd)}',
                    style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600),
                  ),
                ]),
              ),
          ] else
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text('Henüz LLM çağrısı kaydedilmedi.', style: theme.textTheme.bodySmall),
            ),
        ]),
      ),
    );
  }
}
