import 'book.dart';
import 'book_cards.dart';
import 'highlight.dart';
import 'journal.dart';
import 'reading_tracker.dart';

/// Obsidian / Logseq uyumlu zengin Markdown bilgi tabanı dışa aktarıcısı.
class BookMarkdownExporter {
  static String _yamlEsc(String s) => s.replaceAll('"', '\\"').replaceAll('\n', ' ').trim();

  static String _wikiLink(String text, List<String> cardNames) {
    if (cardNames.isEmpty || text.isEmpty) return text;
    var out = text;
    final sorted = cardNames.where((n) => n.trim().length >= 3).toList()..sort((a, b) => b.length.compareTo(a.length));
    for (final name in sorted) {
      final esc = RegExp.escape(name.trim());
      final re = RegExp('(?<!\\[\\[)\\b($esc)\\b(?!\\]\\])', caseSensitive: false, unicode: true);
      out = out.replaceFirstMapped(re, (m) => '[[${m.group(1)}]]');
    }
    return out;
  }

  static String export({
    required Book book,
    required double totalSeconds,
    required List<Highlight> highlights,
    required List<JournalEntry> journal,
    required List<BookCard> cards,
  }) {
    final now = DateTime.now();
    final dateStr = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final tags = ['smart-reader', ...(book.tags ?? const <String>[])].map((t) => t.trim().replaceAll(' ', '-')).where((t) => t.isNotEmpty).toSet().toList();
    final cardNames = cards.map((c) => c.name).toList();
    final marks = highlights.where((h) => !h.isInsight).toList();
    final insights = highlights.where((h) => h.isInsight).toList();

    final sb = StringBuffer()
      ..writeln('---')
      ..writeln('title: "${_yamlEsc(book.title)}"')
      ..writeln('author: "${_yamlEsc(book.author)}"')
      ..writeln('tags: [${tags.join(', ')}]');
    if (book.series != null && book.series!.isNotEmpty) {
      sb.writeln('series: "${_yamlEsc(book.series!)}"');
    }
    sb
      ..writeln('progress: ${(book.progress * 100).round()}%')
      ..writeln('reading_minutes: ${(totalSeconds / 60).round()}')
      ..writeln('exported_at: $dateStr')
      ..writeln('---')
      ..writeln()
      ..writeln('# ${book.title}')
      ..writeln('> ${[
        if (book.author.isNotEmpty) 'Yazar: ${book.author}',
        'Okuma süresi: ${durationText(totalSeconds)}',
        'Vurgu: ${marks.length}',
        if (cards.isNotEmpty) 'Kavram kartı: ${cards.length}',
      ].join(' · ')}')
      ..writeln();

    if (cards.isNotEmpty) {
      sb.writeln('## Kavram Kartları');
      for (final c in cards) {
        final aliasText = c.aliases.isEmpty ? '' : ' · diğer adlar: ${c.aliases.join(', ')}';
        sb.writeln('- **[[${c.name}]]** *(${c.kind.title}$aliasText)*: ${_wikiLink(c.summary, cardNames.where((n) => n != c.name).toList())}');
      }
      sb.writeln();
    }

    if (journal.isNotEmpty || marks.isNotEmpty) {
      sb.writeln('## Bölüm Notları & Vurgular');
      final chapters = <int>{
        ...journal.map((j) => j.chapter),
        ...marks.where((h) => h.chapter != null).map((h) => h.chapter!),
      }.toList()
        ..sort();
      final ungrouped = marks.where((h) => h.chapter == null).toList();

      for (final ch in chapters) {
        final jList = journal.where((j) => j.chapter == ch).toList();
        final hList = marks.where((h) => h.chapter == ch).toList();
        final heading = jList.isNotEmpty && jList.first.chapterTitle.isNotEmpty
            ? jList.first.chapterTitle
            : (hList.isNotEmpty && hList.first.location.isNotEmpty ? hList.first.location : 'Bölüm ${ch + 1}');
        sb.writeln();
        sb.writeln('### $heading');
        for (final j in jList) {
          final mood = j.mood != null && j.mood!.isNotEmpty ? ' (${j.mood})' : '';
          sb.writeln('> ✍️ **Okuma günlüğü$mood:** ${_wikiLink(j.note, cardNames)}');
        }
        for (final h in hList) {
          sb.writeln('- "${_wikiLink(h.text.replaceAll('\n', ' ').trim(), cardNames)}"');
          if (h.note.isNotEmpty) sb.writeln('  - Not: ${_wikiLink(h.note.trim(), cardNames)}');
        }
      }

      if (ungrouped.isNotEmpty) {
        sb.writeln();
        sb.writeln('### Sayfa Vurguları');
        for (final h in ungrouped) {
          final loc = h.location.isEmpty ? '' : ' *(${h.location})*';
          sb.writeln('- "${_wikiLink(h.text.replaceAll('\n', ' ').trim(), cardNames)}"$loc');
          if (h.note.isNotEmpty) sb.writeln('  - Not: ${_wikiLink(h.note.trim(), cardNames)}');
        }
      }
      sb.writeln();
    }

    if (insights.isNotEmpty) {
      sb.writeln('## Yapay Zekâ İçgörüleri');
      for (final h in insights) {
        sb.writeln('- ${_wikiLink(h.text.trim(), cardNames)}');
      }
      sb.writeln();
    }

    return sb.toString();
  }

  static String suggestedFileName(Book book) {
    final clean = book.title.replaceAll(RegExp(r'[^\p{L}\p{N}\s\-_]+', unicode: true), '').trim().replaceAll(RegExp(r'\s+'), '-');
    return '${clean.isEmpty ? 'kitap-notlari' : clean}.md';
  }
}
