import 'dart:io';

import 'package:path/path.dart' as p;

import '../model/synced_store.dart';

/// Bu cihazı okuma günlüğünde ayırt eden kalıcı kimlik.
Future<String> loadDeviceId(Directory dir) async {
  final f = File(p.join(dir.path, 'device-id'));
  if (await f.exists()) {
    final s = (await f.readAsString()).trim();
    if (s.isNotEmpty) return s;
  }
  final id = newId();
  await f.writeAsString(id);
  return id;
}
