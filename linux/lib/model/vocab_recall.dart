import '../core/iso_date.dart';
import '../core/language_detect.dart';
import 'synced_store.dart';
import 'vocab.dart';

/// Defterdeki bir kelimenin bir kitapta hangi bölümlerde karşılaşıldığı (senkronlanır: encounters.json).
/// Kelime kaydından ayrı tutulur: yalnızca "göründü" bilgisi, başka cihazda yapılmış bir tekrarın üzerine yazmasın.
class VocabEncounter implements Syncable {
  @override
  final String id; // "<kelimeId>|<kitapId>"
  final String vocabID, bookID;
  final List<int> chapters;
  final String updatedAt;

  VocabEncounter({required String vocabID, required String bookID, required this.chapters, String? updatedAt})
      : vocabID = vocabID.toUpperCase(),
        bookID = bookID.toUpperCase(),
        id = '${vocabID.toUpperCase()}|${bookID.toUpperCase()}',
        updatedAt = updatedAt ?? IsoDate.now();

  @override
  DateTime get stamp => IsoDate.parse(updatedAt);

  @override
  VocabEncounter withUpdated(String s) => VocabEncounter(vocabID: vocabID, bookID: bookID, chapters: chapters, updatedAt: s);

  @override
  Map<String, dynamic> toJson() => {'id': id, 'vocabID': vocabID, 'bookID': bookID, 'chapters': chapters, 'updatedAt': updatedAt};

  factory VocabEncounter.fromJson(Map<String, dynamic> j) => VocabEncounter(
      vocabID: j['vocabID'] as String,
      bookID: j['bookID'] as String,
      chapters: [for (final c in (j['chapters'] as List? ?? [])) (c as num).toInt()],
      updatedAt: j['updatedAt'] as String?);
}

class EncounterStore extends SyncedStore<VocabEncounter> {
  EncounterStore(super.dir) : super(name: 'encounters', fromJson: VocabEncounter.fromJson);

  /// Aynı bölüm yeniden okununca sayı artmaz.
  void record(String vocabID, String bookID, int chapter) {
    final id = '${vocabID.toUpperCase()}|${bookID.toUpperCase()}';
    final cur = items.where((e) => e.id == id).firstOrNull;
    if (cur == null) {
      add(VocabEncounter(vocabID: vocabID, bookID: bookID, chapters: [chapter]));
    } else if (!cur.chapters.contains(chapter)) {
      update(VocabEncounter(vocabID: vocabID, bookID: bookID, chapters: [...cur.chapters, chapter]..sort()));
    }
  }

  /// "3 kitapta, 7 bölümde karşına çıktı"; henüz yalnızca bir yerde görüldüyse null.
  String? summary(String vocabID) {
    final mine = items.where((e) => e.vocabID == vocabID.toUpperCase() && e.chapters.isNotEmpty);
    final books = mine.length, chapters = mine.fold(0, (n, e) => n + e.chapters.length);
    if (chapters < 2) return null;
    return books > 1 ? '$books kitapta, $chapters bölümde karşına çıktı' : '$chapters bölümde karşına çıktı';
  }
}

/// Okurken altı çizilecek defter kelimeleri.
class VocabRecall {
  final _langs = <String, String?>{};

  String? _langOf(VocabEntry e) => _langs.putIfAbsent('${e.id}|${e.paragraph.length}', () {
        final t = '${e.paragraph} ${e.word}';
        return LanguageDetect.detect(t.length > 600 ? t.substring(0, 600) : t)?.code;
      });

  /// Soru/cevap kartları ve iyice pekişmiş (kutu 5, vadesi gelmemiş) kelimeler gösterilmez;
  /// başka dilden kelimeler (ör. Almanca kitapta İngilizce "die") elenir.
  List<List<String>> wordsFor(Iterable<VocabEntry> entries, String bookID, String? bookLang) => [
        for (final e in entries)
          if (!e.isCard && e.word.trim().isNotEmpty && (e.box < 5 || e.isDue) && _sameLang(e, bookID, bookLang)) [e.id, e.word.trim()]
      ];

  bool _sameLang(VocabEntry e, String bookID, String? bookLang) {
    if (bookLang == null || e.bookID?.toUpperCase() == bookID.toUpperCase()) return true;
    final l = _langOf(e);
    return l == null || l == bookLang;
  }
}
