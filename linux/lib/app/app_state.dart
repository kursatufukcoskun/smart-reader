import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../ai/ai_usage.dart';
import '../ai/assistant.dart';
import '../ai/llm_client.dart';
import '../core/article_importer.dart';
import '../core/device_id.dart';
import '../core/language_detect.dart';
import '../model/enums.dart';
import '../model/book.dart';
import '../model/book_cards.dart';
import '../model/journal.dart';
import '../model/bookmark.dart';
import '../model/focus.dart';
import '../model/highlight.dart';
import '../model/known_words.dart';
import '../model/highlight_reviews.dart';
import '../model/wishlist.dart';
import '../model/library_store.dart';
import '../model/reading_tracker.dart';
import '../model/secrets.dart';
import '../model/settings.dart';
import '../model/vocab.dart';
import '../model/vocab_recall.dart';
import '../speech/gemini_tts.dart';
import '../speech/speech_controller.dart';
import '../sync/google_auth.dart';
import '../sync/sync_manager.dart';

/// Uygulamanın tüm kalıcı durumu ve servisleri (tek örnek).
class AppState {
  final Directory dir;
  final Secrets secrets;
  final ReaderSettings settings;
  final LibraryStore library;
  final HighlightStore highlights;
  final BookmarkStore bookmarks;
  final VocabStore vocab;
  final ReadingTracker tracker;
  final GoogleAuth auth;
  final SyncManager sync;
  final LLMClient llm;
  final AiUsageStore aiUsage;
  final ResponseCache cache;
  final String deviceID;
  final GeminiTts geminiTts;
  final FocusController focus;
  final KnownWordStore knownWords;
  final BookCardStore bookCards;
  final JournalStore journal;
  final EncounterStore encounters;
  final HighlightReviewStore hlReviews;
  String deviceLabel;
  final RecommendationStore recs;

  AppState._(this.dir, this.secrets, this.settings, this.library, this.highlights, this.bookmarks, this.vocab, this.tracker, this.auth,
      this.sync, this.llm, this.aiUsage, this.cache, this.deviceID, this.geminiTts, this.focus, this.knownWords, this.bookCards, this.journal, this.encounters, this.hlReviews, this.recs, this.deviceLabel);

  Future<void> setDeviceLabel(String v) async {
    deviceLabel = v.trim().isEmpty ? 'Linux' : v.trim();
    sync.deviceLabel = deviceLabel;
    await File(p.join(dir.path, 'device-label')).writeAsString(deviceLabel);
  }

  SpeechController newSpeech() => SpeechController(settings, llm, cache, geminiTts);

  /// Kitap sayfasından çıkınca ya da yeni istek için taze bir AI paneli.
  AIAssistant newAssistant() => AIAssistant(llm, cache);

  static Future<AppState> create() async {
    final support = await getApplicationSupportDirectory();
    final dir = Directory(p.join(support.path, 'Reader'));
    await dir.create(recursive: true);
    final labelFile = File(p.join(dir.path, 'device-label'));
    final label = await labelFile.exists() ? (await labelFile.readAsString()).trim() : 'Linux';
    final secrets = Secrets(dir);
    await secrets.load();
    final device = await loadDeviceId(dir);
    final settings = ReaderSettings(dir);
    final library = LibraryStore(dir);
    final highlights = HighlightStore(dir);
    final bookmarks = BookmarkStore(dir);
    final vocab = VocabStore(dir);
    final tracker = ReadingTracker(dir, device);
    final knownWords = KnownWordStore(dir);
    final bookCards = BookCardStore(dir);
    final journal = JournalStore(dir);
    final encounters = EncounterStore(dir);
    await Future.wait([settings.load(), library.load(), highlights.load(), bookmarks.load(), vocab.load(), tracker.load(), knownWords.load(), bookCards.load(), journal.load(), encounters.load()]);
    final auth = GoogleAuth(secrets);
    final sync = SyncManager(
      auth: auth,
      library: library,
      highlights: highlights,
      vocab: vocab,
      knownWords: knownWords,
      bookCards: bookCards,
      journal: journal,
      encounters: encounters,
      bookmarks: bookmarks,
      tracker: tracker,
      settings: settings,
      dir: dir,
      deviceLabel: label.isEmpty ? 'Linux' : label,
    );
    final aiUsage = AiUsageStore(dir);
    final app = AppState._(dir, secrets, settings, library, highlights, bookmarks, vocab, tracker, auth, sync, LLMClient(secrets, usage: aiUsage), aiUsage,
        ResponseCache(dir), device, GeminiTts(secrets, dir), FocusController(dir, tracker, highlights), knownWords, bookCards, journal, encounters, HighlightReviewStore(dir), RecommendationStore(dir), label.isEmpty ? 'Linux' : label);
    await Future.wait([app.aiUsage.load(), app.focus.load(), app.hlReviews.load(), app.recs.load()]);
    vocab.onMastered = (e) {
      final sample = '${e.paragraph} ${e.word}';
      final lang = (LanguageDetect.detect(sample.length > 600 ? sample.substring(0, 600) : sample) ?? TargetLanguage.en).code;
      knownWords.mark(lang, [e.word]);
    };
    if (auth.isSignedIn) sync.syncSoon();
    return app;
  }

  /// Web adresinden kitap ekler: PDF/EPUB bağlantısıysa dosya olduğu gibi, web sayfasıysa makale metni tek bölümlük EPUB olarak.
  Future<Book> importArticle(String address) async {
    final work = Directory(p.join(Directory.systemTemp.path, 'smart-reader-articles'));
    final file = await ArticleImporter.fetch(address, work);
    try {
      return await library.importFile(file);
    } finally {
      if (await file.exists()) await file.delete();
    }
  }
}
