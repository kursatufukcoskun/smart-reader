import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// Kitabın içerikten türetilen kimliği (bkz. SYNC.md). iOS ve Android ile birebir aynı sonucu verir.
class BookIdentity {
  static const _pdfHeadBytes = 2 * 1024 * 1024;

  /// SHA-256 özetinin ilk 16 baytından büyük harfli UUID (sürüm 5, RFC 4122 varyantı).
  static String uuidFromDigest(List<int> digest) {
    final b = Uint8List.fromList(digest.sublist(0, 16));
    b[6] = (b[6] & 0x0F) | 0x50;
    b[8] = (b[8] & 0x3F) | 0x80;
    final hex = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join().toUpperCase();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-'
        '${hex.substring(16, 20)}-${hex.substring(20)}';
  }

  /// EPUB: OPF dosyasının ham baytlarının SHA-256'sı.
  static Future<String?> epubID(File opf) async {
    if (!await opf.exists()) return null;
    return uuidFromDigest(sha256.convert(await opf.readAsBytes()).bytes);
  }

  /// PDF: ilk 2 MiB + dosya boyutunun ondalık metni.
  static Future<String?> pdfID(File file) async {
    if (!await file.exists()) return null;
    final size = await file.length();
    final head = <int>[];
    final raf = await file.open();
    try {
      head.addAll(await raf.read(size < _pdfHeadBytes ? size : _pdfHeadBytes));
    } finally {
      await raf.close();
    }
    head.addAll('$size'.codeUnits);
    return uuidFromDigest(sha256.convert(head).bytes);
  }
}
