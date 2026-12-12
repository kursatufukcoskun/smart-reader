import '../app/app_state.dart';
import '../model/enums.dart';
import '../model/highlight.dart';
import 'llm_client.dart';
import 'prompts.dart';

/// Vurgudan yapay zekâyla soru/cevap kartı üretip kelime defterine ekler. Kullanıcıya gösterilecek sonucu döner.
Future<String> makeFlashcardFromHighlight(AppState app, Highlight h) async {
  try {
    final (prov, model) = app.settings.state.config(LLMTier.fast);
    final out = await app.llm.complete(LLMConfig(prov, model), system: Prompts.assistantSystem, user: Prompts.flashcard(h.text, h.note, h.bookTitle), maxTokens: 600);
    final card = Prompts.parseFlashcard(out);
    if (card == null) return 'Kart üretilemedi, tekrar deneyin.';
    final ok = app.vocab.addCard(card.$1, card.$2, h.text, h.bookID, h.bookTitle);
    return ok ? 'Karta eklendi' : 'Bu kart zaten ekli';
  } catch (e) {
    return e is LLMException ? e.message : '$e';
  }
}
