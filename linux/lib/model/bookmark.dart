import '../core/iso_date.dart';
import 'synced_store.dart';

class Bookmark implements Syncable {
  @override
  final String id;
  final String bookID;
  final String bookTitle;
  final String snippet;
  final int? chapter;
  final double? fraction;
  final int? page;
  final String location;
  final String createdAt;
  final String? updatedAt;

  /// Sohbet yanıtından kaydedilen not (yer imi düğmesiyle açılıp kapanan klasik yer imi değildir).
  final bool? isNote;

  Bookmark({
    String? id,
    required this.bookID,
    required this.bookTitle,
    required this.snippet,
    this.chapter,
    this.fraction,
    this.page,
    required this.location,
    String? createdAt,
    this.updatedAt,
    this.isNote,
  })  : id = id ?? newId(),
        createdAt = createdAt ?? IsoDate.now();

  @override
  DateTime get stamp => IsoDate.tryParse(updatedAt) ?? IsoDate.parse(createdAt);

  (num, double) get sortKey => chapter != null ? (chapter!, fraction ?? 0) : (page ?? 0, 0);

  @override
  Bookmark withUpdated(String s) => Bookmark(
        id: id.toUpperCase(),
        bookID: bookID.toUpperCase(),
        bookTitle: bookTitle,
        snippet: snippet,
        chapter: chapter,
        fraction: fraction,
        page: page,
        location: location,
        createdAt: createdAt,
        updatedAt: s,
        isNote: isNote,
      );

  @override
  Map<String, dynamic> toJson() => {
        'id': id,
        'bookID': bookID,
        'bookTitle': bookTitle,
        'snippet': snippet,
        if (chapter != null) 'chapter': chapter,
        if (fraction != null) 'fraction': fraction,
        if (page != null) 'page': page,
        'location': location,
        'createdAt': createdAt,
        if (updatedAt != null) 'updatedAt': updatedAt,
        if (isNote != null) 'isNote': isNote,
      };

  factory Bookmark.fromJson(Map<String, dynamic> j) => Bookmark(
        id: j['id'] as String,
        bookID: j['bookID'] as String,
        bookTitle: (j['bookTitle'] as String?) ?? '',
        snippet: (j['snippet'] as String?) ?? '',
        chapter: (j['chapter'] as num?)?.toInt(),
        fraction: (j['fraction'] as num?)?.toDouble(),
        page: (j['page'] as num?)?.toInt(),
        location: (j['location'] as String?) ?? '',
        createdAt: (j['createdAt'] as String?) ?? IsoDate.now(),
        updatedAt: j['updatedAt'] as String?,
        isNote: j['isNote'] as bool?,
      );
}

class BookmarkStore extends SyncedStore<Bookmark> {
  BookmarkStore(super.dir) : super(name: 'bookmarks', fromJson: Bookmark.fromJson);

  List<Bookmark> forBook(String bookID) {
    final l = items.where((b) => b.bookID.toUpperCase() == bookID.toUpperCase()).toList();
    l.sort((a, b) {
      final c = a.sortKey.$1.compareTo(b.sortKey.$1);
      return c != 0 ? c : a.sortKey.$2.compareTo(b.sortKey.$2);
    });
    return l;
  }

  void deleteBook(String bookID) =>
      deleteIds(items.where((b) => b.bookID.toUpperCase() == bookID.toUpperCase()).map((b) => b.id).toList());
}
