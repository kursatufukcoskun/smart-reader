/// Senkronun ilerlemesi. Önce küçük veri dosyaları (vurgu, kelime, konum…), sonra kitap dosyaları aktarılır;
/// yüzde her aşama için ayrı hesaplanır.
class SyncProgress {
  final String label;

  /// 0..1
  final double fraction;
  const SyncProgress(this.label, this.fraction);

  int get percent => (fraction.clamp(0.0, 1.0) * 100).floor();
  String get text => '$label %$percent';

  /// Veri aşaması: [done] / [total] dosya. Bitene kadar %100 gösterilmez.
  factory SyncProgress.data(int done, int total) =>
      SyncProgress('Senkronlanıyor', total <= 0 ? 0 : (done / total).clamp(0.0, 0.99).toDouble());

  /// Kitap aşaması: [index] (0'dan) sıradaki dosya, [part] o dosyanın aktarılan oranı.
  factory SyncProgress.books(int index, int total, double part) {
    final n = total < 1 ? 1 : total;
    return SyncProgress('Kitaplar yükleniyor (${(index + 1).clamp(1, n)}/$n)', ((index + part.clamp(0.0, 1.0)) / n).clamp(0.0, 1.0).toDouble());
  }
}
