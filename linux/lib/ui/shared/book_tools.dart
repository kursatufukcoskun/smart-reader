import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:path/path.dart' as p;
import 'package:webview_cef/webview_cef.dart';

import '../../ai/book_chat.dart';
import '../../ai/llm_client.dart';
import '../../ai/prompts.dart';
import '../../app/app_state.dart';
import '../../model/enums.dart';

/// Model çıktısından geçerli bir {nodes, edges} nesnesi çıkarır; fazlalıkları ve hatalı kayıtları atar.
String sanitizeRelationMap(String out) {
  const fail = 'Harita üretilemedi, tekrar dene.';
  final a = out.indexOf('{'), b = out.lastIndexOf('}');
  if (a < 0 || b <= a) throw LLMException(fail);
  final Map<String, dynamic> obj;
  try {
    obj = jsonDecode(out.substring(a, b + 1)) as Map<String, dynamic>;
  } catch (_) {
    throw LLMException(fail);
  }
  final raw = obj['nodes'];
  if (raw is! List) throw LLMException(fail);
  final nodes = <Map<String, dynamic>>[];
  final ids = <String>{};
  for (final n in raw.take(24)) {
    if (n is! Map) continue;
    final id = '${n['id'] ?? ''}', label = '${n['label'] ?? ''}';
    if (id.isEmpty || label.isEmpty || !ids.add(id)) continue;
    final note = '${n['note'] ?? ''}';
    nodes.add({
      'id': id,
      'label': label.length > 40 ? label.substring(0, 40) : label,
      'group': '${n['group'] ?? 'other'}',
      'note': note.length > 240 ? note.substring(0, 240) : note,
    });
  }
  final edges = <Map<String, dynamic>>[];
  for (final e in ((obj['edges'] as List?) ?? []).take(40)) {
    if (e is! Map) continue;
    final f = '${e['from'] ?? ''}', t = '${e['to'] ?? ''}';
    if (!ids.contains(f) || !ids.contains(t) || f == t) continue;
    final l = '${e['label'] ?? ''}';
    edges.add({'from': f, 'to': t, 'label': l.length > 30 ? l.substring(0, 30) : l});
  }
  if (nodes.length < 2) throw LLMException('Okuduğun kısımda haritalanacak yeterli karakter ya da kavram yok.');
  return jsonEncode({'nodes': nodes, 'edges': edges}).replaceAll('</', '<\\/');
}

/// Karakter / kavram ilişki haritası: yapay zekâ yalnızca düğüm ve kenar listesi üretir; çizim sayfadaki JS ile yapılır.
class RelationMapPanel extends StatefulWidget {
  final AppState app;
  final String bookTitle;
  final Future<BookContext> Function(int budget) contextProvider;
  final VoidCallback onClose;
  const RelationMapPanel({super.key, required this.app, required this.bookTitle, required this.contextProvider, required this.onClose});

  @override
  State<RelationMapPanel> createState() => _RelationMapPanelState();
}

class _RelationMapPanelState extends State<RelationMapPanel> {
  WebViewController? _web;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _generate();
  }

  @override
  void dispose() {
    _web?.dispose();
    super.dispose();
  }

  Future<void> _generate() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final app = widget.app;
    try {
      final s = app.settings.state;
      final (prov, model) = s.config(LLMTier.smart);
      final ctx = await widget.contextProvider(250000);
      if (ctx.text.isEmpty) throw LLMException('Okunan kısımdan metin çıkarılamadı (taranmış PDF olabilir).');
      final out = await app.llm.complete(LLMConfig(prov, model),
          system: 'You output only valid JSON, with no commentary.', user: Prompts.relationMap(ctx.text, widget.bookTitle), maxTokens: 3500);
      final data = sanitizeRelationMap(out);
      final tpl = await rootBundle.loadString('assets/relation_map.html');
      final html = tpl.replaceAll('__BG__', s.theme.bgHex).replaceAll('__FG__', s.theme.textHex).replaceAll('__DATA__', data);
      final f = File(p.join(Directory.systemTemp.path, 'relation-map.html'));
      await f.writeAsString(html);
      final old = _web;
      final w = WebviewManager().createWebView(loading: null);
      await w.initialize(Uri.file(f.path).toString());
      old?.dispose();
      if (!mounted) {
        w.dispose();
        return;
      }
      setState(() {
        _web = w;
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e is LLMException ? e.message : '$e';
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Material(
        color: Theme.of(context).colorScheme.surface,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
            child: Row(children: [
              Expanded(child: Text('Karakter ve ilişki haritası', style: Theme.of(context).textTheme.titleMedium)),
              TextButton(onPressed: _loading ? null : _generate, child: const Text('Yeniden')),
              IconButton(tooltip: 'Kapat', icon: const Icon(Icons.close), onPressed: widget.onClose),
            ]),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_error!)))
                    : WebView(_web!),
          ),
        ]),
      );
}
