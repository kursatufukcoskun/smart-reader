import '../core/iso_date.dart';
import 'enums.dart';
import 'synced_store.dart';

class Highlight implements Syncable {
  @override
  final String id;
  final String bookID;
  final String bookTitle;
  final String text;
  final String note;
  final HighlightColor color;
  final HighlightStyle? style;

  /// null = kullanıcı vurgusu; "insight" = yapay zekâ içgörüsü.
  final String? kind;
  final String createdAt;
  final int? chapter;
  final int? start;
  final int? end;
  final int? page;
  final List<List<double>>? rects;
  final String location;
  final String? updatedAt;

  Highlight({
    String? id,
    required this.bookID,
    required this.bookTitle,
    required this.text,
    this.note = '',
    this.color = HighlightColor.yellow,
    this.style,
    this.kind,
    String? createdAt,
    this.chapter,
    this.start,
    this.end,
    this.page,
    this.rects,
    this.location = '',
    this.updatedAt,
  })  : id = id ?? newId(),
        createdAt = createdAt ?? IsoDate.now();

  HighlightStyle get effectiveStyle => style ?? HighlightStyle.highlight;
  bool get isInsight => kind == 'insight';

  @override
  DateTime get stamp => IsoDate.tryParse(updatedAt) ?? IsoDate.parse(createdAt);

  @override
  Highlight withUpdated(String stampIso) => copyWith(id: id.toUpperCase(), bookID: bookID.toUpperCase(), updatedAt: stampIso);

  /// Sıralama anahtarı: EPUB'da (bölüm, başlangıç), PDF'te (sayfa, -y).
  (int, int) get sortKey {
    if (chapter != null) return (chapter!, start ?? 0);
    if (page != null) return (page!, -((rects?.firstOrNull?.elementAtOrNull(1) ?? 0).toInt()));
    return (0, 0);
  }

  Highlight copyWith({
    String? id,
    String? bookID,
    String? note,
    HighlightColor? color,
    HighlightStyle? style,
    String? updatedAt,
  }) =>
      Highlight(
        id: id ?? this.id,
        bookID: bookID ?? this.bookID,
        bookTitle: bookTitle,
        text: text,
        note: note ?? this.note,
        color: color ?? this.color,
        style: style ?? this.style,
        kind: kind,
        createdAt: createdAt,
        chapter: chapter,
        start: start,
        end: end,
        page: page,
        rects: rects,
        location: location,
        updatedAt: updatedAt ?? this.updatedAt,
      );

  @override
  Map<String, dynamic> toJson() => {
        'id': id,
        'bookID': bookID,
        'bookTitle': bookTitle,
        'text': text,
        'note': note,
        'color': color.name,
        if (style != null) 'style': style!.name,
        if (kind != null) 'kind': kind,
        'createdAt': createdAt,
        if (chapter != null) 'chapter': chapter,
        if (start != null) 'start': start,
        if (end != null) 'end': end,
        if (page != null) 'page': page,
        if (rects != null) 'rects': rects,
        'location': location,
        if (updatedAt != null) 'updatedAt': updatedAt,
      };

  factory Highlight.fromJson(Map<String, dynamic> j) => Highlight(
        id: j['id'] as String,
        bookID: j['bookID'] as String,
        bookTitle: (j['bookTitle'] as String?) ?? '',
        text: (j['text'] as String?) ?? '',
        note: (j['note'] as String?) ?? '',
        color: HighlightColor.from(j['color'] as String?),
        style: HighlightStyle.from(j['style'] as String?),
        kind: j['kind'] as String?,
        createdAt: (j['createdAt'] as String?) ?? IsoDate.now(),
        chapter: (j['chapter'] as num?)?.toInt(),
        start: (j['start'] as num?)?.toInt(),
        end: (j['end'] as num?)?.toInt(),
        page: (j['page'] as num?)?.toInt(),
        rects: (j['rects'] as List?)?.map((r) => (r as List).map((e) => (e as num).toDouble()).toList()).toList(),
        location: (j['location'] as String?) ?? '',
        updatedAt: j['updatedAt'] as String?,
      );
}

class HighlightStore extends SyncedStore<Highlight> {
  HighlightStore(super.dir) : super(name: 'highlights', fromJson: Highlight.fromJson);

  Highlight? byId(String id) => items.where((h) => h.id.toUpperCase() == id.toUpperCase()).firstOrNull;

  List<Highlight> get userItems => items.where((h) => !h.isInsight).toList();

  List<Highlight> forBook(String bookID) {
    final l = items.where((h) => h.bookID.toUpperCase() == bookID.toUpperCase()).toList();
    l.sort((a, b) {
      final c = a.sortKey.$1.compareTo(b.sortKey.$1);
      return c != 0 ? c : a.sortKey.$2.compareTo(b.sortKey.$2);
    });
    return l;
  }

  /// İçgörüleri ekler; aynı kitapta aynı metin varsa atlar. Eklenen sayıyı döner.
  int addInsights(List<String> texts,
      {required String bookID, required String bookTitle, int? chapter, int? page, required String location}) {
    var n = 0;
    for (final raw in texts) {
      final t = raw.replaceAll('**', '').trim();
      if (t.isEmpty) continue;
      if (items.any((h) => h.isInsight && h.bookID.toUpperCase() == bookID.toUpperCase() && h.text.toLowerCase() == t.toLowerCase())) {
        continue;
      }
      add(Highlight(bookID: bookID, bookTitle: bookTitle, text: t, kind: 'insight', chapter: chapter, page: page, location: location));
      n++;
    }
    return n;
  }

  void deleteBook(String bookID) =>
      deleteIds(items.where((h) => h.bookID.toUpperCase() == bookID.toUpperCase()).map((h) => h.id).toList());

  String exportMarkdown() {
    final out = StringBuffer('# Vurgular ve notlar\n');
    final grouped = <String, List<Highlight>>{};
    for (final h in items) {
      grouped.putIfAbsent(h.bookID.toUpperCase(), () => []).add(h);
    }
    final groups = grouped.values.toList()..sort((a, b) => a.first.bookTitle.compareTo(b.first.bookTitle));
    for (final list in groups) {
      out.write('\n## ${list.first.bookTitle}\n');
      list.sort((a, b) {
        final c = a.sortKey.$1.compareTo(b.sortKey.$1);
        return c != 0 ? c : a.sortKey.$2.compareTo(b.sortKey.$2);
      });
      for (final h in list) {
        final quote = h.text.replaceAll('\n', ' ');
        out.write(h.isInsight ? '\n> ✨ *Yapay zekâ içgörüsü:* $quote\n' : '\n> $quote\n');
        if (h.location.isNotEmpty) out.write('\n*${h.location}*\n');
        if (h.note.isNotEmpty) out.write('\n**Not:** ${h.note}\n');
      }
    }
    return out.toString();
  }
}
