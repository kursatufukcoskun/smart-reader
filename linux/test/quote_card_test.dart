import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:smart_reader/model/enums.dart';
import 'package:smart_reader/ui/shared/quote_card.dart';

({int w, int h}) pngSize(Uint8List b) {
  final d = ByteData.sublistView(b);
  return (w: d.getUint32(16), h: d.getUint32(20));
}

void main() {
  const text = 'Bir kitabı okumak, onu yazan insanla uzun bir yürüyüşe çıkmaktır; yol boyunca hem onu hem kendini tanırsın.';

  testWidgets('tüm şablon ve boyutlar geçerli PNG üretir; sabit oranlı biçimler tam boyutta', (tester) async {
    await tester.runAsync(() async {
      for (final t in QuoteTemplate.values) {
        for (final f in QuoteFormat.values) {
          final png = await QuoteCard.render(text, 'Kitap Adı', 'Yazar', ReaderTheme.sepia,
              options: QuoteCardOptions(template: t, format: f, showNote: true), note: 'Önemli bir not');
          expect(png.sublist(0, 4), [0x89, 0x50, 0x4E, 0x47]);
          final s = pngSize(png);
          expect(s.w, f.width);
          if (f.fixed) {
            expect(s.h, f.minHeight, reason: '$t $f');
          } else {
            expect(s.h, greaterThanOrEqualTo(f.minHeight));
          }
        }
      }
    });
  });

  testWidgets('çok uzun alıntı sabit biçimde taşmaz (yazı küçülür)', (tester) async {
    await tester.runAsync(() async {
      final long = List.filled(60, text).join(' ');
      final png = await QuoteCard.render(long, 'K', 'Y', ReaderTheme.light, options: const QuoteCardOptions(format: QuoteFormat.story));
      expect(pngSize(png).h, QuoteFormat.story.minHeight);
    });
  });
}
