import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// LaTeX ifadelerini temiz Unicode matematik tipografisine çevirir.
class MathFormatter {
  static const _symbols = <(String, String)>[
    (r'\Alpha', 'Α'), (r'\Beta', 'Β'), (r'\Gamma', 'Γ'), (r'\Delta', 'Δ'),
    (r'\Epsilon', 'Ε'), (r'\Zeta', 'Ζ'), (r'\Eta', 'Η'), (r'\Theta', 'Θ'),
    (r'\Iota', 'Ι'), (r'\Kappa', 'Κ'), (r'\Lambda', 'Λ'), (r'\Mu', 'Μ'),
    (r'\Nu', 'Ν'), (r'\Xi', 'Ξ'), (r'\Pi', 'Π'), (r'\Rho', 'Ρ'),
    (r'\Sigma', 'Σ'), (r'\Tau', 'Τ'), (r'\Upsilon', 'Υ'), (r'\Phi', 'Φ'),
    (r'\Chi', 'Χ'), (r'\Psi', 'Ψ'), (r'\Omega', 'Ω'),
    (r'\varepsilon', 'ε'), (r'\varphi', 'φ'), (r'\vartheta', 'ϑ'), (r'\varrho', 'ϱ'), (r'\varpi', 'ϖ'),
    (r'\alpha', 'α'), (r'\beta', 'β'), (r'\gamma', 'γ'), (r'\delta', 'δ'),
    (r'\epsilon', 'ε'), (r'\zeta', 'ζ'), (r'\eta', 'η'), (r'\theta', 'θ'),
    (r'\iota', 'ι'), (r'\kappa', 'κ'), (r'\lambda', 'λ'), (r'\mu', 'μ'),
    (r'\nu', 'ν'), (r'\xi', 'ξ'), (r'\pi', 'π'), (r'\rho', 'ρ'),
    (r'\sigma', 'σ'), (r'\varsigma', 'ς'), (r'\tau', 'τ'), (r'\upsilon', 'υ'),
    (r'\phi', 'φ'), (r'\chi', 'χ'), (r'\psi', 'ψ'), (r'\omega', 'ω'),
    (r'\sum', '∑'), (r'\prod', '∏'), (r'\coprod', '∐'), (r'\int', '∫'),
    (r'\iint', '∬'), (r'\iiint', '∭'), (r'\oint', '∮'),
    (r'\partial', '∂'), (r'\nabla', '∇'), (r'\infty', '∞'),
    (r'\approx', '≈'), (r'\simeq', '≃'), (r'\cong', '≅'), (r'\equiv', '≡'),
    (r'\neq', '≠'), (r'\ne', '≠'), (r'\leq', '≤'), (r'\le', '≤'),
    (r'\geq', '≥'), (r'\ge', '≥'), (r'\ll', '≪'), (r'\gg', '≫'),
    (r'\sim', '∼'), (r'\propto', '∝'), (r'\perp', '⊥'), (r'\parallel', '∥'),
    (r'\notin', '∉'), (r'\in', '∈'), (r'\ni', '∋'),
    (r'\subseteq', '⊆'), (r'\supseteq', '⊇'), (r'\subset', '⊂'), (r'\supset', '⊃'),
    (r'\cup', '∪'), (r'\cap', '∩'), (r'\emptyset', '∅'), (r'\varnothing', '∅'),
    (r'\forall', '∀'), (r'\exists', '∃'), (r'\neg', '¬'), (r'\lnot', '¬'),
    (r'\land', '∧'), (r'\wedge', '∧'), (r'\lor', '∨'), (r'\vee', '∨'),
    (r'\Longleftrightarrow', '⟺'), (r'\Leftrightarrow', '⇔'), (r'\iff', '⇔'),
    (r'\Longrightarrow', '⟹'), (r'\Rightarrow', '⇒'), (r'\implies', '⇒'),
    (r'\Longleftarrow', '⟸'), (r'\Leftarrow', '⇐'),
    (r'\leftrightarrow', '↔'), (r'\longrightarrow', '⟶'), (r'\rightarrow', '→'), (r'\to', '→'),
    (r'\longleftarrow', '⟵'), (r'\leftarrow', '←'), (r'\gets', '←'),
    (r'\mapsto', '↦'), (r'\uparrow', '↑'), (r'\downarrow', '↓'),
    (r'\times', '×'), (r'\cdot', '·'), (r'\div', '÷'), (r'\pm', '±'), (r'\mp', '∓'),
    (r'\oplus', '⊕'), (r'\otimes', '⊗'), (r'\odot', '⊙'), (r'\circ', '∘'), (r'\bullet', '•'),
    (r'\star', '⋆'), (r'\ast', '∗'), (r'\dagger', '†'), (r'\top', 'ᵀ'), (r'\prime', '′'),
    (r'\cdots', '⋯'), (r'\ldots', '…'), (r'\dots', '…'), (r'\vdots', '⋮'), (r'\ddots', '⋱'),
    (r'\lfloor', '⌊'), (r'\rfloor', '⌋'), (r'\lceil', '⌈'), (r'\rceil', '⌉'),
    (r'\langle', '⟨'), (r'\rangle', '⟩'), (r'\lvert', '|'), (r'\rvert', '|'),
    (r'\lVert', '‖'), (r'\rVert', '‖'), (r'\|', '‖'), (r'\{', '{'), (r'\}', '}'),
    (r'\_', '_'), (r'\%', '%'), (r'\&', '&'), (r'\#', '#'),
    (r'\argmax', 'argmax'), (r'\argmin', 'argmin'), (r'\softmax', 'softmax'),
    (r'\sigmoid', 'sigmoid'), (r'\tanh', 'tanh'), (r'\sinh', 'sinh'), (r'\cosh', 'cosh'),
    (r'\exp', 'exp'), (r'\log', 'log'), (r'\ln', 'ln'), (r'\lg', 'lg'),
    (r'\sin', 'sin'), (r'\cos', 'cos'), (r'\tan', 'tan'), (r'\cot', 'cot'),
    (r'\max', 'max'), (r'\min', 'min'), (r'\sup', 'sup'), (r'\inf', 'inf'),
    (r'\lim', 'lim'), (r'\arg', 'arg'), (r'\det', 'det'), (r'\dim', 'dim'),
    (r'\Pr', 'Pr'), (r'\deg', 'deg'), (r'\mod', 'mod'), (r'\pmod', 'mod'),
    (r'\qquad', '  '), (r'\quad', '  '), (r'\;', ' '), (r'\:', ' '), (r'\,', ' '), (r'\!', ''),
  ];

  static const _superMap = {
    '0': '⁰', '1': '¹', '2': '²', '3': '³', '4': '⁴', '5': '⁵', '6': '⁶', '7': '⁷', '8': '⁸', '9': '⁹',
    '+': '⁺', '-': '⁻', '=': '⁼', '(': '⁽', ')': '⁾',
    'a': 'ᵃ', 'b': 'ᵇ', 'c': 'ᶜ', 'd': 'ᵈ', 'e': 'ᵉ', 'f': 'ᶠ', 'g': 'ᵍ', 'h': 'ʰ', 'i': 'ⁱ',
    'j': 'ʲ', 'k': 'ᵏ', 'l': 'ˡ', 'm': 'ᵐ', 'n': 'ⁿ', 'o': 'ᵒ', 'p': 'ᵖ', 'r': 'ʳ', 's': 'ˢ',
    't': 'ᵗ', 'u': 'ᵘ', 'v': 'ᵛ', 'w': 'ʷ', 'x': 'ˣ', 'y': 'ʸ', 'z': 'ᶻ',
    'A': 'ᴬ', 'B': 'ᴮ', 'D': 'ᴰ', 'E': 'ᴱ', 'G': 'ᴳ', 'H': 'ᴴ', 'I': 'ᴵ', 'J': 'ᴶ', 'K': 'ᴷ',
    'L': 'ᴸ', 'M': 'ᴹ', 'N': 'ᴺ', 'O': 'ᴼ', 'P': 'ᴾ', 'R': 'ᴿ', 'T': 'ᵀ', 'U': 'ᵁ', 'V': 'ⱽ', 'W': 'ᵂ',
    '*': '⁎', "'": '′', '⊤': 'ᵀ', 'ᵀ': 'ᵀ', '′': '′',
  };

  static const _subMap = {
    '0': '₀', '1': '₁', '2': '₂', '3': '₃', '4': '₄', '5': '₅', '6': '₆', '7': '₇', '8': '₈', '9': '₉',
    '+': '₊', '-': '₋', '=': '₌', '(': '₍', ')': '₎',
    'a': 'ₐ', 'e': 'ₑ', 'h': 'ₕ', 'i': 'ᵢ', 'j': 'ⱼ', 'k': 'ₖ', 'l': 'ₗ', 'm': 'ₘ', 'n': 'ₙ',
    'o': 'ₒ', 'p': 'ₚ', 'r': 'ᵣ', 's': 'ₛ', 't': 'ₜ', 'u': 'ᵤ', 'v': 'ᵥ', 'x': 'ₓ',
  };

  static const _bbMap = {'R': 'ℝ', 'N': 'ℕ', 'Z': 'ℤ', 'Q': 'ℚ', 'C': 'ℂ', 'E': '𝔼', 'P': 'ℙ', 'I': '𝕀', '1': '𝟙'};
  static const _calMap = {'O': '𝒪', 'L': 'ℒ', 'N': '𝒩', 'F': 'ℱ', 'D': '𝒟', 'H': 'ℋ', 'X': '𝒳', 'Y': '𝒴', 'S': '𝒮', 'P': '𝒫', 'T': '𝒯'};

  static bool _isLetter(int c) => (c >= 65 && c <= 90) || (c >= 97 && c <= 122);

  static (String, int)? _readBraced(String s, int start) {
    var i = start;
    while (i < s.length && s[i] == ' ') {
      i++;
    }
    if (i >= s.length || s[i] != '{') return null;
    var depth = 0;
    final contentStart = i + 1;
    var cur = i;
    while (cur < s.length) {
      final ch = s[cur];
      if (ch == r'\') {
        cur += 2;
        continue;
      }
      if (ch == '{') {
        depth++;
      } else if (ch == '}') {
        depth--;
        if (depth == 0) return (s.substring(contentStart, cur), cur + 1);
      }
      cur++;
    }
    return null;
  }

  static String _replaceUnary(String s, String macro, String Function(String) fn) {
    final sb = StringBuffer();
    var i = 0;
    while (i < s.length) {
      if (s.startsWith(macro, i)) {
        final after = i + macro.length;
        if (after < s.length && _isLetter(s.codeUnitAt(after))) {
          sb.write(s[i]);
          i++;
          continue;
        }
        final arg = _readBraced(s, after);
        if (arg != null) {
          sb.write(fn(arg.$1));
          i = arg.$2;
          continue;
        }
      }
      sb.write(s[i]);
      i++;
    }
    return sb.toString();
  }

  static String _replaceBinary(String s, String macro, String Function(String, String) fn) {
    final sb = StringBuffer();
    var i = 0;
    while (i < s.length) {
      if (s.startsWith(macro, i)) {
        final after = i + macro.length;
        if (after < s.length && _isLetter(s.codeUnitAt(after))) {
          sb.write(s[i]);
          i++;
          continue;
        }
        final a = _readBraced(s, after);
        final b = a == null ? null : _readBraced(s, a.$2);
        if (a != null && b != null) {
          sb.write(fn(a.$1, b.$1));
          i = b.$2;
          continue;
        }
      }
      sb.write(s[i]);
      i++;
    }
    return sb.toString();
  }

  static bool _isSimple(String s) {
    final t = s.trim();
    return t.length <= 3 || (!t.contains(' ') && !t.contains('+') && !t.contains('-') && !t.contains('/'));
  }

  static String _toSuper(String s) {
    final t = s.trim();
    final sb = StringBuffer();
    for (var i = 0; i < t.length; i++) {
      final m = _superMap[t[i]];
      if (m == null) return t.length == 1 ? '^$t' : '^($t)';
      sb.write(m);
    }
    return sb.toString();
  }

  static String _toSub(String s) {
    final t = s.trim();
    final sb = StringBuffer();
    for (var i = 0; i < t.length; i++) {
      final m = _subMap[t[i]];
      if (m == null) return t.length == 1 ? '_$t' : '_($t)';
      sb.write(m);
    }
    return sb.toString();
  }

  static String _applyScripts(String s) {
    final sb = StringBuffer();
    var i = 0;
    while (i < s.length) {
      final ch = s[i];
      if (ch == '^' || ch == '_') {
        final arg = _readBraced(s, i + 1);
        if (arg != null) {
          final inner = _applyScripts(arg.$1);
          sb.write(ch == '^' ? _toSuper(inner) : _toSub(inner));
          i = arg.$2;
          continue;
        } else if (i + 1 < s.length && s[i + 1] != ' ' && s[i + 1] != '\n' && s[i + 1] != '}') {
          final tok = s[i + 1];
          sb.write(ch == '^' ? _toSuper(tok) : _toSub(tok));
          i += 2;
          continue;
        }
      }
      sb.write(ch);
      i++;
    }
    return sb.toString();
  }

  static String _replaceMatricesInline(String s) {
    var out = s;
    for (final env in const ['bmatrix', 'pmatrix', 'Bmatrix', 'vmatrix', 'Vmatrix', 'matrix', 'smallmatrix', 'cases']) {
      final begin = '\\begin{$env}';
      final end = '\\end{$env}';
      while (true) {
        final b = out.indexOf(begin);
        if (b < 0) break;
        final e = out.indexOf(end, b + begin.length);
        if (e < 0) break;
        final body = out.substring(b + begin.length, e);
        final rows = body.split(r'\\').map((r) => r.trim()).where((r) => r.isNotEmpty).map((r) => r.split('&').map((c) => c.trim()).join(', ')).toList();
        final rep = env == 'cases' ? '{ ${rows.join('; ')} }' : '[${rows.join('; ')}]';
        out = out.substring(0, b) + rep + out.substring(e + end.length);
      }
    }
    return out;
  }

  static String formatLatex(String raw) {
    var s = raw.trim();
    if (s.startsWith(r'$$') && s.endsWith(r'$$') && s.length >= 4) {
      s = s.substring(2, s.length - 2);
    } else if (s.startsWith(r'\[') && s.endsWith(r'\]') && s.length >= 4) {
      s = s.substring(2, s.length - 2);
    } else if (s.startsWith(r'\(') && s.endsWith(r'\)') && s.length >= 4) {
      s = s.substring(2, s.length - 2);
    } else if (s.startsWith(r'$') && s.endsWith(r'$') && s.length >= 2) {
      s = s.substring(1, s.length - 1);
    }
    s = _replaceMatricesInline(s);
    for (final strip in const [r'\displaystyle', r'\textstyle', r'\scriptstyle', r'\limits', r'\nolimits', r'\left', r'\right', r'\Bigg', r'\bigg', r'\Big', r'\big']) {
      s = s.replaceAll(strip, '');
    }
    for (var pass = 0; pass < 5; pass++) {
      final prev = s;
      for (final m in const [r'\text', r'\textrm', r'\mathrm', r'\operatorname', r'\mathsf', r'\mathtt', r'\textbf', r'\textit', r'\mathit', r'\mathbf', r'\boldsymbol', r'\bm', r'\underline', r'\color']) {
        s = _replaceUnary(s, m, (x) => x);
      }
      s = _replaceUnary(s, r'\boxed', (x) => '[ $x ]');
      s = _replaceUnary(s, r'\mathbb', (x) => x.split('').map((c) => _bbMap[c] ?? c).join());
      s = _replaceUnary(s, r'\mathcal', (x) => x.split('').map((c) => _calMap[c] ?? c).join());
      s = _replaceUnary(s, r'\hat', (x) => '$x\u0302');
      s = _replaceUnary(s, r'\widehat', (x) => '$x\u0302');
      s = _replaceUnary(s, r'\bar', (x) => '$x\u0304');
      s = _replaceUnary(s, r'\overline', (x) => '$x\u0304');
      s = _replaceUnary(s, r'\tilde', (x) => '$x\u0303');
      s = _replaceUnary(s, r'\vec', (x) => '$x\u20D7');
      s = _replaceUnary(s, r'\dot', (x) => '$x\u0307');
      s = _replaceUnary(s, r'\sqrt', (x) => _isSimple(x) ? '√$x' : '√($x)');
      for (final frac in const [r'\frac', r'\dfrac', r'\tfrac']) {
        s = _replaceBinary(s, frac, (num, den) => '${_isSimple(num) ? num : '($num)'} / ${_isSimple(den) ? den : '($den)'}');
      }
      if (s == prev) break;
    }
    for (final (cmd, rep) in _symbols) {
      if (s.contains(cmd)) {
        if (_isLetter(cmd.codeUnitAt(cmd.length - 1))) {
          s = s.replaceAll(RegExp('${RegExp.escape(cmd)}(?![A-Za-z])'), rep);
        } else {
          s = s.replaceAll(cmd, rep);
        }
      }
    }
    s = _applyScripts(s);
    return s.replaceAll('{', '').replaceAll('}', '').replaceAll(RegExp(r' {2,}'), ' ').trim();
  }

  static (String prefix, String num, String den, String suffix)? extractTopFraction(String raw) {
    var s = raw.trim();
    if (s.startsWith(r'$$') && s.endsWith(r'$$')) s = s.substring(2, s.length - 2);
    if (s.startsWith(r'\[') && s.endsWith(r'\]')) s = s.substring(2, s.length - 2);
    for (final frac in const [r'\frac', r'\dfrac', r'\tfrac']) {
      final idx = s.indexOf(frac);
      if (idx < 0) continue;
      var depth = 0;
      for (var k = 0; k < idx; k++) {
        if (s[k] == '{') depth++;
        if (s[k] == '}') depth--;
      }
      if (depth != 0) continue;
      final a = _readBraced(s, idx + frac.length);
      final b = a == null ? null : _readBraced(s, a.$2);
      if (a != null && b != null) {
        return (formatLatex(s.substring(0, idx)), formatLatex(a.$1), formatLatex(b.$1), formatLatex(s.substring(b.$2)));
      }
    }
    return null;
  }

  static (String prefix, List<List<String>> rows, String suffix)? extractMatrix(String raw) {
    var s = raw.trim();
    if (s.startsWith(r'$$') && s.endsWith(r'$$')) s = s.substring(2, s.length - 2);
    if (s.startsWith(r'\[') && s.endsWith(r'\]')) s = s.substring(2, s.length - 2);
    for (final env in const ['bmatrix', 'pmatrix', 'matrix', 'vmatrix']) {
      final begin = '\\begin{$env}';
      final end = '\\end{$env}';
      final b = s.indexOf(begin);
      if (b < 0) continue;
      final e = s.indexOf(end, b + begin.length);
      if (e < 0) continue;
      final body = s.substring(b + begin.length, e);
      final rows = body.split(r'\\').map((r) => r.trim()).where((r) => r.isNotEmpty).map((r) => r.split('&').map(formatLatex).toList()).toList();
      if (rows.isEmpty) continue;
      return (formatLatex(s.substring(0, b)), rows, formatLatex(s.substring(e + end.length)));
    }
    return null;
  }

  static String cleanStrayLatex(String text) {
    if (!text.contains(r'\')) return text;
    var s = text;
    for (var pass = 0; pass < 4; pass++) {
      final prev = s;
      for (final m in const [r'\text', r'\textrm', r'\mathrm', r'\operatorname', r'\mathbf', r'\mathit', r'\boldsymbol', r'\bm']) {
        s = _replaceUnary(s, m, (x) => x);
      }
      s = _replaceUnary(s, r'\mathbb', (x) => x.split('').map((c) => _bbMap[c] ?? c).join());
      s = _replaceUnary(s, r'\mathcal', (x) => x.split('').map((c) => _calMap[c] ?? c).join());
      s = _replaceUnary(s, r'\sqrt', (x) => _isSimple(x) ? '√$x' : '√($x)');
      for (final frac in const [r'\frac', r'\dfrac', r'\tfrac']) {
        s = _replaceBinary(s, frac, (num, den) => '${_isSimple(num) ? num : '($num)'} / ${_isSimple(den) ? den : '($den)'}');
      }
      if (s == prev) break;
    }
    for (final (cmd, rep) in _symbols) {
      if (cmd.length >= 3 && _isLetter(cmd.codeUnitAt(cmd.length - 1)) && s.contains(cmd)) {
        s = s.replaceAll(RegExp('${RegExp.escape(cmd)}(?![A-Za-z])'), rep);
      }
    }
    return s;
  }
}

/// **kalın**, *italik*, `kod` ve $formül$ satır içi Markdown ayrıştırıcısı.
List<InlineSpan> parseInline(String raw, TextStyle base) {
  final cleaned = MathFormatter.cleanStrayLatex(raw);
  final spans = <InlineSpan>[];
  final buf = StringBuffer();
  void flush() {
    if (buf.isNotEmpty) {
      spans.add(TextSpan(text: buf.toString(), style: base));
      buf.clear();
    }
  }

  var i = 0;
  final n = cleaned.length;
  while (i < n) {
    if (cleaned.startsWith(r'\(', i)) {
      final end = cleaned.indexOf(r'\)', i + 2);
      if (end > i + 2) {
        flush();
        spans.add(TextSpan(text: MathFormatter.formatLatex(cleaned.substring(i + 2, end)), style: base.copyWith(fontFamily: 'serif', fontStyle: FontStyle.italic)));
        i = end + 2;
        continue;
      }
    }
    if (cleaned[i] == r'$' && !cleaned.startsWith(r'$$', i)) {
      if (i + 1 < n && cleaned[i + 1] != ' ') {
        final end = cleaned.indexOf(r'$', i + 1);
        if (end > i + 1) {
          final inner = cleaned.substring(i + 1, end);
          final isCurrency = RegExp(r'^\d[\d.,]*$').hasMatch(inner);
          if (!inner.contains('\n') && !isCurrency) {
            flush();
            spans.add(TextSpan(text: MathFormatter.formatLatex(inner), style: base.copyWith(fontFamily: 'serif', fontStyle: FontStyle.italic)));
            i = end + 1;
            continue;
          }
        }
      }
    }
    if (cleaned.startsWith('**', i)) {
      final end = cleaned.indexOf('**', i + 2);
      if (end > i + 2) {
        flush();
        spans.add(TextSpan(children: parseInline(cleaned.substring(i + 2, end), base.copyWith(fontWeight: FontWeight.bold))));
        i = end + 2;
        continue;
      }
    }
    if (cleaned.startsWith('`', i) && !cleaned.startsWith('```', i)) {
      final end = cleaned.indexOf('`', i + 1);
      if (end > i + 1) {
        flush();
        spans.add(TextSpan(
          text: ' ${cleaned.substring(i + 1, end)} ',
          style: base.copyWith(fontFamily: 'monospace', fontSize: ((base.fontSize ?? 14) - 1.5).clamp(11, 30), backgroundColor: const Color(0x1F808080)),
        ));
        i = end + 1;
        continue;
      }
    }
    if (cleaned.startsWith('*', i) && !cleaned.startsWith('**', i)) {
      final end = cleaned.indexOf('*', i + 1);
      if (end > i + 1 && !cleaned.substring(i + 1, end).contains('\n')) {
        flush();
        spans.add(TextSpan(children: parseInline(cleaned.substring(i + 1, end), base.copyWith(fontStyle: FontStyle.italic))));
        i = end + 1;
        continue;
      }
    }
    buf.write(cleaned[i]);
    i++;
  }
  flush();
  return spans;
}

sealed class _RichBlock {}

class _HeadingBlock extends _RichBlock {
  final int level;
  final String text;
  _HeadingBlock(this.level, this.text);
}

class _CodeBlock extends _RichBlock {
  final String lang, code;
  _CodeBlock(this.lang, this.code);
}

class _MathBlock extends _RichBlock {
  final String latex;
  _MathBlock(this.latex);
}

class _TableBlock extends _RichBlock {
  final List<String> headers;
  final List<List<String>> rows;
  _TableBlock(this.headers, this.rows);
}

class _BulletBlock extends _RichBlock {
  final String marker, text;
  final int indent;
  _BulletBlock(this.marker, this.text, this.indent);
}

class _QuoteBlock extends _RichBlock {
  final String text;
  _QuoteBlock(this.text);
}

class _DividerBlock extends _RichBlock {}

class _ParagraphBlock extends _RichBlock {
  final String text;
  _ParagraphBlock(this.text);
}

final _numberedRe = RegExp(r'^(\d+[.)])\s+(.*)$');

List<_RichBlock> _parseBlocks(String raw) {
  final lines = raw.replaceAll('\r\n', '\n').split('\n');
  final out = <_RichBlock>[];
  var idx = 0;
  while (idx < lines.length) {
    final line = lines[idx];
    final trimmed = line.trim();
    if (trimmed.isEmpty) {
      idx++;
      continue;
    }
    if (trimmed.startsWith('```')) {
      final lang = trimmed.substring(3).trim();
      idx++;
      final buf = <String>[];
      while (idx < lines.length && !lines[idx].trim().startsWith('```')) {
        buf.add(lines[idx]);
        idx++;
      }
      if (idx < lines.length) idx++;
      out.add(_CodeBlock(lang, buf.join('\n')));
      continue;
    }
    if (trimmed.startsWith(r'$$') || trimmed.startsWith(r'\[')) {
      final closeTok = trimmed.startsWith(r'$$') ? r'$$' : r'\]';
      if (trimmed.length > 4 && trimmed.endsWith(closeTok)) {
        out.add(_MathBlock(trimmed.substring(2, trimmed.length - 2)));
        idx++;
        continue;
      }
      final buf = <String>[];
      final rest = trimmed.substring(2).trim();
      if (rest.isNotEmpty) buf.add(rest);
      idx++;
      while (idx < lines.length) {
        final l = lines[idx].trim();
        if (l.endsWith(closeTok)) {
          final before = l.substring(0, l.length - 2).trim();
          if (before.isNotEmpty) buf.add(before);
          idx++;
          break;
        }
        buf.add(lines[idx]);
        idx++;
      }
      out.add(_MathBlock(buf.join('\n')));
      continue;
    }
    if (trimmed == '---' || trimmed == '***' || trimmed == '___') {
      out.add(_DividerBlock());
      idx++;
      continue;
    }
    if (trimmed.startsWith('#')) {
      var h = 0;
      while (h < trimmed.length && trimmed[h] == '#') {
        h++;
      }
      if (h >= 1 && h <= 4 && trimmed.length > h && trimmed[h] == ' ') {
        out.add(_HeadingBlock(h, trimmed.substring(h + 1).trim()));
        idx++;
        continue;
      }
    }
    if (trimmed.startsWith('|') && idx + 1 < lines.length) {
      final sep = lines[idx + 1].trim();
      if (sep.startsWith('|') && sep.contains('-')) {
        List<String> splitRow(String r) {
          var t = r.trim();
          if (t.startsWith('|')) t = t.substring(1);
          if (t.endsWith('|')) t = t.substring(0, t.length - 1);
          return t.split('|').map((c) => c.trim()).toList();
        }
        final headers = splitRow(trimmed);
        idx += 2;
        final rows = <List<String>>[];
        while (idx < lines.length && lines[idx].trim().startsWith('|')) {
          rows.add(splitRow(lines[idx]));
          idx++;
        }
        out.add(_TableBlock(headers, rows));
        continue;
      }
    }
    if (trimmed.startsWith('>')) {
      final q = <String>[];
      while (idx < lines.length && lines[idx].trim().startsWith('>')) {
        q.add(lines[idx].trim().substring(1).trim());
        idx++;
      }
      out.add(_QuoteBlock(q.join('\n')));
      continue;
    }
    var lead = 0;
    while (lead < line.length && line[lead] == ' ') {
      lead++;
    }
    if (trimmed.startsWith('• ') || trimmed.startsWith('- ') || trimmed.startsWith('* ')) {
      out.add(_BulletBlock('•', trimmed.substring(2), lead ~/ 2));
      idx++;
      continue;
    }
    final nm = _numberedRe.firstMatch(trimmed);
    if (nm != null) {
      out.add(_BulletBlock(nm.group(1)!, nm.group(2)!, lead ~/ 2));
      idx++;
      continue;
    }
    final pLines = [trimmed];
    idx++;
    while (idx < lines.length) {
      final nxt = lines[idx].trim();
      if (nxt.isEmpty || nxt.startsWith('```') || nxt.startsWith(r'$$') || nxt.startsWith(r'\[') || nxt.startsWith('#') || nxt.startsWith('>') || nxt.startsWith('• ') || nxt.startsWith('- ') || nxt.startsWith('* ') || nxt.startsWith('|') || nxt == '---' || _numberedRe.hasMatch(nxt)) {
        break;
      }
      pLines.add(nxt);
      idx++;
    }
    out.add(_ParagraphBlock(pLines.join('\n')));
  }
  return out;
}

class MarkdownText extends StatelessWidget {
  final String text;
  final TextStyle? style;
  final bool selectable;
  const MarkdownText(this.text, {super.key, this.style, this.selectable = true});

  @override
  Widget build(BuildContext context) {
    final base = style ?? Theme.of(context).textTheme.bodyMedium!;
    final scheme = Theme.of(context).colorScheme;
    final blocks = _parseBlocks(text);
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < blocks.length; i++) ...[
          if (i > 0) const SizedBox(height: 8),
          _buildBlock(context, blocks[i], base, scheme),
        ],
      ],
    );
    return selectable ? SelectionArea(child: content) : content;
  }

  Widget _buildBlock(BuildContext context, _RichBlock block, TextStyle base, ColorScheme scheme) => switch (block) {
        _HeadingBlock(:final level, :final text) => Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text.rich(TextSpan(children: parseInline(text, base.copyWith(fontWeight: FontWeight.bold, fontSize: (base.fontSize ?? 15) + (level <= 2 ? 2 : 1))))),
          ),
        _CodeBlock(:final lang, :final code) => Container(
            width: double.infinity,
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest.withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(9)),
                ),
                child: Row(children: [
                  Expanded(child: Text(lang.isEmpty ? 'KOD' : lang.toUpperCase(), style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: scheme.onSurfaceVariant))),
                  InkWell(
                    onTap: () => Clipboard.setData(ClipboardData(text: code)),
                    child: Padding(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2), child: Text('Kopyala', style: TextStyle(fontSize: 11, color: scheme.primary, fontWeight: FontWeight.w600))),
                  ),
                ]),
              ),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.all(12),
                child: Text(code, style: base.copyWith(fontFamily: 'monospace', fontSize: ((base.fontSize ?? 15) - 2).clamp(11, 24), height: 1.45)),
              ),
            ]),
          ),
        _MathBlock(:final latex) => _MathBlockCard(latex: latex, base: base, scheme: scheme),
        _TableBlock(:final headers, :final rows) => Container(
            width: double.infinity,
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.all(10),
              child: Table(
                defaultColumnWidth: const IntrinsicColumnWidth(),
                border: TableBorder(horizontalInside: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.6))),
                children: [
                  TableRow(children: [
                    for (final h in headers)
                      Padding(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6), child: Text.rich(TextSpan(children: parseInline(h, base.copyWith(fontWeight: FontWeight.w700, fontSize: (base.fontSize ?? 15) - 1))))),
                  ]),
                  for (final r in rows)
                    TableRow(children: [
                      for (var c = 0; c < headers.length; c++)
                        Padding(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6), child: Text.rich(TextSpan(children: parseInline(c < r.length ? r[c] : '', base.copyWith(fontSize: (base.fontSize ?? 15) - 1))))),
                    ]),
                ],
              ),
            ),
          ),
        _BulletBlock(:final marker, :final text, :final indent) => Padding(
            padding: EdgeInsets.only(left: (indent.clamp(0, 3) * 14).toDouble()),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('$marker ', style: base.copyWith(fontWeight: FontWeight.w700, color: scheme.primary)),
              Expanded(child: Text.rich(TextSpan(children: parseInline(text, base)), style: base)),
            ]),
          ),
        _QuoteBlock(:final text) => Container(
            padding: const EdgeInsets.only(left: 10, top: 2, bottom: 2),
            decoration: BoxDecoration(border: Border(left: BorderSide(color: scheme.primary.withValues(alpha: 0.6), width: 3))),
            child: Text.rich(TextSpan(children: parseInline(text, base.copyWith(color: scheme.onSurfaceVariant)))),
          ),
        _DividerBlock() => const Divider(),
        _ParagraphBlock(:final text) => Text.rich(TextSpan(children: parseInline(text, base)), style: base),
      };
}

class _MathBlockCard extends StatelessWidget {
  final String latex;
  final TextStyle base;
  final ColorScheme scheme;
  const _MathBlockCard({required this.latex, required this.base, required this.scheme});

  @override
  Widget build(BuildContext context) {
    final mathStyle = base.copyWith(fontFamily: 'serif', fontStyle: FontStyle.italic, fontSize: (base.fontSize ?? 15) + 2);
    final mat = MathFormatter.extractMatrix(latex);
    final frac = mat == null ? MathFormatter.extractTopFraction(latex) : null;
    Widget inner;
    if (mat != null) {
      inner = Row(mainAxisSize: MainAxisSize.min, children: [
        if (mat.$1.isNotEmpty) Padding(padding: const EdgeInsets.only(right: 8), child: Text(mat.$1, style: mathStyle)),
        Text('[ ', style: mathStyle.copyWith(fontSize: (mathStyle.fontSize ?? 17) + 8, fontStyle: FontStyle.normal)),
        Column(mainAxisSize: MainAxisSize.min, children: [
          for (final row in mat.$2)
            Row(mainAxisSize: MainAxisSize.min, children: [
              for (final cell in row) Padding(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2), child: Text(cell, style: mathStyle.copyWith(fontStyle: FontStyle.normal))),
            ]),
        ]),
        Text(' ]', style: mathStyle.copyWith(fontSize: (mathStyle.fontSize ?? 17) + 8, fontStyle: FontStyle.normal)),
        if (mat.$3.isNotEmpty) Padding(padding: const EdgeInsets.only(left: 8), child: Text(mat.$3, style: mathStyle)),
      ]);
    } else if (frac != null) {
      inner = Row(mainAxisSize: MainAxisSize.min, children: [
        if (frac.$1.isNotEmpty) Padding(padding: const EdgeInsets.only(right: 8), child: Text(frac.$1, style: mathStyle)),
        IntrinsicWidth(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(frac.$2, style: mathStyle),
            Container(height: 1, margin: const EdgeInsets.symmetric(vertical: 3), color: scheme.onSurface.withValues(alpha: 0.75)),
            Text(frac.$3, style: mathStyle),
          ]),
        ),
        if (frac.$4.isNotEmpty) Padding(padding: const EdgeInsets.only(left: 8), child: Text(frac.$4, style: mathStyle)),
      ]);
    } else {
      inner = Text(MathFormatter.formatLatex(latex), style: mathStyle);
    }
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: scheme.primaryContainer.withValues(alpha: 0.22),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.primary.withValues(alpha: 0.24)),
      ),
      child: Center(child: SingleChildScrollView(scrollDirection: Axis.horizontal, child: inner)),
    );
  }
}

/// Bağlam cümlesinde kelimeyi kalın ve turuncu gösterir.
Widget highlightedWordInContext(String text, String word, TextStyle base) {
  final idx = word.isEmpty ? -1 : text.toLowerCase().indexOf(word.toLowerCase());
  if (idx < 0) return Text(text, style: base);
  return Text.rich(TextSpan(style: base, children: [
    TextSpan(text: text.substring(0, idx)),
    TextSpan(text: text.substring(idx, idx + word.length), style: base.copyWith(fontWeight: FontWeight.bold, color: const Color(0xFFFF9500))),
    TextSpan(text: text.substring(idx + word.length)),
  ]));
}
