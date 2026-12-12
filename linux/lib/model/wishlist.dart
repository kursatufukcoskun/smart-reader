import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../core/iso_date.dart';
import '../core/json_file.dart';

class Recommendation {
  final String title, author, why, kind;
  final int? year;
  const Recommendation({required this.title, this.author = '', this.why = '', this.kind = 'similar', this.year});

  String get key => '${title.toLowerCase().trim()}|${author.toLowerCase().trim()}';

  Map<String, dynamic> toJson() => {'title': title, 'author': author, 'why': why, 'kind': kind, if (year != null) 'year': year};

  factory Recommendation.fromJson(Map<String, dynamic> j) => Recommendation(
        title: '${j['title'] ?? ''}',
        author: '${j['author'] ?? ''}',
        why: '${j['why'] ?? ''}',
        kind: '${j['kind'] ?? 'similar'}',
        year: (j['year'] as num?)?.toInt(),
      );
}

/// Okuma önerileri: son öneri listesi, okuma listesi (istek) ve reddedilenler. Cihaza özeldir.
class RecommendationStore extends ChangeNotifier {
  final Directory dir;
  RecommendationStore(this.dir);

  List<Recommendation> latest = [];
  List<Recommendation> wishlist = [];
  Set<String> dismissed = {};
  String? generatedAt;

  File get _file => File(p.join(dir.path, 'recommendations.json'));

  Future<void> load() async {
    final j = await JsonFile(_file).read();
    if (j is Map) {
      List<Recommendation> list(String k) => [for (final e in (j[k] as List? ?? [])) Recommendation.fromJson(Map<String, dynamic>.from(e as Map))];
      latest = list('latest');
      wishlist = list('wishlist');
      dismissed = {for (final e in (j['dismissed'] as List? ?? [])) '$e'};
      generatedAt = j['generatedAt'] as String?;
    }
    notifyListeners();
  }

  Future<void> _save() => JsonFile(_file).write({
        'latest': latest.map((e) => e.toJson()).toList(),
        'wishlist': wishlist.map((e) => e.toJson()).toList(),
        'dismissed': dismissed.toList(),
        if (generatedAt != null) 'generatedAt': generatedAt,
      });

  void setLatest(List<Recommendation> list) {
    latest = list;
    generatedAt = IsoDate.now();
    notifyListeners();
    _save();
  }

  bool inWishlist(Recommendation r) => wishlist.any((w) => w.key == r.key);

  void addToWishlist(Recommendation r) {
    if (!inWishlist(r)) wishlist = [r, ...wishlist];
    notifyListeners();
    _save();
  }

  void removeFromWishlist(Recommendation r) {
    wishlist = wishlist.where((w) => w.key != r.key).toList();
    notifyListeners();
    _save();
  }

  void dismiss(Recommendation r) {
    dismissed.add(r.key);
    latest = latest.where((x) => x.key != r.key).toList();
    notifyListeners();
    _save();
  }
}
