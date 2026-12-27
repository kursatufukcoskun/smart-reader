import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app/app_state.dart';
import '../model/book.dart';
import 'reader/pdf_reader_page.dart';
import 'reader/reader_page.dart';

/// Kitabı açar. Bulutta duran (indirilmemiş) kitap önce Drive'dan indirilir.
Future<void> openBook(BuildContext context, String bookId, {String? highlightId}) async {
  final app = context.read<AppState>();
  final nav = Navigator.of(context);
  final messenger = ScaffoldMessenger.of(context);
  var book = app.library.book(bookId);
  if (book == null) return;
  if (book.isRemoteOnly) {
    final percent = ValueNotifier<int?>(null);
    final title = book.title;
    messenger.showSnackBar(SnackBar(
        duration: const Duration(minutes: 30), // indirme bitince elle kapatılır
        content: ValueListenableBuilder<int?>(
            valueListenable: percent, builder: (_, v, _) => Text('İndiriliyor: $title${v == null ? '…' : ' %$v'}'))) );
    try {
      await app.sync.downloadBook(bookId, onProgress: (f) => percent.value = (f * 100).floor().clamp(0, 100));
    } catch (e) {
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(SnackBar(content: Text('$e')));
      return;
    }
    messenger.hideCurrentSnackBar();
    book = app.library.book(bookId);
    if (book == null || book.isRemoteOnly) return;
  }
  nav.push(MaterialPageRoute<void>(builder: (_) => _reader(book!, highlightId)));
}

Widget _reader(Book b, String? highlightId) =>
    b.isPdf ? PdfReaderPage(bookId: b.id, jumpToHighlightId: highlightId) : ReaderPage(bookId: b.id, jumpToHighlightId: highlightId);
