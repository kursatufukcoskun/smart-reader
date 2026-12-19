import 'package:flutter_test/flutter_test.dart';
import 'package:smart_reader/ui/shared/markdown_text.dart';

void main() {
  test('Attention softmax LaTeX formülünü temiz tipografiye çevirir', () {
    final out = MathFormatter.formatLatex(r'\text{Attention}(Q, K, V) = \text{softmax}\left(\frac{QK^\top}{\sqrt{d_k}}\right)V');
    expect(out, contains('Attention(Q, K, V)'));
    expect(out, contains('softmax'));
    expect(out, contains('QKᵀ'));
    expect(out, contains('√dₖ'));
    expect(out, isNot(contains(r'\text')));
    expect(out, isNot(contains(r'\frac')));
  });

  test('Başıboş LaTeX makrolarını da temizler', () {
    final out = MathFormatter.cleanStrayLatex(r'Skorlar \text{softmax} ile olasılığa çevrilir ve \sqrt{d_k} ile bölünür.');
    expect(out, isNot(contains(r'\text')));
    expect(out, contains('softmax'));
    expect(out, contains('√d_k'));
  });

  test('Üst düzey kesir ve matris parçalarını ayırır', () {
    final frac = MathFormatter.extractTopFraction(r'P(x) = \frac{e^{x_i}}{\sum_j e^{x_j}}');
    expect(frac, isNotNull);
    expect(frac!.$1, 'P(x) =');
    expect(frac.$2, contains('eˣᵢ'.substring(0, 1)));
    expect(frac.$3, contains('∑'));

    final mat = MathFormatter.extractMatrix(r'A = \begin{bmatrix} 1 & 2 \\ 3 & 4 \end{bmatrix}');
    expect(mat, isNotNull);
    expect(mat!.$2.length, 2);
    expect(mat.$2[0], ['1', '2']);
    expect(mat.$2[1], ['3', '4']);
  });
}
