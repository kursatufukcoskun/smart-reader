package com.kursat.reader.ui.shared

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

/** LaTeX ifadelerini temiz Unicode matematik tipografisine çevirir. */
object MathFormatter {
    private val symbols = listOf(
        "\\Alpha" to "Α", "\\Beta" to "Β", "\\Gamma" to "Γ", "\\Delta" to "Δ",
        "\\Epsilon" to "Ε", "\\Zeta" to "Ζ", "\\Eta" to "Η", "\\Theta" to "Θ",
        "\\Iota" to "Ι", "\\Kappa" to "Κ", "\\Lambda" to "Λ", "\\Mu" to "Μ",
        "\\Nu" to "Ν", "\\Xi" to "Ξ", "\\Pi" to "Π", "\\Rho" to "Ρ",
        "\\Sigma" to "Σ", "\\Tau" to "Τ", "\\Upsilon" to "Υ", "\\Phi" to "Φ",
        "\\Chi" to "Χ", "\\Psi" to "Ψ", "\\Omega" to "Ω",
        "\\varepsilon" to "ε", "\\varphi" to "φ", "\\vartheta" to "ϑ", "\\varrho" to "ϱ", "\\varpi" to "ϖ",
        "\\alpha" to "α", "\\beta" to "β", "\\gamma" to "γ", "\\delta" to "δ",
        "\\epsilon" to "ε", "\\zeta" to "ζ", "\\eta" to "η", "\\theta" to "θ",
        "\\iota" to "ι", "\\kappa" to "κ", "\\lambda" to "λ", "\\mu" to "μ",
        "\\nu" to "ν", "\\xi" to "ξ", "\\pi" to "π", "\\rho" to "ρ",
        "\\sigma" to "σ", "\\varsigma" to "ς", "\\tau" to "τ", "\\upsilon" to "υ",
        "\\phi" to "φ", "\\chi" to "χ", "\\psi" to "ψ", "\\omega" to "ω",
        "\\sum" to "∑", "\\prod" to "∏", "\\coprod" to "∐", "\\int" to "∫",
        "\\iint" to "∬", "\\iiint" to "∭", "\\oint" to "∮",
        "\\partial" to "∂", "\\nabla" to "∇", "\\infty" to "∞",
        "\\approx" to "≈", "\\simeq" to "≃", "\\cong" to "≅", "\\equiv" to "≡",
        "\\neq" to "≠", "\\ne" to "≠", "\\leq" to "≤", "\\le" to "≤",
        "\\geq" to "≥", "\\ge" to "≥", "\\ll" to "≪", "\\gg" to "≫",
        "\\sim" to "∼", "\\propto" to "∝", "\\perp" to "⊥", "\\parallel" to "∥",
        "\\notin" to "∉", "\\in" to "∈", "\\ni" to "∋",
        "\\subseteq" to "⊆", "\\supseteq" to "⊇", "\\subset" to "⊂", "\\supset" to "⊃",
        "\\cup" to "∪", "\\cap" to "∩", "\\emptyset" to "∅", "\\varnothing" to "∅",
        "\\forall" to "∀", "\\exists" to "∃", "\\neg" to "¬", "\\lnot" to "¬",
        "\\land" to "∧", "\\wedge" to "∧", "\\lor" to "∨", "\\vee" to "∨",
        "\\Longleftrightarrow" to "⟺", "\\Leftrightarrow" to "⇔", "\\iff" to "⇔",
        "\\Longrightarrow" to "⟹", "\\Rightarrow" to "⇒", "\\implies" to "⇒",
        "\\Longleftarrow" to "⟸", "\\Leftarrow" to "⇐",
        "\\leftrightarrow" to "↔", "\\longrightarrow" to "⟶", "\\rightarrow" to "→", "\\to" to "→",
        "\\longleftarrow" to "⟵", "\\leftarrow" to "←", "\\gets" to "←",
        "\\mapsto" to "↦", "\\uparrow" to "↑", "\\downarrow" to "↓",
        "\\times" to "×", "\\cdot" to "·", "\\div" to "÷", "\\pm" to "±", "\\mp" to "∓",
        "\\oplus" to "⊕", "\\otimes" to "⊗", "\\odot" to "⊙", "\\circ" to "∘", "\\bullet" to "•",
        "\\star" to "⋆", "\\ast" to "∗", "\\dagger" to "†", "\\top" to "ᵀ", "\\prime" to "′",
        "\\cdots" to "⋯", "\\ldots" to "…", "\\dots" to "…", "\\vdots" to "⋮", "\\ddots" to "⋱",
        "\\lfloor" to "⌊", "\\rfloor" to "⌋", "\\lceil" to "⌈", "\\rceil" to "⌉",
        "\\langle" to "⟨", "\\rangle" to "⟩", "\\lvert" to "|", "\\rvert" to "|",
        "\\lVert" to "‖", "\\rVert" to "‖", "\\|" to "‖", "\\{" to "{", "\\}" to "}",
        "\\_" to "_", "\\%" to "%", "\\&" to "&", "\\#" to "#",
        "\\argmax" to "argmax", "\\argmin" to "argmin", "\\softmax" to "softmax",
        "\\sigmoid" to "sigmoid", "\\tanh" to "tanh", "\\sinh" to "sinh", "\\cosh" to "cosh",
        "\\exp" to "exp", "\\log" to "log", "\\ln" to "ln", "\\lg" to "lg",
        "\\sin" to "sin", "\\cos" to "cos", "\\tan" to "tan", "\\cot" to "cot",
        "\\max" to "max", "\\min" to "min", "\\sup" to "sup", "\\inf" to "inf",
        "\\lim" to "lim", "\\arg" to "arg", "\\det" to "det", "\\dim" to "dim",
        "\\Pr" to "Pr", "\\deg" to "deg", "\\mod" to "mod", "\\pmod" to "mod",
        "\\qquad" to "  ", "\\quad" to "  ", "\\;" to " ", "\\:" to " ", "\\," to " ", "\\!" to ""
    )

    private val superMap = mapOf(
        '0' to '⁰', '1' to '¹', '2' to '²', '3' to '³', '4' to '⁴', '5' to '⁵', '6' to '⁶', '7' to '⁷', '8' to '⁸', '9' to '⁹',
        '+' to '⁺', '-' to '⁻', '=' to '⁼', '(' to '⁽', ')' to '⁾',
        'a' to 'ᵃ', 'b' to 'ᵇ', 'c' to 'ᶜ', 'd' to 'ᵈ', 'e' to 'ᵉ', 'f' to 'ᶠ', 'g' to 'ᵍ', 'h' to 'ʰ', 'i' to 'ⁱ',
        'j' to 'ʲ', 'k' to 'ᵏ', 'l' to 'ˡ', 'm' to 'ᵐ', 'n' to 'ⁿ', 'o' to 'ᵒ', 'p' to 'ᵖ', 'r' to 'ʳ', 's' to 'ˢ',
        't' to 'ᵗ', 'u' to 'ᵘ', 'v' to 'ᵛ', 'w' to 'ʷ', 'x' to 'ˣ', 'y' to 'ʸ', 'z' to 'ᶻ',
        'A' to 'ᴬ', 'B' to 'ᴮ', 'D' to 'ᴰ', 'E' to 'ᴱ', 'G' to 'ᴳ', 'H' to 'ᴴ', 'I' to 'ᴵ', 'J' to 'ᴶ', 'K' to 'ᴷ',
        'L' to 'ᴸ', 'M' to 'ᴹ', 'N' to 'ᴺ', 'O' to 'ᴼ', 'P' to 'ᴾ', 'R' to 'ᴿ', 'T' to 'ᵀ', 'U' to 'ᵁ', 'V' to 'ⱽ', 'W' to 'ᵂ',
        '*' to '⁎', '\'' to '′', '⊤' to 'ᵀ', 'ᵀ' to 'ᵀ', '′' to '′'
    )

    private val subMap = mapOf(
        '0' to '₀', '1' to '₁', '2' to '₂', '3' to '₃', '4' to '₄', '5' to '₅', '6' to '₆', '7' to '₇', '8' to '₈', '9' to '₉',
        '+' to '₊', '-' to '₋', '=' to '₌', '(' to '₍', ')' to '₎',
        'a' to 'ₐ', 'e' to 'ₑ', 'h' to 'ₕ', 'i' to 'ᵢ', 'j' to 'ⱼ', 'k' to 'ₖ', 'l' to 'ₗ', 'm' to 'ₘ', 'n' to 'ₙ',
        'o' to 'ₒ', 'p' to 'ₚ', 'r' to 'ᵣ', 's' to 'ₛ', 't' to 'ₜ', 'u' to 'ᵤ', 'v' to 'ᵥ', 'x' to 'ₓ'
    )

    private val bbMap = mapOf('R' to "ℝ", 'N' to "ℕ", 'Z' to "ℤ", 'Q' to "ℚ", 'C' to "ℂ", 'E' to "𝔼", 'P' to "ℙ", 'I' to "𝕀", '1' to "𝟙")
    private val calMap = mapOf('O' to "𝒪", 'L' to "ℒ", 'N' to "𝒩", 'F' to "ℱ", 'D' to "𝒟", 'H' to "ℋ", 'X' to "𝒳", 'Y' to "𝒴", 'S' to "𝒮", 'P' to "𝒫", 'T' to "𝒯")

    private fun readBraced(s: String, start: Int): Pair<String, Int>? {
        var i = start
        while (i < s.length && s[i] == ' ') i++
        if (i >= s.length || s[i] != '{') return null
        var depth = 0
        val contentStart = i + 1
        var cur = i
        while (cur < s.length) {
            val ch = s[cur]
            if (ch == '\\') { cur += 2; continue }
            if (ch == '{') depth++
            else if (ch == '}') {
                depth--
                if (depth == 0) return s.substring(contentStart, cur) to (cur + 1)
            }
            cur++
        }
        return null
    }

    private fun replaceUnary(s: String, macro: String, transform: (String) -> String): String {
        val sb = StringBuilder()
        var i = 0
        while (i < s.length) {
            if (s.startsWith(macro, i)) {
                val after = i + macro.length
                if (after < s.length && s[after].isLetter()) {
                    sb.append(s[i]); i++; continue
                }
                val arg = readBraced(s, after)
                if (arg != null) {
                    sb.append(transform(arg.first))
                    i = arg.second
                    continue
                }
            }
            sb.append(s[i]); i++
        }
        return sb.toString()
    }

    private fun replaceBinary(s: String, macro: String, transform: (String, String) -> String): String {
        val sb = StringBuilder()
        var i = 0
        while (i < s.length) {
            if (s.startsWith(macro, i)) {
                val after = i + macro.length
                if (after < s.length && s[after].isLetter()) {
                    sb.append(s[i]); i++; continue
                }
                val a = readBraced(s, after)
                val b = a?.let { readBraced(s, it.second) }
                if (a != null && b != null) {
                    sb.append(transform(a.first, b.first))
                    i = b.second
                    continue
                }
            }
            sb.append(s[i]); i++
        }
        return sb.toString()
    }

    private fun isSimple(s: String): Boolean {
        val t = s.trim()
        return t.length <= 3 || (!t.contains(' ') && !t.contains('+') && !t.contains('-') && !t.contains('/'))
    }

    private fun toSuper(s: String): String {
        val t = s.trim()
        val sb = StringBuilder()
        for (ch in t) {
            val m = superMap[ch] ?: return if (t.length == 1) "^$t" else "^($t)"
            sb.append(m)
        }
        return sb.toString()
    }

    private fun toSub(s: String): String {
        val t = s.trim()
        val sb = StringBuilder()
        for (ch in t) {
            val m = subMap[ch] ?: return if (t.length == 1) "_$t" else "_($t)"
            sb.append(m)
        }
        return sb.toString()
    }

    private fun applyScripts(s: String): String {
        val sb = StringBuilder()
        var i = 0
        while (i < s.length) {
            val ch = s[i]
            if (ch == '^' || ch == '_') {
                val arg = readBraced(s, i + 1)
                if (arg != null) {
                    val inner = applyScripts(arg.first)
                    sb.append(if (ch == '^') toSuper(inner) else toSub(inner))
                    i = arg.second
                    continue
                } else if (i + 1 < s.length && !s[i + 1].isWhitespace() && s[i + 1] != '}') {
                    val tok = s[i + 1].toString()
                    sb.append(if (ch == '^') toSuper(tok) else toSub(tok))
                    i += 2
                    continue
                }
            }
            sb.append(ch); i++
        }
        return sb.toString()
    }

    private fun replaceMatricesInline(s: String): String {
        var out = s
        for (env in listOf("bmatrix", "pmatrix", "Bmatrix", "vmatrix", "Vmatrix", "matrix", "smallmatrix", "cases")) {
            val begin = "\\begin{$env}"
            val end = "\\end{$env}"
            while (true) {
                val b = out.indexOf(begin)
                if (b < 0) break
                val e = out.indexOf(end, b + begin.length)
                if (e < 0) break
                val body = out.substring(b + begin.length, e)
                val rows = body.split("\\\\").map { it.trim() }.filter { it.isNotEmpty() }.map { r ->
                    r.split("&").joinToString(", ") { it.trim() }
                }
                val rep = if (env == "cases") "{ ${rows.joinToString("; ")} }" else "[${rows.joinToString("; ")}]"
                out = out.substring(0, b) + rep + out.substring(e + end.length)
            }
        }
        return out
    }

    fun formatLatex(raw: String): String {
        var s = raw.trim()
        s = when {
            s.startsWith("$$") && s.endsWith("$$") && s.length >= 4 -> s.substring(2, s.length - 2)
            s.startsWith("\\[") && s.endsWith("\\]") && s.length >= 4 -> s.substring(2, s.length - 2)
            s.startsWith("\\(") && s.endsWith("\\)") && s.length >= 4 -> s.substring(2, s.length - 2)
            s.startsWith("$") && s.endsWith("$") && s.length >= 2 -> s.substring(1, s.length - 1)
            else -> s
        }
        s = replaceMatricesInline(s)
        for (strip in listOf("\\displaystyle", "\\textstyle", "\\scriptstyle", "\\limits", "\\nolimits", "\\left", "\\right", "\\Bigg", "\\bigg", "\\Big", "\\big")) {
            s = s.replace(strip, "")
        }
        repeat(5) {
            val prev = s
            for (m in listOf("\\text", "\\textrm", "\\mathrm", "\\operatorname", "\\mathsf", "\\mathtt", "\\textbf", "\\textit", "\\mathit", "\\mathbf", "\\boldsymbol", "\\bm", "\\underline", "\\color")) {
                s = replaceUnary(s, m) { it }
            }
            s = replaceUnary(s, "\\boxed") { "[ $it ]" }
            s = replaceUnary(s, "\\mathbb") { arg -> arg.map { bbMap[it] ?: it.toString() }.joinToString("") }
            s = replaceUnary(s, "\\mathcal") { arg -> arg.map { calMap[it] ?: it.toString() }.joinToString("") }
            s = replaceUnary(s, "\\hat") { "$it\u0302" }
            s = replaceUnary(s, "\\widehat") { "$it\u0302" }
            s = replaceUnary(s, "\\bar") { "$it\u0304" }
            s = replaceUnary(s, "\\overline") { "$it\u0304" }
            s = replaceUnary(s, "\\tilde") { "$it\u0303" }
            s = replaceUnary(s, "\\vec") { "$it\u20D7" }
            s = replaceUnary(s, "\\dot") { "$it\u0307" }
            s = replaceUnary(s, "\\sqrt") { arg -> if (isSimple(arg)) "√$arg" else "√($arg)" }
            for (frac in listOf("\\frac", "\\dfrac", "\\tfrac")) {
                s = replaceBinary(s, frac) { num, den ->
                    val n = if (isSimple(num)) num else "($num)"
                    val d = if (isSimple(den)) den else "($den)"
                    "$n / $d"
                }
            }
            if (s == prev) return@repeat
        }
        for ((cmd, rep) in symbols) {
            if (s.contains(cmd)) {
                s = if (cmd.last().isLetter()) {
                    Regex(Regex.escape(cmd) + "(?![A-Za-z])").replace(s, Regex.escapeReplacement(rep))
                } else {
                    s.replace(cmd, rep)
                }
            }
        }
        s = applyScripts(s)
        return s.replace("{", "").replace("}", "").replace(Regex(" {2,}"), " ").trim()
    }

    data class FractionParts(val prefix: String, val num: String, val den: String, val suffix: String)
    data class MatrixParts(val prefix: String, val rows: List<List<String>>, val suffix: String)

    fun extractTopFraction(raw: String): FractionParts? {
        var s = raw.trim()
        if (s.startsWith("$$") && s.endsWith("$$")) s = s.substring(2, s.length - 2)
        else if (s.startsWith("\\[") && s.endsWith("\\]")) s = s.substring(2, s.length - 2)
        for (frac in listOf("\\frac", "\\dfrac", "\\tfrac")) {
            val idx = s.indexOf(frac)
            if (idx < 0) continue
            var depth = 0
            for (k in 0 until idx) {
                if (s[k] == '{') depth++ else if (s[k] == '}') depth--
            }
            if (depth != 0) continue
            val a = readBraced(s, idx + frac.length) ?: continue
            val b = readBraced(s, a.second) ?: continue
            return FractionParts(
                prefix = formatLatex(s.substring(0, idx)),
                num = formatLatex(a.first),
                den = formatLatex(b.first),
                suffix = formatLatex(s.substring(b.second))
            )
        }
        return null
    }

    fun extractMatrix(raw: String): MatrixParts? {
        var s = raw.trim()
        if (s.startsWith("$$") && s.endsWith("$$")) s = s.substring(2, s.length - 2)
        else if (s.startsWith("\\[") && s.endsWith("\\]")) s = s.substring(2, s.length - 2)
        for (env in listOf("bmatrix", "pmatrix", "matrix", "vmatrix")) {
            val begin = "\\begin{$env}"
            val end = "\\end{$env}"
            val b = s.indexOf(begin)
            if (b < 0) continue
            val e = s.indexOf(end, b + begin.length)
            if (e < 0) continue
            val body = s.substring(b + begin.length, e)
            val rows = body.split("\\\\").map { it.trim() }.filter { it.isNotEmpty() }.map { r ->
                r.split("&").map { formatLatex(it) }
            }
            if (rows.isEmpty()) continue
            return MatrixParts(
                prefix = formatLatex(s.substring(0, b)),
                rows = rows,
                suffix = formatLatex(s.substring(e + end.length))
            )
        }
        return null
    }

    fun cleanStrayLatex(text: String): String {
        if (!text.contains('\\')) return text
        var s = text
        repeat(4) {
            val prev = s
            for (m in listOf("\\text", "\\textrm", "\\mathrm", "\\operatorname", "\\mathbf", "\\mathit", "\\boldsymbol", "\\bm")) {
                s = replaceUnary(s, m) { it }
            }
            s = replaceUnary(s, "\\mathbb") { arg -> arg.map { bbMap[it] ?: it.toString() }.joinToString("") }
            s = replaceUnary(s, "\\mathcal") { arg -> arg.map { calMap[it] ?: it.toString() }.joinToString("") }
            s = replaceUnary(s, "\\sqrt") { arg -> if (isSimple(arg)) "√$arg" else "√($arg)" }
            for (frac in listOf("\\frac", "\\dfrac", "\\tfrac")) {
                s = replaceBinary(s, frac) { num, den ->
                    val n = if (isSimple(num)) num else "($num)"
                    val d = if (isSimple(den)) den else "($den)"
                    "$n / $d"
                }
            }
            if (s == prev) return@repeat
        }
        for ((cmd, rep) in symbols) {
            if (cmd.length >= 3 && cmd.last().isLetter() && s.contains(cmd)) {
                s = Regex(Regex.escape(cmd) + "(?![A-Za-z])").replace(s, Regex.escapeReplacement(rep))
            }
        }
        return s
    }
}

/**
 * Satır içi Markdown + LaTeX ayrıştırıcısı (**kalın**, *italik*, `kod`, $formül$, \(formül\)).
 */
fun parseInlineMarkdown(raw: String): AnnotatedString = buildAnnotatedString {
    val cleaned = MathFormatter.cleanStrayLatex(raw)
    var i = 0
    val n = cleaned.length
    while (i < n) {
        if (cleaned.startsWith("\\(", i)) {
            val end = cleaned.indexOf("\\)", i + 2)
            if (end > i + 2) {
                withStyle(SpanStyle(fontFamily = FontFamily.Serif, fontStyle = FontStyle.Italic)) {
                    append(MathFormatter.formatLatex(cleaned.substring(i + 2, end)))
                }
                i = end + 2
                continue
            }
        }
        if (cleaned[i] == '$' && !cleaned.startsWith("$$", i)) {
            if (i + 1 < n && cleaned[i + 1] != ' ') {
                val end = cleaned.indexOf('$', i + 1)
                if (end > i + 1) {
                    val inner = cleaned.substring(i + 1, end)
                    val isCurrency = inner.first().isDigit() && inner.all { it.isDigit() || it == '.' || it == ',' }
                    if (!inner.contains('\n') && !isCurrency) {
                        withStyle(SpanStyle(fontFamily = FontFamily.Serif, fontStyle = FontStyle.Italic)) {
                            append(MathFormatter.formatLatex(inner))
                        }
                        i = end + 1
                        continue
                    }
                }
            }
        }
        if (cleaned.startsWith("**", i)) {
            val end = cleaned.indexOf("**", i + 2)
            if (end > i + 2) {
                withStyle(SpanStyle(fontWeight = FontWeight.Bold)) {
                    append(parseInlineMarkdown(cleaned.substring(i + 2, end)))
                }
                i = end + 2
                continue
            }
        }
        if (cleaned.startsWith("`", i) && !cleaned.startsWith("```", i)) {
            val end = cleaned.indexOf('`', i + 1)
            if (end > i + 1) {
                withStyle(SpanStyle(fontFamily = FontFamily.Monospace, background = Color(0x1F808080))) {
                    append(" ${cleaned.substring(i + 1, end)} ")
                }
                i = end + 1
                continue
            }
        }
        if (cleaned.startsWith("*", i) && !cleaned.startsWith("**", i)) {
            val end = cleaned.indexOf('*', i + 1)
            if (end > i + 1 && !cleaned.substring(i + 1, end).contains('\n')) {
                withStyle(SpanStyle(fontStyle = FontStyle.Italic)) {
                    append(parseInlineMarkdown(cleaned.substring(i + 1, end)))
                }
                i = end + 1
                continue
            }
        }
        append(cleaned[i])
        i++
    }
}

private sealed class RichBlock {
    data class Heading(val level: Int, val text: String) : RichBlock()
    data class Code(val lang: String, val code: String) : RichBlock()
    data class Math(val latex: String) : RichBlock()
    data class Table(val headers: List<String>, val rows: List<List<String>>) : RichBlock()
    data class Bullet(val marker: String, val text: String, val indent: Int) : RichBlock()
    data class Quote(val text: String) : RichBlock()
    data object Divider : RichBlock()
    data class Paragraph(val text: String) : RichBlock()
}

private val numberedBulletRe = Regex("^(\\d+[.)])\\s+(.*)$")

private fun parseRichBlocks(raw: String): List<RichBlock> {
    val lines = raw.replace("\r\n", "\n").split("\n")
    val out = ArrayList<RichBlock>()
    var idx = 0
    while (idx < lines.size) {
        val line = lines[idx]
        val trimmed = line.trim()
        if (trimmed.isEmpty()) { idx++; continue }

        if (trimmed.startsWith("```")) {
            val lang = trimmed.removePrefix("```").trim()
            idx++
            val buf = ArrayList<String>()
            while (idx < lines.size && !lines[idx].trim().startsWith("```")) {
                buf.add(lines[idx]); idx++
            }
            if (idx < lines.size) idx++
            out.add(RichBlock.Code(lang, buf.joinToString("\n")))
            continue
        }

        if (trimmed.startsWith("$$") || trimmed.startsWith("\\[")) {
            val closeTok = if (trimmed.startsWith("$$")) "$$" else "\\]"
            if (trimmed.length > 4 && trimmed.endsWith(closeTok)) {
                out.add(RichBlock.Math(trimmed.substring(2, trimmed.length - 2)))
                idx++; continue
            }
            val buf = ArrayList<String>()
            val firstRest = trimmed.substring(2).trim()
            if (firstRest.isNotEmpty()) buf.add(firstRest)
            idx++
            while (idx < lines.size) {
                val l = lines[idx].trim()
                if (l.endsWith(closeTok)) {
                    val before = l.dropLast(2).trim()
                    if (before.isNotEmpty()) buf.add(before)
                    idx++; break
                }
                buf.add(lines[idx]); idx++
            }
            out.add(RichBlock.Math(buf.joinToString("\n")))
            continue
        }

        if (trimmed == "---" || trimmed == "***" || trimmed == "___") {
            out.add(RichBlock.Divider); idx++; continue
        }

        if (trimmed.startsWith("#")) {
            val hashes = trimmed.takeWhile { it == '#' }.length
            if (hashes in 1..4 && trimmed.length > hashes && trimmed[hashes] == ' ') {
                out.add(RichBlock.Heading(hashes, trimmed.substring(hashes + 1).trim()))
                idx++; continue
            }
        }

        if (trimmed.startsWith("|") && idx + 1 < lines.size) {
            val sep = lines[idx + 1].trim()
            if (sep.startsWith("|") && sep.contains("-")) {
                fun splitRow(r: String): List<String> =
                    r.trim().removePrefix("|").removeSuffix("|").split("|").map { it.trim() }
                val headers = splitRow(trimmed)
                idx += 2
                val rows = ArrayList<List<String>>()
                while (idx < lines.size && lines[idx].trim().startsWith("|")) {
                    rows.add(splitRow(lines[idx])); idx++
                }
                out.add(RichBlock.Table(headers, rows))
                continue
            }
        }

        if (trimmed.startsWith(">")) {
            val q = ArrayList<String>()
            while (idx < lines.size && lines[idx].trim().startsWith(">")) {
                q.add(lines[idx].trim().removePrefix(">").trim()); idx++
            }
            out.add(RichBlock.Quote(q.joinToString("\n")))
            continue
        }

        val indent = line.takeWhile { it == ' ' }.length / 2
        if (trimmed.startsWith("• ") || trimmed.startsWith("- ") || trimmed.startsWith("* ")) {
            out.add(RichBlock.Bullet("•", trimmed.substring(2), indent))
            idx++; continue
        }
        val numMatch = numberedBulletRe.matchEntire(trimmed)
        if (numMatch != null) {
            out.add(RichBlock.Bullet(numMatch.groupValues[1], numMatch.groupValues[2], indent))
            idx++; continue
        }

        val pLines = ArrayList<String>().apply { add(trimmed) }
        idx++
        while (idx < lines.size) {
            val nxt = lines[idx].trim()
            if (nxt.isEmpty() || nxt.startsWith("```") || nxt.startsWith("$$") || nxt.startsWith("\\[") ||
                nxt.startsWith("#") || nxt.startsWith(">") || nxt.startsWith("• ") || nxt.startsWith("- ") ||
                nxt.startsWith("* ") || nxt.startsWith("|") || nxt == "---" || numberedBulletRe.matches(nxt)
            ) break
            pLines.add(nxt); idx++
        }
        out.add(RichBlock.Paragraph(pLines.joinToString("\n")))
    }
    return out
}

/** Blok + satır içi Markdown ve LaTeX formül görünümü (AI paneli, sohbet, Feynman). */
@Composable
fun RichMarkdownText(
    text: String,
    fontSize: TextUnit = 16.sp,
    lineHeight: TextUnit = 24.sp,
    modifier: Modifier = Modifier
) {
    val blocks = remember(text) { parseRichBlocks(text) }
    val ctx = LocalContext.current
    SelectionContainer(modifier = modifier.fillMaxWidth()) {
        Column(verticalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.fillMaxWidth()) {
            blocks.forEach { block ->
                when (block) {
                    is RichBlock.Heading -> Text(
                        text = parseInlineMarkdown(block.text),
                        fontSize = if (block.level <= 2) (fontSize.value + 2).sp else (fontSize.value + 1).sp,
                        fontWeight = FontWeight.Bold,
                        modifier = Modifier.padding(top = 4.dp)
                    )
                    is RichBlock.Code -> {
                        var copied by remember(block.code) { mutableStateOf(false) }
                        Surface(
                            shape = RoundedCornerShape(10.dp),
                            color = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.45f),
                            border = BorderStroke(1.dp, MaterialTheme.colorScheme.outlineVariant),
                            modifier = Modifier.fillMaxWidth()
                        ) {
                            Column {
                                Row(
                                    verticalAlignment = Alignment.CenterVertically,
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .background(MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.7f))
                                        .padding(horizontal = 10.dp, vertical = 2.dp)
                                ) {
                                    Text(
                                        block.lang.ifEmpty { "KOD" }.uppercase(),
                                        style = MaterialTheme.typography.labelSmall,
                                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                                        modifier = Modifier.weight(1f)
                                    )
                                    TextButton(onClick = {
                                        val cm = ctx.getSystemService(Context.CLIPBOARD_SERVICE) as? ClipboardManager
                                        cm?.setPrimaryClip(ClipData.newPlainText("Kod", block.code))
                                        copied = true
                                    }) {
                                        Text(if (copied) "Kopyalandı ✓" else "Kopyala", style = MaterialTheme.typography.labelSmall)
                                    }
                                }
                                Text(
                                    text = block.code,
                                    fontFamily = FontFamily.Monospace,
                                    fontSize = (fontSize.value - 3).coerceAtLeast(12f).sp,
                                    lineHeight = (fontSize.value + 2).sp,
                                    modifier = Modifier
                                        .horizontalScroll(rememberScrollState())
                                        .padding(12.dp)
                                )
                            }
                        }
                    }
                    is RichBlock.Math -> MathBlockCard(latex = block.latex, fontSize = (fontSize.value + 2).sp)
                    is RichBlock.Table -> {
                        Surface(
                            shape = RoundedCornerShape(10.dp),
                            color = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.35f),
                            border = BorderStroke(1.dp, MaterialTheme.colorScheme.outlineVariant),
                            modifier = Modifier.fillMaxWidth()
                        ) {
                            Column(
                                modifier = Modifier
                                    .horizontalScroll(rememberScrollState())
                                    .padding(10.dp),
                                verticalArrangement = Arrangement.spacedBy(6.dp)
                            ) {
                                Row(horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                                    block.headers.forEach { h ->
                                        Text(
                                            parseInlineMarkdown(h),
                                            fontWeight = FontWeight.SemiBold,
                                            fontSize = (fontSize.value - 2).sp,
                                            modifier = Modifier.widthIn(min = 64.dp)
                                        )
                                    }
                                }
                                HorizontalDivider()
                                block.rows.forEach { r ->
                                    Row(horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                                        r.forEach { cell ->
                                            Text(
                                                parseInlineMarkdown(cell),
                                                fontSize = (fontSize.value - 2).sp,
                                                modifier = Modifier.widthIn(min = 64.dp)
                                            )
                                        }
                                    }
                                }
                            }
                        }
                    }
                    is RichBlock.Bullet -> Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(start = (block.indent.coerceAtMost(3) * 14).dp),
                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        Text(block.marker, fontSize = fontSize, fontWeight = FontWeight.SemiBold, color = MaterialTheme.colorScheme.primary)
                        Text(parseInlineMarkdown(block.text), fontSize = fontSize, lineHeight = lineHeight, modifier = Modifier.weight(1f))
                    }
                    is RichBlock.Quote -> Row(modifier = Modifier.fillMaxWidth()) {
                        Box(
                            modifier = Modifier
                                .width(3.dp)
                                .height(22.dp)
                                .background(MaterialTheme.colorScheme.primary.copy(alpha = 0.6f), RoundedCornerShape(2.dp))
                        )
                        Spacer(Modifier.width(10.dp))
                        Text(
                            parseInlineMarkdown(block.text),
                            fontSize = (fontSize.value - 1).sp,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            lineHeight = lineHeight
                        )
                    }
                    RichBlock.Divider -> HorizontalDivider(modifier = Modifier.padding(vertical = 4.dp))
                    is RichBlock.Paragraph -> Text(
                        text = parseInlineMarkdown(block.text),
                        fontSize = fontSize,
                        lineHeight = lineHeight
                    )
                }
            }
        }
    }
}

@Composable
private fun MathBlockCard(latex: String, fontSize: TextUnit) {
    val mat = remember(latex) { MathFormatter.extractMatrix(latex) }
    val frac = remember(latex) { if (mat == null) MathFormatter.extractTopFraction(latex) else null }
    Surface(
        shape = RoundedCornerShape(12.dp),
        color = MaterialTheme.colorScheme.primaryContainer.copy(alpha = 0.22f),
        border = BorderStroke(1.dp, MaterialTheme.colorScheme.primary.copy(alpha = 0.24f)),
        modifier = Modifier.fillMaxWidth()
    ) {
        Box(
            contentAlignment = Alignment.Center,
            modifier = Modifier
                .fillMaxWidth()
                .horizontalScroll(rememberScrollState())
                .padding(horizontal = 16.dp, vertical = 12.dp)
        ) {
            when {
                mat != null -> Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    if (mat.prefix.isNotEmpty()) Text(mat.prefix, fontFamily = FontFamily.Serif, fontStyle = FontStyle.Italic, fontSize = fontSize)
                    Text("[", fontFamily = FontFamily.Serif, fontSize = (fontSize.value + 10).sp)
                    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        mat.rows.forEach { row ->
                            Row(horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                                row.forEach { cell -> Text(cell, fontFamily = FontFamily.Serif, fontSize = (fontSize.value - 1).sp) }
                            }
                        }
                    }
                    Text("]", fontFamily = FontFamily.Serif, fontSize = (fontSize.value + 10).sp)
                    if (mat.suffix.isNotEmpty()) Text(mat.suffix, fontFamily = FontFamily.Serif, fontStyle = FontStyle.Italic, fontSize = fontSize)
                }
                frac != null -> Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    if (frac.prefix.isNotEmpty()) Text(frac.prefix, fontFamily = FontFamily.Serif, fontStyle = FontStyle.Italic, fontSize = fontSize)
                    Column(horizontalAlignment = Alignment.CenterHorizontally, modifier = Modifier.width(IntrinsicSize.Max)) {
                        Text(frac.num, fontFamily = FontFamily.Serif, fontStyle = FontStyle.Italic, fontSize = (fontSize.value - 1).sp)
                        HorizontalDivider(
                            color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.75f),
                            thickness = 1.dp,
                            modifier = Modifier.fillMaxWidth().padding(vertical = 3.dp)
                        )
                        Text(frac.den, fontFamily = FontFamily.Serif, fontStyle = FontStyle.Italic, fontSize = (fontSize.value - 1).sp)
                    }
                    if (frac.suffix.isNotEmpty()) Text(frac.suffix, fontFamily = FontFamily.Serif, fontStyle = FontStyle.Italic, fontSize = fontSize)
                }
                else -> Text(
                    text = MathFormatter.formatLatex(latex),
                    fontFamily = FontFamily.Serif,
                    fontStyle = FontStyle.Italic,
                    fontSize = fontSize
                )
            }
        }
    }
}

/**
 * Bağlam cümlesinde kelimeyi kalın ve turuncu gösterir.
 */
fun highlightWordInContext(text: String, word: String): AnnotatedString = buildAnnotatedString {
    if (word.isBlank()) {
        append(text)
        return@buildAnnotatedString
    }
    val idx = text.indexOf(word, ignoreCase = true)
    if (idx < 0) {
        append(text)
    } else {
        append(text.substring(0, idx))
        withStyle(SpanStyle(fontWeight = FontWeight.Bold, color = Color(0xFFFF9500))) {
            append(text.substring(idx, idx + word.length))
        }
        append(text.substring(idx + word.length))
    }
}
