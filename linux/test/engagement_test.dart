import 'package:flutter_test/flutter_test.dart';
import 'package:smart_reader/model/engagement.dart';

void main() {
  final t0 = DateTime(2026, 1, 1, 12);
  DateTime at(int s) => t0.add(Duration(seconds: s));

  group('EngagementMonitor', () {
    test('normal hızda okuma işaret vermez', () {
      final m = EngagementMonitor();
      // 200 kelime/dk: 15 sn'de 50 kelime.
      for (var i = 0; i <= 40; i++) {
        expect(m.record(at(i * 15), 1000 + i * 50.0, 200), isNull);
      }
    });

    test('göz gezdirme fark edilir', () {
      final m = EngagementMonitor();
      StruggleKind? got;
      // 15 sn'de 300 kelime = 1200 kelime/dk (alışılmış 200).
      for (var i = 0; i <= 5 && got == null; i++) {
        got = m.record(at(i * 15), i * 300.0, 200);
      }
      expect(got, StruggleKind.skimming);
    });

    test('kısa sürede üç geri dönüş yeniden okumadır', () {
      final m = EngagementMonitor();
      expect(m.record(at(0), 1000, 200), isNull);
      expect(m.record(at(10), 1060, 200), isNull);
      expect(m.record(at(20), 1000, 200), isNull);
      expect(m.record(at(30), 1060, 200), isNull);
      expect(m.record(at(40), 1000, 200), isNull);
      expect(m.record(at(50), 1060, 200), isNull);
      expect(m.record(at(60), 1000, 200), StruggleKind.rereading);
    });

    test('büyük geri sıçrama (atlama) yeniden okuma sayılmaz', () {
      final m = EngagementMonitor();
      for (var i = 0; i < 4; i++) {
        m.record(at(i * 20), 5000, 200);
        expect(m.record(at(i * 20 + 10), 1000, 200), isNull);
      }
    });

    test('etkin ama çok yavaş ilerleme', () {
      final m = EngagementMonitor();
      StruggleKind? got;
      for (var i = 0; i <= 12 && got == null; i++) {
        got = m.record(at(i * 15), 1000 + i * 5.0, 200);
      }
      expect(got, StruggleKind.slow);
    });

    test('boşta kalma (2 dk+) pencereyi sıfırlar', () {
      final m = EngagementMonitor();
      expect(m.record(at(0), 1000, 200), isNull);
      // 10 dk sonra aynı yerde: yavaşlık değil, ara.
      expect(m.record(at(600), 1005, 200), isNull);
      expect(m.record(at(615), 1050, 200), isNull);
    });

    test('bekleme süresi ve oturum sınırı', () {
      final m = EngagementMonitor();
      var fired = 0;
      var t = 0;
      var pos = 0.0;
      // Sürekli göz gezdirme, 1 saat boyunca.
      for (var i = 0; i < 240; i++) {
        t += 15;
        pos += 300;
        if (m.record(at(t), pos, 200) != null) fired++;
      }
      expect(fired, EngagementMonitor.maxPerSession);
    });

    test('kapatınca bekleme süresi yeniden başlar', () {
      final m = EngagementMonitor();
      m.acknowledged(at(0));
      StruggleKind? got;
      for (var i = 1; i <= 20 && got == null; i++) {
        got = m.record(at(i * 15), i * 300.0, 200);
      }
      expect(got, isNull); // 5 dk < 8 dk bekleme
    });
  });

  group('CheckpointCounter', () {
    test('her N kelimede bir tetikler, atlamaları saymaz', () {
      final c = CheckpointCounter(1000);
      expect(c.record(0), isFalse);
      expect(c.record(600), isFalse);
      c.jumped(5000);
      expect(c.record(5300), isFalse);
      expect(c.record(5500), isTrue); // 600 + 300 + 200
      expect(c.accumulated, 0);
    });

    test('geri gitmek ve çok büyük ileri adım sayılmaz', () {
      final c = CheckpointCounter(1000);
      c.record(0);
      c.record(5000); // > 1500: atlama
      c.record(4800);
      expect(c.accumulated, 0);
    });

    test('kapalıyken (0) tetiklemez', () {
      final c = CheckpointCounter(0);
      c.record(0);
      expect(c.record(1000), isFalse);
    });
  });

  group('planStop', () {
    test('ara süre içindeyse orada bırak', () {
      final h = planStop(breakSeconds: 60, chapterSeconds: 600, remainingSeconds: 120);
      expect(h.advice, StopAdvice.withinTime);
      expect(h.isChapterEnd, isFalse);
    });

    test('biraz ilerideyse uzatmayı öner (dakika yukarı yuvarlanır)', () {
      final h = planStop(breakSeconds: null, chapterSeconds: 300, remainingSeconds: 100);
      expect(h.advice, StopAdvice.extend);
      expect(h.isChapterEnd, isTrue);
      expect(h.extendMinutes, 4);
    });

    test('bölüm sonu sahne arasından yakınsa bölüm sonu seçilir', () {
      final h = planStop(breakSeconds: 400, chapterSeconds: 200, remainingSeconds: 60);
      expect(h.isChapterEnd, isTrue);
      expect(h.seconds, 200);
    });

    test('çok uzaksa yer imi öner', () {
      final h = planStop(breakSeconds: null, chapterSeconds: 3000, remainingSeconds: 120);
      expect(h.advice, StopAdvice.far);
    });
  });
}
