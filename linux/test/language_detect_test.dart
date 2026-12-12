import 'package:flutter_test/flutter_test.dart';
import 'package:smart_reader/core/language_detect.dart';
import 'package:smart_reader/model/enums.dart';

void main() {
  test('İngilizce ve Türkçe tespit edilir', () {
    expect(LanguageDetect.detect('It was a bright cold day in April, and the clocks were striking thirteen. Winston Smith slipped quickly through the glass doors.'), TargetLanguage.en);
    expect(LanguageDetect.detect('Nisan ayında soğuk ve aydınlık bir gündü, saatler on üçü vuruyordu. Winston Smith cam kapılardan hızla içeri girdi.'), TargetLanguage.tr);
    expect(LanguageDetect.detect('kısa'), isNull);
  });
}
