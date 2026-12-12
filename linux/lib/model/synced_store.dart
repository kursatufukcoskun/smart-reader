import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../core/iso_date.dart';
import '../core/json_file.dart';

String newId() {
  final r = Random.secure();
  final b = List<int>.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 0x0F) | 0x40;
  b[8] = (b[8] & 0x3F) | 0x80;
  final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join().toUpperCase();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
}

abstract class Syncable {
  String get id;
  DateTime get stamp;
  Syncable withUpdated(String stampIso);
  Map<String, dynamic> toJson();
}

/// SYNC.md birleştirme kuralı: kayıtta damgası yeni olan kazanır; silme kaydı kayıttan yeniyse kayıt düşer.
class SyncMerge {
  static (List<T>, Map<String, String>) items<T>({
    required List<T> local,
    required List<T> remote,
    required Map<String, String> localDeleted,
    required Map<String, String> remoteDeleted,
    required String Function(T) idOf,
    required DateTime Function(T) stampOf,
  }) {
    final deleted = <String, DateTime>{};
    localDeleted.forEach((k, v) => deleted[k.toUpperCase()] = IsoDate.parse(v));
    remoteDeleted.forEach((k, v) {
      final uk = k.toUpperCase(), rv = IsoDate.parse(v), cur = deleted[uk];
      if (cur == null || rv.isAfter(cur)) deleted[uk] = rv;
    });

    final map = <String, T>{};
    for (final l in local) {
      map[idOf(l).toUpperCase()] = l;
    }
    for (final r in remote) {
      final rk = idOf(r).toUpperCase(), l = map[rk];
      if (l != null && !stampOf(r).isAfter(stampOf(l))) continue;
      map[rk] = r;
    }

    final kept = map.values.where((item) {
      final d = deleted[idOf(item).toUpperCase()];
      return d == null || stampOf(item).isAfter(d);
    }).toList()
      ..sort((a, b) => idOf(a).toUpperCase().compareTo(idOf(b).toUpperCase()));

    final keys = deleted.keys.toList()..sort();
    return (kept, {for (final k in keys) k: IsoDate.fromDateTime(deleted[k]!)});
  }
}

/// Vurgu, yer imi ve kelime defteri için ortak: liste + silme mezar taşları + dosyaya kayıt.
abstract class SyncedStore<T extends Syncable> extends ChangeNotifier {
  final Directory dir;
  final String name;
  final T Function(Map<String, dynamic>) fromJson;
  List<T> items = [];
  Map<String, String> deleted = {};
  Timer? _timer;

  SyncedStore(this.dir, {required this.name, required this.fromJson});

  File get _file => File(p.join(dir.path, '$name.json'));
  File get _deletedFile => File(p.join(dir.path, '$name-deleted.json'));

  Future<void> load() async {
    final j = await JsonFile(_file).read();
    if (j is List) items = j.map((e) => fromJson(e as Map<String, dynamic>)).toList();
    final d = await JsonFile(_deletedFile).read();
    if (d is Map) deleted = {for (final e in d.entries) '${e.key}'.toUpperCase(): '${e.value}'};
    notifyListeners();
  }

  /// Her değişiklikten sonra çağrılır (senkronu tetiklemek için).
  VoidCallback? onChanged;

  void _changed() {
    notifyListeners();
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 400), save);
    onChanged?.call();
  }

  Future<void> save() async {
    await JsonFile(_file).write(items.map((e) => e.toJson()).toList());
    await JsonFile(_deletedFile).write(deleted);
  }

  void add(T item, {bool prepend = false}) {
    final n = item.withUpdated(IsoDate.now()) as T;
    items = prepend ? [n, ...items] : [...items, n];
    _changed();
  }

  void update(T item) {
    final i = items.indexWhere((e) => e.id.toUpperCase() == item.id.toUpperCase());
    if (i < 0) return;
    items = [...items]..[i] = item.withUpdated(IsoDate.now()) as T;
    _changed();
  }

  void deleteIds(List<String> ids) {
    final now = IsoDate.now();
    final up = ids.map((e) => e.toUpperCase()).toSet();
    for (final id in up) {
      deleted[id] = now;
    }
    items = items.where((e) => !up.contains(e.id.toUpperCase())).toList();
    _changed();
  }

  void replaceFromSync(List<T> newItems, Map<String, String> del) {
    items = newItems;
    deleted = Map.of(del);
    notifyListeners();
    save();
  }
}
