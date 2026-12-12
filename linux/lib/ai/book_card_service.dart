import 'dart:convert';

import '../app/app_state.dart';
import '../model/book.dart';
import '../model/book_cards.dart';
import '../model/enums.dart';
import 'book_chat.dart';
import 'llm_client.dart';
import 'prompts.dart';

/// Okunan metinden kitap kartları üretir / günceller. Spoiler koruması için bağlam yalnızca okunan kısımdır.
class BookCardService {
  static const _maxContext = 120000;

  static String _tail(String s) => s.length > _maxContext ? s.substring(s.length - _maxContext) : s;

  static List<Map<String, dynamic>> _parse(String out) {
    final a = out.indexOf('{'), b = out.lastIndexOf('}');
    if (a < 0 || b <= a) throw LLMException('Kartlar okunamadı, tekrar dene.');
    try {
      final obj = jsonDecode(out.substring(a, b + 1)) as Map<String, dynamic>;
      return [for (final c in (obj['cards'] as List? ?? [])) if (c is Map && '${c['name'] ?? ''}'.trim().isNotEmpty) Map<String, dynamic>.from(c)];
    } catch (_) {
      throw LLMException('Kartlar okunamadı, tekrar dene.');
    }
  }

  static BookCard _toCard(Book book, Map<String, dynamic> c, {int? chapter, int? page}) {
    final sum = '${c['summary'] ?? ''}'.trim();
    return BookCard(
      bookID: book.id,
      name: '${c['name']}'.trim(),
      kind: CardKind.from('${c['kind']}'),
      aliases: [for (final a in (c['aliases'] as List? ?? [])) if ('$a'.trim().isNotEmpty) '$a'.trim()],
      summary: sum.length > 600 ? sum.substring(0, 600) : sum,
      firstChapter: chapter,
      firstPage: page,
      asOfChapter: chapter,
      asOfPage: page,
    );
  }

  static String _existing(AppState app, Book b) =>
      app.bookCards.forBook(b.id).take(40).map((c) => '- ${c.name}${c.aliases.isEmpty ? '' : ' (${c.aliases.join(', ')})'}: ${c.summary}').join('\n');

  /// Okunan kısımdan kartları çıkarır ve ekler/günceller. Eklenen + güncellenen sayısını döner.
  static Future<(int added, int updated)> updateAll(AppState app, Book book, BookContext ctx, {int? chapter, int? page}) async {
    if (ctx.text.isEmpty) throw LLMException('Okunan kısımdan metin çıkarılamadı.');
    final (prov, model) = app.settings.state.config(LLMTier.smart);
    final out = await app.llm.complete(LLMConfig(prov, model),
        system: 'You output only valid JSON, with no commentary.', user: Prompts.bookCards(book.title, _tail(ctx.text), _existing(app, book)), maxTokens: 4000);
    var added = 0, updated = 0;
    for (final c in _parse(out)) {
      final had = app.bookCards.find(book.id, '${c['name']}') != null;
      app.bookCards.upsert(_toCard(book, c, chapter: chapter, page: page));
      had ? updated++ : added++;
    }
    return (added, updated);
  }

  /// Seçili terim için tek kart; kartı döner.
  static Future<BookCard> forTerm(AppState app, Book book, String term, BookContext ctx, {int? chapter, int? page}) async {
    if (ctx.text.isEmpty) throw LLMException('Okunan kısımdan metin çıkarılamadı.');
    final existing = app.bookCards.find(book.id, term);
    final (prov, model) = app.settings.state.config(LLMTier.fast);
    final out = await app.llm.complete(LLMConfig(prov, model),
        system: 'You output only valid JSON, with no commentary.',
        user: Prompts.bookCardFor(term, book.title, _tail(ctx.text), existing == null ? '' : '${existing.name}: ${existing.summary}'),
        maxTokens: 800);
    final cards = _parse(out);
    if (cards.isEmpty) throw LLMException('Bu terim için kart çıkarılamadı.');
    final c = Map<String, dynamic>.from(cards.first);
    c['name'] = (existing?.name ?? '${c['name']}').trim().isEmpty ? term : (existing?.name ?? c['name']);
    return app.bookCards.upsert(_toCard(book, c, chapter: chapter, page: page));
  }
}
