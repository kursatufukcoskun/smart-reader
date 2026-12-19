import '../core/iso_date.dart';
import 'synced_store.dart';

/// Bölüm sonu nefes anı / okuma günlüğü kaydı. Senkronlanır: journal.json.
class JournalEntry implements Syncable {
  @override
  final String id;
  final String bookID;
  final int chapter;
  final String chapterTitle;
  final String? mood;
  final String note;
  final String createdAt;
  final String? updatedAt;

  JournalEntry({
    String? id,
    required this.bookID,
    required this.chapter,
    required this.chapterTitle,
    this.mood,
    required this.note,
    String? createdAt,
    this.updatedAt,
  })  : id = id ?? newId(),
        createdAt = createdAt ?? IsoDate.now();

  static const List<(String emoji, String label)> moods = [
    ('💡', 'İlham'),
    ('🔥', 'Heyecan'),
    ('🤔', 'Düşündürücü'),
    ('❤️', 'Dokunaklı'),
    ('😮', 'Şaşırtıcı'),
    ('🌙', 'Dingin'),
  ];

  @override
  DateTime get stamp => IsoDate.tryParse(updatedAt) ?? IsoDate.parse(createdAt);

  JournalEntry copyWith({String? chapterTitle, String? mood, String? note, String? updatedAt}) => JournalEntry(
        id: id,
        bookID: bookID,
        chapter: chapter,
        chapterTitle: chapterTitle ?? this.chapterTitle,
        mood: mood ?? this.mood,
        note: note ?? this.note,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
      );

  @override
  JournalEntry withUpdated(String s) => copyWith(updatedAt: s);

  @override
  Map<String, dynamic> toJson() => {
        'id': id,
        'bookID': bookID,
        'chapter': chapter,
        'chapterTitle': chapterTitle,
        if (mood != null && mood!.isNotEmpty) 'mood': mood,
        'note': note,
        'createdAt': createdAt,
        if (updatedAt != null) 'updatedAt': updatedAt,
      };

  factory JournalEntry.fromJson(Map<String, dynamic> j) => JournalEntry(
        id: j['id'] as String,
        bookID: j['bookID'] as String,
        chapter: (j['chapter'] as num?)?.toInt() ?? 0,
        chapterTitle: (j['chapterTitle'] as String?) ?? '',
        mood: j['mood'] as String?,
        note: (j['note'] as String?) ?? '',
        createdAt: (j['createdAt'] as String?) ?? IsoDate.now(),
        updatedAt: j['updatedAt'] as String?,
      );
}

class JournalStore extends SyncedStore<JournalEntry> {
  JournalStore(super.dir) : super(name: 'journal', fromJson: JournalEntry.fromJson);

  List<JournalEntry> forBook(String bookID) {
    final k = bookID.toUpperCase();
    return items.where((e) => e.bookID.toUpperCase() == k).toList()
      ..sort((a, b) => a.chapter != b.chapter ? a.chapter.compareTo(b.chapter) : a.createdAt.compareTo(b.createdAt));
  }

  JournalEntry? forChapter(String bookID, int chapter) {
    final k = bookID.toUpperCase();
    for (final e in items) {
      if (e.bookID.toUpperCase() == k && e.chapter == chapter) return e;
    }
    return null;
  }

  void upsert({required String bookID, required int chapter, required String chapterTitle, String? mood, required String note}) {
    final trimmed = note.trim();
    final existing = forChapter(bookID, chapter);
    if (trimmed.isEmpty && (mood == null || mood.isEmpty)) {
      if (existing != null) deleteIds([existing.id]);
      return;
    }
    if (existing != null) {
      update(existing.copyWith(chapterTitle: chapterTitle, mood: mood, note: trimmed));
    } else {
      add(JournalEntry(bookID: bookID, chapter: chapter, chapterTitle: chapterTitle, mood: mood, note: trimmed));
    }
  }

  void deleteBook(String bookID) => deleteIds(forBook(bookID).map((e) => e.id).toList());
}
