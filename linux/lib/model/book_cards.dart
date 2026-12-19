import '../core/iso_date.dart';
import 'book.dart';
import 'highlight.dart';
import 'journal.dart';
import 'synced_store.dart';

enum CardKind {
  person('Kişi', 'person'),
  place('Yer', 'place'),
  concept('Kavram', 'concept'),
  org('Grup', 'org'),
  other('Diğer', 'other');

  final String title, wire;
  const CardKind(this.title, this.wire);

  static CardKind from(String? s) => CardKind.values.firstWhere((e) => e.wire == s, orElse: () => CardKind.other);
}

/// Kitap içi bilgi kartı (kişi, yer, kavram…): okunan yere kadar öğrenilenlerin özeti. Senkronlanır: bookcards.json.
class BookCard implements Syncable {
  @override
  final String id;
  final String bookID, name, summary;
  final CardKind kind;
  final List<String> aliases;
  final int? firstChapter, firstPage, asOfChapter, asOfPage;
  final String createdAt;
  final String? updatedAt;

  BookCard({
    String? id,
    required this.bookID,
    required this.name,
    this.summary = '',
    this.kind = CardKind.other,
    this.aliases = const [],
    this.firstChapter,
    this.firstPage,
    this.asOfChapter,
    this.asOfPage,
    String? createdAt,
    this.updatedAt,
  })  : id = id ?? newId(),
        createdAt = createdAt ?? IsoDate.now();

  @override
  DateTime get stamp => IsoDate.tryParse(updatedAt) ?? IsoDate.parse(createdAt);

  /// Kartın ilk göründüğü yer verilen konumdan ileride değilse okuyucuya gösterilir (spoiler koruması).
  bool visibleAt({int? chapter, int? page}) {
    if (chapter != null && firstChapter != null) return firstChapter! <= chapter;
    if (page != null && firstPage != null) return firstPage! <= page;
    return true;
  }

  static String norm(String s) => s.toLowerCase().replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ').trim();

  bool matches(String term) {
    final t = norm(term);
    if (t.isEmpty) return false;
    return norm(name) == t || aliases.any((a) => norm(a) == t);
  }

  BookCard copyWith({String? name, String? summary, CardKind? kind, List<String>? aliases, int? asOfChapter, int? asOfPage, String? updatedAt}) => BookCard(
        id: id,
        bookID: bookID,
        name: name ?? this.name,
        summary: summary ?? this.summary,
        kind: kind ?? this.kind,
        aliases: aliases ?? this.aliases,
        firstChapter: firstChapter,
        firstPage: firstPage,
        asOfChapter: asOfChapter ?? this.asOfChapter,
        asOfPage: asOfPage ?? this.asOfPage,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
      );

  @override
  BookCard withUpdated(String s) => copyWith(updatedAt: s);

  @override
  Map<String, dynamic> toJson() => {
        'id': id,
        'bookID': bookID,
        'name': name,
        'kind': kind.wire,
        if (aliases.isNotEmpty) 'aliases': aliases,
        'summary': summary,
        if (firstChapter != null) 'firstChapter': firstChapter,
        if (firstPage != null) 'firstPage': firstPage,
        if (asOfChapter != null) 'asOfChapter': asOfChapter,
        if (asOfPage != null) 'asOfPage': asOfPage,
        'createdAt': createdAt,
        if (updatedAt != null) 'updatedAt': updatedAt,
      };

  factory BookCard.fromJson(Map<String, dynamic> j) => BookCard(
        id: j['id'] as String,
        bookID: j['bookID'] as String,
        name: j['name'] as String,
        summary: (j['summary'] as String?) ?? '',
        kind: CardKind.from(j['kind'] as String?),
        aliases: (j['aliases'] as List?)?.cast<String>() ?? const [],
        firstChapter: (j['firstChapter'] as num?)?.toInt(),
        firstPage: (j['firstPage'] as num?)?.toInt(),
        asOfChapter: (j['asOfChapter'] as num?)?.toInt(),
        asOfPage: (j['asOfPage'] as num?)?.toInt(),
        createdAt: j['createdAt'] as String?,
        updatedAt: j['updatedAt'] as String?,
      );
}

class BookCardStore extends SyncedStore<BookCard> {
  BookCardStore(super.dir) : super(name: 'bookcards', fromJson: BookCard.fromJson);

  List<BookCard> forBook(String bookID) {
    final l = items.where((c) => c.bookID.toUpperCase() == bookID.toUpperCase()).toList();
    l.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return l;
  }

  List<BookCard> visibleFor(String bookID, {int? chapter, int? page}) => forBook(bookID).where((c) => c.visibleAt(chapter: chapter, page: page)).toList();

  BookCard? find(String bookID, String term) => forBook(bookID).where((c) => c.matches(term)).firstOrNull;

  void deleteBook(String bookID) => deleteIds(forBook(bookID).map((c) => c.id).toList());

  /// Aynı adlı/takma adlı kart varsa günceller, yoksa ekler; sonucu döner.
  BookCard upsert(BookCard incoming) {
    final existing = find(incoming.bookID, incoming.name) ?? incoming.aliases.map((a) => find(incoming.bookID, a)).whereType<BookCard>().firstOrNull;
    if (existing == null) {
      add(incoming);
      return incoming;
    }
    final aliases = {...existing.aliases, ...incoming.aliases}.where((a) => !BookCard.norm(a).isEmpty && BookCard.norm(a) != BookCard.norm(existing.name)).toList();
    final merged = existing.copyWith(
      summary: incoming.summary.isEmpty ? existing.summary : incoming.summary,
      kind: incoming.kind == CardKind.other ? existing.kind : incoming.kind,
      aliases: aliases,
      asOfChapter: incoming.asOfChapter,
      asOfPage: incoming.asOfPage,
    );
    update(merged);
    return merged;
  }

  /// Bu kartın diğer kitaplardaki kartlar, vurgular ve okuma günlüğüyle eşleşmeleri.
  List<CrossBookMatch> crossBookMatches(
    BookCard card, {
    required List<Book> books,
    required List<Highlight> highlights,
    required List<JournalEntry> journal,
  }) {
    final titles = {for (final b in books) b.id.toUpperCase(): b.title};
    final selfKey = card.bookID.toUpperCase();
    final terms = [card.name, ...card.aliases].map(BookCard.norm).where((t) => t.isNotEmpty).toSet();
    final longTerms = terms.where((t) => t.length >= 3).toList();
    final out = <CrossBookMatch>[];

    for (final other in items) {
      if (other.bookID.toUpperCase() == selfKey) continue;
      if (terms.any((t) => other.matches(t))) {
        out.add(CrossBookMatch(
          bookTitle: titles[other.bookID.toUpperCase()] ?? 'Diğer kitap',
          sourceKind: 'Kart',
          snippet: other.summary.isEmpty ? other.name : other.summary,
        ));
      }
    }
    if (longTerms.isNotEmpty) {
      bool containsTerm(String raw) {
        final n = ' ${BookCard.norm(raw)} ';
        return longTerms.any((t) => n.contains(' $t '));
      }

      for (final h in highlights) {
        if (out.length >= 8) break;
        if (h.bookID.toUpperCase() == selfKey || h.isInsight) continue;
        if (containsTerm(h.text) || containsTerm(h.note)) {
          out.add(CrossBookMatch(
            bookTitle: titles[h.bookID.toUpperCase()] ?? 'Diğer kitap',
            sourceKind: 'Vurgu',
            snippet: h.note.isNotEmpty ? '${h.text} — ${h.note}' : h.text,
          ));
        }
      }
      for (final j in journal) {
        if (out.length >= 10) break;
        if (j.bookID.toUpperCase() == selfKey || j.note.isEmpty) continue;
        if (containsTerm(j.note)) {
          out.add(CrossBookMatch(
            bookTitle: titles[j.bookID.toUpperCase()] ?? 'Diğer kitap',
            sourceKind: 'Günlük',
            snippet: '${j.chapterTitle}: ${j.note}',
          ));
        }
      }
    }
    return out;
  }

  /// En az 2 farklı kitapta ortak geçen kavramlar (kitaplar arası bilgi ağı).
  List<SharedConcept> sharedConcepts(List<Book> books) {
    final titles = {for (final b in books) b.id.toUpperCase(): b.title};
    final groups = <String, List<BookCard>>{};
    for (final c in items) {
      final key = BookCard.norm(c.name);
      if (key.isEmpty) continue;
      groups.putIfAbsent(key, () => []).add(c);
    }
    final out = <SharedConcept>[];
    for (final entry in groups.entries) {
      final byBook = <String, BookCard>{};
      for (final c in entry.value) {
        byBook.putIfAbsent(c.bookID.toUpperCase(), () => c);
      }
      if (byBook.length < 2) continue;
      final first = byBook.values.first;
      out.add(SharedConcept(
        name: first.name,
        kind: first.kind,
        mentions: [
          for (final e in byBook.entries) (titles[e.key] ?? 'Kitap', e.value.summary),
        ],
      ));
    }
    out.sort((a, b) => b.mentions.length.compareTo(a.mentions.length));
    return out;
  }
}

class CrossBookMatch {
  final String bookTitle, sourceKind, snippet;
  const CrossBookMatch({required this.bookTitle, required this.sourceKind, required this.snippet});
}

class SharedConcept {
  final String name;
  final CardKind kind;
  final List<(String bookTitle, String summary)> mentions;
  const SharedConcept({required this.name, required this.kind, required this.mentions});
}
