import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app/app_state.dart';
import '../sync/sync_manager.dart';
import 'open_book.dart';
import 'learn/recommendations_view.dart';
import 'learn/review_flow_view.dart';
import 'library/library_view.dart';
import 'notes/highlights_view.dart';
import 'notes/vocab_view.dart';
import 'settings/settings_view.dart';
import 'stats/stats_view.dart';

/// Ana ekran: solda gezinme çubuğu (kitaplık, vurgular, kelimeler, istatistik, ayarlar).
class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int _index = 0;

  @override
  void initState() {
    super.initState();
    _debugOpen();
  }

  /// Geliştirme kolaylığı: `SMART_READER_OPEN=/yol/kitap.epub` verilirse açılışta içe aktarıp açar.
  Future<void> _debugOpen() async {
    final path = Platform.environment['SMART_READER_OPEN'];
    if (path == null || path.isEmpty) return;
    final app = context.read<AppState>();
    try {
      final b = await app.library.importFile(File(path));
      if (mounted) await openBook(context, b.id);
    } catch (e) {
      final existing = app.library.books.firstOrNull;
      if (existing != null && mounted) await openBook(context, existing.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sync = context.watch<SyncManager>();
    final pages = <Widget>[
      const LibraryView(),
      const HighlightsView(),
      const ReviewFlowView(),
      const VocabView(),
      const RecommendationsView(),
      const StatsView(),
      const SettingsView(),
    ];
    return Scaffold(
      body: Row(children: [
        NavigationRail(
          selectedIndex: _index,
          onDestinationSelected: (i) => setState(() => _index = i),
          labelType: NavigationRailLabelType.all,
          minWidth: 80,
          trailing: Expanded(
            child: Align(
              alignment: Alignment.bottomCenter,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: _SyncBadge(sync: sync),
              ),
            ),
          ),
          destinations: const [
            NavigationRailDestination(icon: Icon(Icons.library_books_outlined), selectedIcon: Icon(Icons.library_books), label: Text('Kitaplık')),
            NavigationRailDestination(icon: Icon(Icons.border_color_outlined), selectedIcon: Icon(Icons.border_color), label: Text('Vurgular')),
            NavigationRailDestination(icon: Icon(Icons.psychology_outlined), selectedIcon: Icon(Icons.psychology), label: Text('Gözden geçir')),
            NavigationRailDestination(icon: Icon(Icons.style_outlined), selectedIcon: Icon(Icons.style), label: Text('Kelimeler')),
            NavigationRailDestination(icon: Icon(Icons.explore_outlined), selectedIcon: Icon(Icons.explore), label: Text('Öneriler')),
            NavigationRailDestination(icon: Icon(Icons.bar_chart_outlined), selectedIcon: Icon(Icons.bar_chart), label: Text('İstatistik')),
            NavigationRailDestination(icon: Icon(Icons.settings_outlined), selectedIcon: Icon(Icons.settings), label: Text('Ayarlar')),
          ],
        ),
        const VerticalDivider(width: 1),
        Expanded(child: IndexedStack(index: _index, children: pages)),
      ]),
    );
  }
}

class _SyncBadge extends StatelessWidget {
  final SyncManager sync;
  const _SyncBadge({required this.sync});

  @override
  Widget build(BuildContext context) {
    final (icon, tip, color) = switch (sync.state) {
      SyncState.signedOut => (Icons.cloud_off_outlined, 'Google Drive bağlı değil', null),
      SyncState.idle => (Icons.cloud_done_outlined, 'Senkron güncel', Colors.green),
      SyncState.syncing => (Icons.cloud_sync_outlined, 'Senkronlanıyor…', Colors.blue),
      SyncState.error => (Icons.cloud_off, 'Senkron hatası: ${sync.error}', Colors.red),
    };
    final pr = sync.progress;
    return Tooltip(
      message: pr == null ? tip : [pr.text, ?sync.transferNote].join('\n'),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Stack(alignment: Alignment.center, children: [
          if (pr != null) SizedBox(width: 40, height: 40, child: CircularProgressIndicator(value: pr.fraction, strokeWidth: 3, backgroundColor: Colors.grey.withValues(alpha: 0.25))),
          IconButton(
            icon: Icon(pr != null ? Icons.cloud_sync_outlined : icon, color: pr != null ? Colors.blue : color),
            onPressed: sync.state == SyncState.signedOut ? null : sync.syncNow,
          ),
        ]),
        if (sync.state != SyncState.signedOut)
          Text(pr != null ? '%${pr.percent}' : (sync.state == SyncState.error ? 'Hata' : 'Güncel'), style: Theme.of(context).textTheme.labelSmall),
      ]),
    );
  }
}
