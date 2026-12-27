import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../ai/llm_client.dart';
import '../../app/app_state.dart';
import '../../model/enums.dart';
import '../../model/secrets.dart';
import '../../model/settings.dart';
import '../../sync/google_auth.dart';
import '../../sync/sync_manager.dart';
import '../shared/speech_bar.dart';

class SettingsView extends StatelessWidget {
  const SettingsView({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Ayarlar', style: TextStyle(fontWeight: FontWeight.bold))),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ListView(padding: const EdgeInsets.all(16), children: const [
              _AiSection(),
              SizedBox(height: 12),
              _GoalSection(),
              _EngagementSection(),
              SizedBox(height: 12),
              _SyncSection(),
              SizedBox(height: 12),
              _LanguageSection(),
              SizedBox(height: 32),
            ]),
          ),
        ),
      );
}

Widget _section(BuildContext context, String title, List<Widget> children) => Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          ...children,
        ]),
      ),
    );

class _AiSection extends StatefulWidget {
  const _AiSection();

  @override
  State<_AiSection> createState() => _AiSectionState();
}

class _AiSectionState extends State<_AiSection> {
  late final _claude = TextEditingController();
  late final _gemini = TextEditingController();
  final Map<LLMProvider, List<String>> _live = {};
  String? _status;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final s = context.read<AppState>().secrets;
    _claude.text = s.get(Secrets.claudeKey) ?? '';
    _gemini.text = s.get(Secrets.geminiKey) ?? '';
  }

  Future<void> _saveAndTest() async {
    final app = context.read<AppState>();
    setState(() {
      _busy = true;
      _status = null;
    });
    await app.secrets.set(Secrets.claudeKey, _claude.text);
    await app.secrets.set(Secrets.geminiKey, _gemini.text);
    final st = app.settings.state;
    final (prov, model) = st.config(LLMTier.fast);
    try {
      final out = await app.llm.complete(LLMConfig(prov, model), system: '', user: 'Reply with the single word: OK', maxTokens: 20);
      setState(() => _status = '✓ ${prov.title} bağlantısı çalışıyor (${out.trim()})');
    } catch (e) {
      setState(() => _status = '✗ ${e is LLMException ? e.message : e}');
    } finally {
      setState(() => _busy = false);
    }
  }

  Future<void> _refresh(LLMProvider p) async {
    final app = context.read<AppState>();
    final key = p == LLMProvider.claude ? _claude.text : _gemini.text;
    try {
      final ids = await app.llm.listModels(p, key);
      setState(() => _live[p] = ids);
    } catch (e) {
      setState(() => _status = '✗ ${e is LLMException ? e.message : e}');
    }
  }

  List<String> _models(LLMProvider p, String current) {
    final base = _live[p] ?? ModelCatalog.presets[p]!;
    return base.contains(current) ? base : [current, ...base];
  }

  @override
  Widget build(BuildContext context) {
    final rs = context.watch<ReaderSettings>();
    final s = rs.state;
    Widget modelPicker(LLMProvider p, String label, String value, ValueChanged<String> onChanged) => Expanded(
          child: DropdownButtonFormField<String>(
            initialValue: value,
            isExpanded: true,
            decoration: InputDecoration(labelText: label, isDense: true),
            items: [for (final m in _models(p, value)) DropdownMenuItem(value: m, child: Text(m, overflow: TextOverflow.ellipsis))],
            onChanged: (v) => v == null ? null : onChanged(v),
          ),
        );
    return _section(context, 'Yapay zekâ', [
      const Text('Çeviri, açıklama ve sohbet için kullanılacak sağlayıcı'),
      const SizedBox(height: 6),
      SegmentedButton<LLMProvider>(
        showSelectedIcon: false,
        segments: [for (final p in LLMProvider.values) ButtonSegment(value: p, label: Text(p.title))],
        selected: {s.provider},
        onSelectionChanged: (v) => rs.update((x) => x.copyWith(provider: v.first)),
      ),
      const SizedBox(height: 12),
      TextField(controller: _claude, obscureText: true, decoration: const InputDecoration(labelText: 'Claude API anahtarı (sk-ant-…)', isDense: true, border: OutlineInputBorder())),
      const SizedBox(height: 8),
      Row(children: [
        modelPicker(LLMProvider.claude, 'Hızlı model', s.fastModel, (v) => rs.update((x) => x.copyWith(fastModel: v))),
        const SizedBox(width: 8),
        modelPicker(LLMProvider.claude, 'Güçlü model', s.smartModel, (v) => rs.update((x) => x.copyWith(smartModel: v))),
        IconButton(tooltip: 'Güncel modelleri getir', icon: const Icon(Icons.refresh), onPressed: () => _refresh(LLMProvider.claude)),
      ]),
      const SizedBox(height: 16),
      TextField(controller: _gemini, obscureText: true, decoration: const InputDecoration(labelText: 'Gemini API anahtarı (AIza…)', isDense: true, border: OutlineInputBorder())),
      const SizedBox(height: 8),
      Row(children: [
        modelPicker(LLMProvider.gemini, 'Hızlı model', s.geminiFastModel, (v) => rs.update((x) => x.copyWith(geminiFastModel: v))),
        const SizedBox(width: 8),
        modelPicker(LLMProvider.gemini, 'Güçlü model', s.geminiSmartModel, (v) => rs.update((x) => x.copyWith(geminiSmartModel: v))),
        IconButton(tooltip: 'Güncel modelleri getir', icon: const Icon(Icons.refresh), onPressed: () => _refresh(LLMProvider.gemini)),
      ]),
      const SizedBox(height: 12),
      Row(children: [
        FilledButton(onPressed: _busy ? null : _saveAndTest, child: Text('Kaydet ve ${s.provider.title} bağlantısını test et')),
        const SizedBox(width: 12),
        if (_busy) const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
        if (_status != null) Expanded(child: Text(_status!)),
      ]),
      const SizedBox(height: 4),
      Text('Anahtarlar yalnızca bu bilgisayarda, yalnızca senin okuyabildiğin (0600) bir dosyada saklanır.', style: Theme.of(context).textTheme.bodySmall),
    ]);
  }
}

class _EngagementSection extends StatelessWidget {
  const _EngagementSection();

  static const _freq = {0: 'Kapalı', 3000: 'Az (~12 sayfa)', 1500: 'Orta (~6 sayfa)', 800: 'Sık (~3 sayfa)'};

  @override
  Widget build(BuildContext context) {
    final rs = context.watch<ReaderSettings>();
    final s = rs.state;
    return _section(context, 'Sıkılmadan okuma', [
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Defterdeki kelimeleri metinde göster'),
        subtitle: const Text('Kelime defterindeki kelimelerin altı silik noktalı çizilir; tıklayınca hatırlayıp hatırlamadığını sorar (EPUB)'),
        value: s.vocabRecall,
        onChanged: (v) => rs.update((x) => x.copyWith(vocabRecall: v)),
      ),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Zorlanınca öneri göster'),
        subtitle: const Text('Göz gezdirme, sık geri dönme ya da yavaşlama fark edilince: sadeleştir, özetle, sesliye geç'),
        value: s.struggleHints,
        onChanged: (v) => rs.update((x) => x.copyWith(struggleHints: v)),
      ),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Bölüm başında yönlendirici sorular'),
        subtitle: const Text('Bölüm açılınca spoiler içermeyen 3 soru önerisi (dokunursan hazırlanır)'),
        value: s.preChapterQuestions,
        onChanged: (v) => rs.update((x) => x.copyWith(preChapterQuestions: v)),
      ),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Odak süresi biterken iyi bırakma yeri'),
        subtitle: const Text('Süre dolmadan 2 dk önce sonraki sahne arası / bölüm sonu ne kadar uzakta, söyler'),
        value: s.stopHints,
        onChanged: (v) => rs.update((x) => x.copyWith(stopHints: v)),
      ),
      const SizedBox(height: 4),
      const Text('Okurken ara soru (yalnızca EPUB, az önce okunan kısımdan)'),
      const SizedBox(height: 6),
      Wrap(spacing: 8, runSpacing: 4, children: [
        for (final e in _freq.entries)
          ChoiceChip(label: Text(e.value), selected: s.checkpointWords == e.key, onSelected: (_) => rs.update((x) => x.copyWith(checkpointWords: e.key))),
      ]),
    ]);
  }
}

class _GoalSection extends StatelessWidget {
  const _GoalSection();

  @override
  Widget build(BuildContext context) {
    final rs = context.watch<ReaderSettings>();
    final s = rs.state;
    return _section(context, 'Hedefler', [
      ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text('Günlük okuma hedefi: ${s.dailyGoalMinutes} dk'),
        subtitle: Slider(value: s.dailyGoalMinutes.toDouble().clamp(0, 180), min: 0, max: 180, divisions: 36, onChanged: (v) => rs.update((x) => x.copyWith(dailyGoalMinutes: v.round()))),
      ),
      ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text('Odak oturumu: ${s.focusMinutes} dk · mola: ${s.breakMinutes} dk'),
        subtitle: Row(children: [
          Expanded(child: Slider(value: s.focusMinutes.toDouble().clamp(5, 90), min: 5, max: 90, divisions: 17, label: '${s.focusMinutes} dk', onChanged: (v) => rs.update((x) => x.copyWith(focusMinutes: v.round())))),
          Expanded(child: Slider(value: s.breakMinutes.toDouble().clamp(0, 30), min: 0, max: 30, divisions: 30, label: '${s.breakMinutes} dk', onChanged: (v) => rs.update((x) => x.copyWith(breakMinutes: v.round())))),
        ]),
      ),
      ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(s.yearlyGoal > 0 ? 'Yıllık kitap hedefi: ${s.yearlyGoal}' : 'Yıllık kitap hedefi: kapalı'),
        subtitle: Slider(value: s.yearlyGoal.toDouble().clamp(0, 100), min: 0, max: 100, divisions: 100, onChanged: (v) => rs.update((x) => x.copyWith(yearlyGoal: v.round()))),
      ),
    ]);
  }
}

class _LanguageSection extends StatelessWidget {
  const _LanguageSection();

  @override
  Widget build(BuildContext context) {
    final rs = context.watch<ReaderSettings>();
    return _section(context, 'Diller ve seslendirme', [
      const Text('Çeviri, sözlük ve açıklamaların dili'),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 4, children: [
        for (final l in TargetLanguage.values)
          ChoiceChip(label: Text(l.title), selected: rs.state.targetLanguage == l, onSelected: (_) => rs.update((x) => x.copyWith(targetLanguage: l))),
      ]),
      const SizedBox(height: 16),
      const SpeechSettingsCard(),
    ]);
  }
}

class _SyncSection extends StatefulWidget {
  const _SyncSection();

  @override
  State<_SyncSection> createState() => _SyncSectionState();
}

class _SyncSectionState extends State<_SyncSection> {
  late final _id = TextEditingController();
  late final _secret = TextEditingController();
  String? _error;

  @override
  void initState() {
    super.initState();
    final a = context.read<GoogleAuth>();
    _id.text = a.clientId;
    _secret.text = a.clientSecret;
  }

  Future<void> _signIn() async {
    final auth = context.read<GoogleAuth>();
    setState(() => _error = null);
    await auth.setClient(_id.text.trim(), _secret.text.trim());
    try {
      await auth.signIn();
      if (mounted) context.read<SyncManager>().syncNow();
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  String _fmt(String? iso) {
    if (iso == null) return '—';
    final d = DateTime.tryParse(iso)?.toLocal();
    if (d == null) return iso;
    String p(int n) => n.toString().padLeft(2, '0');
    return '${p(d.day)}.${p(d.month)}.${d.year} ${p(d.hour)}:${p(d.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<GoogleAuth>();
    final sync = context.watch<SyncManager>();
    final signed = auth.isSignedIn;
    return _section(context, 'Senkronizasyon (Google Drive)', [
      TextFormField(
        initialValue: context.read<AppState>().deviceLabel,
        decoration: const InputDecoration(labelText: 'Bu cihazın adı (konum çakışmasında diğer cihazda görünür)', isDense: true, border: OutlineInputBorder()),
        onChanged: context.read<AppState>().setDeviceLabel,
      ),
      const SizedBox(height: 12),
      if (signed) ...[
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.cloud_done_outlined, color: Colors.green),
          title: Text(auth.email ?? 'Bağlı'),
          subtitle: Text(switch (sync.state) {
            SyncState.error => 'Hata: ${sync.error}',
            _ => sync.progress?.text ?? (sync.state == SyncState.syncing ? 'Senkronlanıyor…' : 'Güncel · son senkron: ${_fmt(sync.lastSync)}'),
          }),
        ),
        if (sync.progress != null) ...[
          LinearProgressIndicator(value: sync.progress!.fraction),
          if (sync.transferNote != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(sync.transferNote!, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall)),
          const SizedBox(height: 12),
        ],
        Row(children: [
          FilledButton(onPressed: sync.state == SyncState.syncing ? null : sync.syncNow, child: const Text('Şimdi senkronla')),
          const SizedBox(width: 8),
          TextButton(onPressed: sync.signOut, child: const Text('Bağlantıyı kes', style: TextStyle(color: Colors.red))),
        ]),
      ] else ...[
        const Text(
          'iPad ve Android ile aynı Drive klasörünü (appDataFolder, yalnızca drive.appdata kapsamı) kullanır. '
          'Google Cloud Console\'da "Masaüstü uygulaması" tipinde bir OAuth istemcisi oluşturup kimliğini ve gizli anahtarını gir.',
        ),
        const SizedBox(height: 8),
        TextField(controller: _id, decoration: const InputDecoration(labelText: 'İstemci kimliği (….apps.googleusercontent.com)', isDense: true, border: OutlineInputBorder())),
        const SizedBox(height: 8),
        TextField(controller: _secret, obscureText: true, decoration: const InputDecoration(labelText: 'İstemci gizli anahtarı', isDense: true, border: OutlineInputBorder())),
        const SizedBox(height: 8),
        Row(children: [
          FilledButton.icon(onPressed: auth.signingIn ? null : _signIn, icon: const Icon(Icons.login), label: const Text('Google ile bağlan')),
          const SizedBox(width: 12),
          if (auth.signingIn) const Text('Tarayıcıda girişi tamamla…'),
        ]),
      ],
      if (_error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!, style: const TextStyle(color: Colors.red))),
    ]);
  }
}
