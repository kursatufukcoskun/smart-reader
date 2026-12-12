import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:smart_reader/core/book_identity.dart';

void main() {
  test('EPUB kimliği deterministik, büyük harfli v5 UUID', () async {
    final f = File('${Directory.systemTemp.path}/sr_test.opf')
      ..writeAsStringSync('<package version="3.0"><metadata><dc:title>Test</dc:title></metadata></package>');
    final a = await BookIdentity.epubID(f);
    final b = await BookIdentity.epubID(f);
    expect(a, b);
    expect(RegExp(r'^[0-9A-F]{8}-[0-9A-F]{4}-5[0-9A-F]{3}-[89AB][0-9A-F]{3}-[0-9A-F]{12}$').hasMatch(a!), isTrue);
    f.deleteSync();
  });

  test('uuidFromDigest sürüm ve varyant bitlerini ayarlar', () {
    final id = BookIdentity.uuidFromDigest(List.filled(32, 0xFF));
    expect(id, 'FFFFFFFF-FFFF-5FFF-BFFF-FFFFFFFFFFFF');
  });
}
