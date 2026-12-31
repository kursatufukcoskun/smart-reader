import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:smart_reader/reader/ink_images.dart';

Uint8List px(List<(int, List<int>)> runs) => Uint8List.fromList([
      for (final (n, c) in runs)
        for (var i = 0; i < n; i++) ...c,
    ]);

void main() {
  const white = [255, 255, 255, 255], black = [0, 0, 0, 255], clear = [0, 0, 0, 0], red = [200, 30, 30, 255];

  test('beyaz ya da saydam zeminde siyah yazı formül sayılır', () {
    expect(InkImages.isInk(px([(80, white), (20, black)])), isTrue);
    expect(InkImages.isInk(px([(80, clear), (20, black)])), isTrue);
  });

  test('renkli, koyu ve boş resimlere dokunulmaz', () {
    expect(InkImages.isInk(px([(70, white), (20, black), (10, red)])), isFalse);
    expect(InkImages.isInk(px([(20, white), (80, black)])), isFalse);
    expect(InkImages.isInk(px([(100, white)])), isFalse);
  });

  test('img src değerleri çıkarılır', () {
    expect(InkImages.sources('<img alt="" class="inline" src="../images/2-8.png" width="17"/>'), {'../images/2-8.png'});
  });
}
