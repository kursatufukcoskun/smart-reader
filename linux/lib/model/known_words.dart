import '../core/iso_date.dart';
import 'synced_store.dart';

/// Dil öğrenme modunda "bildiğim kelime" (senkronlanır: known-words.json).
class KnownWord implements Syncable {
  @override
  final String id; // "<dil>:<kelime küçük harf>"
  final String lang, word;
  final String updatedAt;

  KnownWord({required this.lang, required this.word, String? updatedAt})
      : id = '$lang:$word',
        updatedAt = updatedAt ?? IsoDate.now();

  @override
  DateTime get stamp => IsoDate.parse(updatedAt);

  @override
  KnownWord withUpdated(String s) => KnownWord(lang: lang, word: word, updatedAt: s);

  @override
  Map<String, dynamic> toJson() => {'id': id, 'lang': lang, 'word': word, 'updatedAt': updatedAt};

  factory KnownWord.fromJson(Map<String, dynamic> j) =>
      KnownWord(lang: j['lang'] as String, word: j['word'] as String, updatedAt: j['updatedAt'] as String?);
}

class KnownWordStore extends SyncedStore<KnownWord> {
  KnownWordStore(super.dir) : super(name: 'known-words', fromJson: KnownWord.fromJson);

  Set<String>? _keys;
  List<KnownWord>? _keysFor;

  static final _trim = RegExp(r'^[^\p{L}\p{N}]+|[^\p{L}\p{N}]+$', unicode: true);

  /// Kelimeyi karşılaştırma biçimine getirir: küçük harf, çevresindeki noktalama atılmış.
  static String normalize(String w) => w.toLowerCase().replaceAll(_trim, '');

  Set<String> get _set {
    if (_keys == null || !identical(_keysFor, items)) {
      _keys = {for (final k in items) k.id.toUpperCase()};
      _keysFor = items;
    }
    return _keys!;
  }

  bool isKnown(String lang, String word) => _set.contains('$lang:${normalize(word)}'.toUpperCase());

  /// Kelimeleri bilinenlere ekler; eklenen sayıyı döner.
  int mark(String lang, Iterable<String> words) {
    var n = 0;
    for (final raw in words) {
      final w = normalize(raw);
      if (w.isEmpty || isKnown(lang, w)) continue;
      add(KnownWord(lang: lang, word: w));
      n++;
    }
    return n;
  }

  void unmark(String lang, String word) => deleteIds(['$lang:${normalize(word)}']);

  int countFor(String lang) => items.where((k) => k.lang == lang).length;
}
