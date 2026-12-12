import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:path/path.dart' as p;

/// Açılmış EPUB klasörünü yeniden paketler (`mimetype` ilk girdi ve sıkıştırmasız).
Future<void> zipEpubDirectory(Directory root, File dest) async {
  final archive = Archive();
  final mime = File(p.join(root.path, 'mimetype'));
  final mimeBytes = await mime.exists() ? await mime.readAsBytes() : 'application/epub+zip'.codeUnits;
  archive.addFile(ArchiveFile.bytes('mimetype', mimeBytes)..compression = CompressionType.none);
  final files = root.listSync(recursive: true).whereType<File>().toList()..sort((a, b) => a.path.compareTo(b.path));
  for (final f in files) {
    final rel = p.relative(f.path, from: root.path).replaceAll('\\', '/');
    if (rel == 'mimetype') continue;
    final bytes = await f.readAsBytes();
    archive.addFile(ArchiveFile.bytes(rel, bytes));
  }
  final data = ZipEncoder().encode(archive);
  await dest.writeAsBytes(data);
}
