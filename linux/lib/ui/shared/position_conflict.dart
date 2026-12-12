import 'package:flutter/material.dart';

import '../../core/iso_date.dart';

enum ConflictChoice { stay, jump, jumpAndBookmark }

/// Karşılaştırmada gösterilen bir okuma konumu.
class PosInfo {
  final String where; // "Bölüm 3 · Giriş" ya da "Sayfa 42"
  final double progress; // 0..1
  final String? whenIso, snippet, device;
  const PosInfo({required this.where, required this.progress, this.whenIso, this.snippet, this.device});
}

String relativeTime(String? iso) {
  final t = IsoDate.tryParse(iso);
  if (t == null) return '';
  final d = DateTime.now().toUtc().difference(t);
  if (d.inMinutes < 1) return 'az önce';
  if (d.inMinutes < 60) return '${d.inMinutes} dk önce';
  if (d.inHours < 24) return '${d.inHours} saat önce';
  if (d.inDays < 30) return '${d.inDays} gün önce';
  return '${(d.inDays / 30).floor()} ay önce';
}

/// Başka cihazda farklı bir konum varsa iki konumu yan yana gösterir; hangisinin korunacağı sorulur.
Future<ConflictChoice?> showPositionConflict(BuildContext context, {required PosInfo local, required PosInfo remote}) => showDialog<ConflictChoice>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Farklı yerlerde kalmışsın'),
        content: SizedBox(
          width: 640,
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: _PosCard(title: 'Bu cihaz', info: local)),
            const SizedBox(width: 12),
            Expanded(child: _PosCard(title: remote.device ?? 'Diğer cihaz', info: remote, highlight: true)),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, ConflictChoice.stay), child: const Text('Burada kal')),
          TextButton(onPressed: () => Navigator.pop(c, ConflictChoice.jumpAndBookmark), child: const Text('Oraya geç, buraya yer imi bırak')),
          FilledButton(onPressed: () => Navigator.pop(c, ConflictChoice.jump), child: const Text('Oraya geç')),
        ],
      ),
    );

class _PosCard extends StatelessWidget {
  final String title;
  final PosInfo info;
  final bool highlight;
  const _PosCard({required this.title, required this.info, this.highlight = false});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        border: Border.all(color: highlight ? scheme.primary : scheme.outlineVariant, width: highlight ? 2 : 1),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(height: 6),
        Text(info.where, style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 4),
        LinearProgressIndicator(value: info.progress.clamp(0.0, 1.0)),
        const SizedBox(height: 4),
        Text('%${(info.progress * 100).round()}${info.whenIso == null ? '' : ' · ${relativeTime(info.whenIso)}'}', style: Theme.of(context).textTheme.bodySmall),
        if (info.snippet != null && info.snippet!.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text('“${info.snippet}…”', style: const TextStyle(fontFamily: 'serif', fontStyle: FontStyle.italic)),
        ],
      ]),
    );
  }
}
