import SwiftUI

// MARK: - LaTeX → Şık Matematik Tipografisi (O(N), Regex'siz, Hızlı)

enum MathFormatter {
    private static let symbolMap: [String: String] = [
        // Büyük Yunan harfleri
        "Alpha": "Α", "Beta": "Β", "Gamma": "Γ", "Delta": "Δ",
        "Epsilon": "Ε", "Zeta": "Ζ", "Eta": "Η", "Theta": "Θ",
        "Iota": "Ι", "Kappa": "Κ", "Lambda": "Λ", "Mu": "Μ",
        "Nu": "Ν", "Xi": "Ξ", "Pi": "Π", "Rho": "Ρ",
        "Sigma": "Σ", "Tau": "Τ", "Upsilon": "Υ", "Phi": "Φ",
        "Chi": "Χ", "Psi": "Ψ", "Omega": "Ω",
        // Küçük Yunan harfleri
        "varepsilon": "ε", "varphi": "φ", "vartheta": "ϑ", "varrho": "ϱ", "varpi": "ϖ",
        "alpha": "α", "beta": "β", "gamma": "γ", "delta": "δ",
        "epsilon": "ε", "zeta": "ζ", "eta": "η", "theta": "θ",
        "iota": "ι", "kappa": "κ", "lambda": "λ", "mu": "μ",
        "nu": "ν", "xi": "ξ", "pi": "π", "rho": "ρ",
        "sigma": "σ", "varsigma": "ς", "tau": "τ", "upsilon": "υ",
        "phi": "φ", "chi": "χ", "psi": "ψ", "omega": "ω",
        // Büyük operatörler & kalkülüs
        "sum": "∑", "prod": "∏", "coprod": "∐", "int": "∫",
        "iint": "∬", "iiint": "∭", "oint": "∮",
        "partial": "∂", "nabla": "∇", "infty": "∞",
        // İlişkiler ve mantık
        "approx": "≈", "simeq": "≃", "cong": "≅", "equiv": "≡",
        "neq": "≠", "ne": "≠", "leq": "≤", "le": "≤",
        "geq": "≥", "ge": "≥", "ll": "≪", "gg": "≫",
        "sim": "∼", "propto": "∝", "perp": "⊥", "parallel": "∥",
        "notin": "∉", "in": "∈", "ni": "∋",
        "subseteq": "⊆", "supseteq": "⊇", "subset": "⊂", "supset": "⊃",
        "cup": "∪", "cap": "∩", "emptyset": "∅", "varnothing": "∅",
        "forall": "∀", "exists": "∃", "neg": "¬", "lnot": "¬",
        "land": "∧", "wedge": "∧", "lor": "∨", "vee": "∨",
        // Oklar
        "Longleftrightarrow": "⟺", "Leftrightarrow": "⇔", "iff": "⇔",
        "Longrightarrow": "⟹", "Rightarrow": "⇒", "implies": "⇒",
        "Longleftarrow": "⟸", "Leftarrow": "⇐",
        "leftrightarrow": "↔", "longrightarrow": "⟶", "rightarrow": "→", "to": "→",
        "longleftarrow": "⟵", "leftarrow": "←", "gets": "←",
        "mapsto": "↦", "uparrow": "↑", "downarrow": "↓",
        // Aritmetik & vektör
        "times": "×", "cdot": "·", "div": "÷", "pm": "±", "mp": "∓",
        "oplus": "⊕", "otimes": "⊗", "odot": "⊙", "circ": "∘", "bullet": "•",
        "star": "⋆", "ast": "∗", "dagger": "†", "top": "ᵀ", "prime": "′",
        "cdots": "⋯", "ldots": "…", "dots": "…", "vdots": "⋮", "ddots": "⋱",
        // Sınırlar / parantezler
        "lfloor": "⌊", "rfloor": "⌋", "lceil": "⌈", "rceil": "⌉",
        "langle": "⟨", "rangle": "⟩", "lvert": "|", "rvert": "|",
        "lVert": "‖", "rVert": "‖",
        // Fonksiyon adları
        "argmax": "argmax", "argmin": "argmin", "softmax": "softmax",
        "sigmoid": "sigmoid", "tanh": "tanh", "sinh": "sinh", "cosh": "cosh",
        "exp": "exp", "log": "log", "ln": "ln", "lg": "lg",
        "sin": "sin", "cos": "cos", "tan": "tan", "cot": "cot",
        "max": "max", "min": "min", "sup": "sup", "inf": "inf",
        "lim": "lim", "arg": "arg", "det": "det", "dim": "dim",
        "Pr": "Pr", "deg": "deg", "mod": "mod", "pmod": "mod",
        // Boşluklar ve görünmez yerleşim komutları
        "qquad": "  ", "quad": "  ",
        "displaystyle": "", "textstyle": "", "scriptstyle": "", "limits": "", "nolimits": "",
        "left": "", "right": "", "Bigg": "", "bigg": "", "Big": "", "big": "",
    ]

    private static let singleCharEscapes: [Character: String] = [
        "|": "‖", "{": "{", "}": "}", "_": "_", "%": "%", "&": "&", "#": "#",
        ";": " ", ":": " ", ",": " ", "!": "", " ": " ",
    ]

    private static let superMap: [Character: Character] = [
        "0": "⁰", "1": "¹", "2": "²", "3": "³", "4": "⁴", "5": "⁵", "6": "⁶", "7": "⁷", "8": "⁸", "9": "⁹",
        "+": "⁺", "-": "⁻", "=": "⁼", "(": "⁽", ")": "⁾",
        "a": "ᵃ", "b": "ᵇ", "c": "ᶜ", "d": "ᵈ", "e": "ᵉ", "f": "ᶠ", "g": "ᵍ", "h": "ʰ", "i": "ⁱ",
        "j": "ʲ", "k": "ᵏ", "l": "ˡ", "m": "ᵐ", "n": "ⁿ", "o": "ᵒ", "p": "ᵖ", "r": "ʳ", "s": "ˢ",
        "t": "ᵗ", "u": "ᵘ", "v": "ᵛ", "w": "ʷ", "x": "ˣ", "y": "ʸ", "z": "ᶻ",
        "A": "ᴬ", "B": "ᴮ", "D": "ᴰ", "E": "ᴱ", "G": "ᴳ", "H": "ᴴ", "I": "ᴵ", "J": "ᴶ", "K": "ᴷ",
        "L": "ᴸ", "M": "ᴹ", "N": "ᴺ", "O": "ᴼ", "P": "ᴾ", "R": "ᴿ", "T": "ᵀ", "U": "ᵁ", "V": "ⱽ", "W": "ᵂ",
        "*": "⁎", "'": "′", "⊤": "ᵀ", "ᵀ": "ᵀ", "′": "′",
    ]

    private static let subMap: [Character: Character] = [
        "0": "₀", "1": "₁", "2": "₂", "3": "₃", "4": "₄", "5": "₅", "6": "₆", "7": "₇", "8": "₈", "9": "₉",
        "+": "₊", "-": "₋", "=": "₌", "(": "₍", ")": "₎",
        "a": "ₐ", "e": "ₑ", "h": "ₕ", "i": "ᵢ", "j": "ⱼ", "k": "ₖ", "l": "ₗ", "m": "ₘ", "n": "ₙ",
        "o": "ₒ", "p": "ₚ", "r": "ᵣ", "s": "ₛ", "t": "ₜ", "u": "ᵤ", "v": "ᵥ", "x": "ₓ",
    ]

    private static let bbMap: [Character: String] = [
        "R": "ℝ", "N": "ℕ", "Z": "ℤ", "Q": "ℚ", "C": "ℂ", "E": "𝔼", "P": "ℙ", "I": "𝕀", "1": "𝟙",
    ]

    private static let calMap: [Character: String] = [
        "O": "𝒪", "L": "ℒ", "N": "𝒩", "F": "ℱ", "D": "𝒟", "H": "ℋ", "X": "𝒳", "Y": "𝒴", "S": "𝒮", "P": "𝒫", "T": "𝒯",
    ]

    private static func readBraced(_ s: String, from start: String.Index) -> (content: String, next: String.Index)? {
        var i = start
        while i < s.endIndex && s[i] == " " { i = s.index(after: i) }
        guard i < s.endIndex, s[i] == "{" else { return nil }
        var depth = 0
        let contentStart = s.index(after: i)
        var cur = i
        while cur < s.endIndex {
            let ch = s[cur]
            if ch == "\\" {
                cur = s.index(after: cur)
                if cur < s.endIndex { cur = s.index(after: cur) }
                continue
            }
            if ch == "{" { depth += 1 }
            else if ch == "}" {
                depth -= 1
                if depth == 0 { return (String(s[contentStart..<cur]), s.index(after: cur)) }
            }
            cur = s.index(after: cur)
        }
        return nil
    }

    private static func isSimpleTerm(_ s: String) -> Bool {
        let t = s.trimmingCharacters(in: .whitespaces)
        return t.count <= 3 || (!t.contains(" ") && !t.contains("+") && !t.contains("-") && !t.contains("/"))
    }

    private static func toSuperscript(_ s: String) -> String {
        let t = s.trimmingCharacters(in: .whitespaces)
        var res = ""
        for ch in t {
            if let m = superMap[ch] { res.append(m) }
            else { return t.count == 1 ? "^\(t)" : "^(\(t))" }
        }
        return res
    }

    private static func toSubscript(_ s: String) -> String {
        let t = s.trimmingCharacters(in: .whitespaces)
        var res = ""
        for ch in t {
            if let m = subMap[ch] { res.append(m) }
            else { return t.count == 1 ? "_\(t)" : "_(\(t))" }
        }
        return res
    }

    private static func applyScripts(_ s: String) -> String {
        var out = ""
        out.reserveCapacity(s.count)
        var i = s.startIndex
        while i < s.endIndex {
            let ch = s[i]
            if ch == "^" || ch == "_" {
                let next = s.index(after: i)
                if let arg = readBraced(s, from: next) {
                    let inner = applyScripts(arg.content)
                    out.append(ch == "^" ? toSuperscript(inner) : toSubscript(inner))
                    i = arg.next
                    continue
                } else if next < s.endIndex && !s[next].isWhitespace && s[next] != "}" {
                    let token = String(s[next])
                    out.append(ch == "^" ? toSuperscript(token) : toSubscript(token))
                    i = s.index(after: next)
                    continue
                }
            }
            out.append(ch)
            i = s.index(after: i)
        }
        return out
    }

    private static func replaceMatricesInline(_ s: String) -> String {
        guard s.contains("\\begin{") else { return s }
        var out = s
        for env in ["bmatrix", "pmatrix", "Bmatrix", "vmatrix", "Vmatrix", "matrix", "smallmatrix", "cases"] {
            let begin = "\\begin{\(env)}"
            let end = "\\end{\(env)}"
            while let b = out.range(of: begin), let e = out.range(of: end, range: b.upperBound..<out.endIndex) {
                let body = String(out[b.upperBound..<e.lowerBound])
                let rows = body.components(separatedBy: "\\\\")
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
                    .map { $0.components(separatedBy: "&").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.joined(separator: ", ") }
                let formatted = env == "cases" ? "{ \(rows.joined(separator: "; ")) }" : "[\(rows.joined(separator: "; "))]"
                out.replaceSubrange(b.lowerBound..<e.upperBound, with: formatted)
            }
        }
        return out
    }

    /// Tek geçişli, regex'siz O(N) LaTeX komut çözümleyici.
    private static func expandCommands(_ s: String, full: Bool) -> String {
        guard s.contains("\\") else { return s }
        var out = ""
        out.reserveCapacity(s.count)
        var i = s.startIndex
        while i < s.endIndex {
            if s[i] == "\\" {
                let next = s.index(after: i)
                if next >= s.endIndex { break }
                if !s[next].isLetter {
                    if full, let rep = singleCharEscapes[s[next]] {
                        out.append(rep)
                    } else if s[next] == "\\" {
                        out.append(full ? " " : "\\\\")
                    } else {
                        out.append(s[i])
                        out.append(s[next])
                    }
                    i = s.index(after: next)
                    continue
                }
                var cmdEnd = next
                while cmdEnd < s.endIndex && s[cmdEnd].isLetter { cmdEnd = s.index(after: cmdEnd) }
                let cmd = String(s[next..<cmdEnd])
                switch cmd {
                case "text", "textrm", "mathrm", "operatorname", "mathsf", "mathtt", "textbf", "textit", "mathit", "mathbf", "boldsymbol", "bm", "underline", "color":
                    if let arg = readBraced(s, from: cmdEnd) {
                        out.append(expandCommands(arg.content, full: full))
                        i = arg.next
                        continue
                    }
                case "boxed":
                    if let arg = readBraced(s, from: cmdEnd) {
                        out.append("[ \(expandCommands(arg.content, full: full)) ]")
                        i = arg.next
                        continue
                    }
                case "mathbb":
                    if let arg = readBraced(s, from: cmdEnd) {
                        out.append(arg.content.map { bbMap[$0] ?? String($0) }.joined())
                        i = arg.next
                        continue
                    }
                case "mathcal":
                    if let arg = readBraced(s, from: cmdEnd) {
                        out.append(arg.content.map { calMap[$0] ?? String($0) }.joined())
                        i = arg.next
                        continue
                    }
                case "hat", "widehat":
                    if let arg = readBraced(s, from: cmdEnd) {
                        out.append("\(expandCommands(arg.content, full: full))\u{0302}")
                        i = arg.next
                        continue
                    }
                case "bar", "overline":
                    if let arg = readBraced(s, from: cmdEnd) {
                        out.append("\(expandCommands(arg.content, full: full))\u{0304}")
                        i = arg.next
                        continue
                    }
                case "tilde":
                    if let arg = readBraced(s, from: cmdEnd) {
                        out.append("\(expandCommands(arg.content, full: full))\u{0303}")
                        i = arg.next
                        continue
                    }
                case "vec":
                    if let arg = readBraced(s, from: cmdEnd) {
                        out.append("\(expandCommands(arg.content, full: full))\u{20D7}")
                        i = arg.next
                        continue
                    }
                case "dot":
                    if let arg = readBraced(s, from: cmdEnd) {
                        out.append("\(expandCommands(arg.content, full: full))\u{0307}")
                        i = arg.next
                        continue
                    }
                case "sqrt":
                    if let arg = readBraced(s, from: cmdEnd) {
                        let inner = expandCommands(arg.content, full: full)
                        out.append(isSimpleTerm(inner) ? "√\(inner)" : "√(\(inner))")
                        i = arg.next
                        continue
                    }
                case "frac", "dfrac", "tfrac":
                    if let a = readBraced(s, from: cmdEnd), let b = readBraced(s, from: a.next) {
                        let num = expandCommands(a.content, full: full)
                        let den = expandCommands(b.content, full: full)
                        let n = isSimpleTerm(num) ? num : "(\(num))"
                        let d = isSimpleTerm(den) ? den : "(\(den))"
                        out.append("\(n) / \(d)")
                        i = b.next
                        continue
                    }
                default:
                    if let rep = symbolMap[cmd], (full || cmd.count >= 2) {
                        out.append(rep)
                        i = cmdEnd
                        continue
                    }
                }
                // Bilinmeyen komut: olduğu gibi bırak
                out.append(contentsOf: s[i..<cmdEnd])
                i = cmdEnd
                continue
            }
            out.append(s[i])
            i = s.index(after: i)
        }
        return out
    }

    private static func collapseSpaces(_ s: String) -> String {
        var out = ""
        out.reserveCapacity(s.count)
        var prevSpace = false
        for ch in s {
            if ch == " " {
                if !prevSpace { out.append(" ") }
                prevSpace = true
            } else {
                out.append(ch)
                prevSpace = false
            }
        }
        return out.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func formatLatex(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("$$") && s.hasSuffix("$$") && s.count >= 4 { s = String(s.dropFirst(2).dropLast(2)) }
        else if s.hasPrefix("\\[") && s.hasSuffix("\\]") && s.count >= 4 { s = String(s.dropFirst(2).dropLast(2)) }
        else if s.hasPrefix("\\(") && s.hasSuffix("\\)") && s.count >= 4 { s = String(s.dropFirst(2).dropLast(2)) }
        else if s.hasPrefix("$") && s.hasSuffix("$") && s.count >= 2 { s = String(s.dropFirst().dropLast()) }

        s = replaceMatricesInline(s)
        s = expandCommands(s, full: true)
        s = applyScripts(s)
        s = s.replacingOccurrences(of: "{", with: "").replacingOccurrences(of: "}", with: "")
        return collapseSpaces(s)
    }

    static func cleanStrayLatex(_ text: String) -> String {
        guard text.contains("\\") else { return text }
        return expandCommands(text, full: false)
    }

    static func extractTopFraction(_ raw: String) -> (prefix: String, num: String, den: String, suffix: String)? {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("$$") && s.hasSuffix("$$") { s = String(s.dropFirst(2).dropLast(2)) }
        else if s.hasPrefix("\\[") && s.hasSuffix("\\]") { s = String(s.dropFirst(2).dropLast(2)) }
        for frac in ["\\frac", "\\dfrac", "\\tfrac"] {
            guard let r = s.range(of: frac) else { continue }
            var depth = 0
            for ch in s[..<r.lowerBound] {
                if ch == "{" { depth += 1 } else if ch == "}" { depth -= 1 }
            }
            guard depth == 0,
                  let a = readBraced(s, from: r.upperBound),
                  let b = readBraced(s, from: a.next) else { continue }
            return (formatLatex(String(s[..<r.lowerBound])), formatLatex(a.content), formatLatex(b.content), formatLatex(String(s[b.next...])))
        }
        return nil
    }

    static func extractMatrix(_ raw: String) -> (prefix: String, rows: [[String]], suffix: String)? {
        guard raw.contains("\\begin{") else { return nil }
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("$$") && s.hasSuffix("$$") { s = String(s.dropFirst(2).dropLast(2)) }
        else if s.hasPrefix("\\[") && s.hasSuffix("\\]") { s = String(s.dropFirst(2).dropLast(2)) }
        for env in ["bmatrix", "pmatrix", "matrix", "vmatrix"] {
            let begin = "\\begin{\(env)}"
            let end = "\\end{\(env)}"
            if let b = s.range(of: begin), let e = s.range(of: end, range: b.upperBound..<s.endIndex) {
                let body = String(s[b.upperBound..<e.lowerBound])
                let rows = body.components(separatedBy: "\\\\")
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
                    .map { $0.components(separatedBy: "&").map { formatLatex($0) } }
                guard !rows.isEmpty else { continue }
                return (formatLatex(String(s[..<b.lowerBound])), rows, formatLatex(String(s[e.upperBound...])))
            }
        }
        return nil
    }
}

// MARK: - Satır İçi Biçimlendirme (**kalın**, *italik*, `kod`, $formül$)

enum RichMarkdown {
    static func inline(_ raw: String, fontSize: CGFloat = 17, mathColor: Color = .primary) -> AttributedString {
        inlineCore(MathFormatter.cleanStrayLatex(raw), fontSize: fontSize, mathColor: mathColor, depth: 0)
    }

    private static func inlineCore(_ s: String, fontSize: CGFloat, mathColor: Color, depth: Int) -> AttributedString {
        var result = AttributedString()
        var plainBuf = ""
        var i = s.startIndex
        let end = s.endIndex

        func flushPlain() {
            if !plainBuf.isEmpty {
                result.append(AttributedString(plainBuf))
                plainBuf.removeAll(keepingCapacity: true)
            }
        }

        while i < end {
            // \( ... \) satır içi LaTeX
            if s[i] == "\\", s[i...].hasPrefix("\\("),
               let close = s.range(of: "\\)", range: s.index(i, offsetBy: 2)..<end) {
                flushPlain()
                let inner = String(s[s.index(i, offsetBy: 2)..<close.lowerBound])
                var m = AttributedString(MathFormatter.formatLatex(inner))
                m.font = .system(size: fontSize, design: .serif).italic()
                m.foregroundColor = mathColor
                result.append(m)
                i = close.upperBound
                continue
            }
            // $ ... $ satır içi LaTeX
            if s[i] == "$", !s[i...].hasPrefix("$$") {
                let next = s.index(after: i)
                if next < end && s[next] != " ",
                   let close = s[next..<end].firstIndex(of: "$") {
                    let inner = String(s[next..<close])
                    if !inner.isEmpty && !inner.contains("\n") && !(inner.first?.isNumber == true && inner.allSatisfy({ $0.isNumber || $0 == "." || $0 == "," })) {
                        flushPlain()
                        var m = AttributedString(MathFormatter.formatLatex(inner))
                        m.font = .system(size: fontSize, design: .serif).italic()
                        m.foregroundColor = mathColor
                        result.append(m)
                        i = s.index(after: close)
                        continue
                    }
                }
            }
            // `satır içi kod`
            if s[i] == "`", !s[i...].hasPrefix("```") {
                let next = s.index(after: i)
                if let close = s[next..<end].firstIndex(of: "`") {
                    flushPlain()
                    let inner = String(s[next..<close])
                    var c = AttributedString(" \(inner) ")
                    c.font = .system(size: max(12, fontSize - 2), design: .monospaced)
                    c.backgroundColor = Color.secondary.opacity(0.14)
                    result.append(c)
                    i = s.index(after: close)
                    continue
                }
            }
            // **kalın**
            if depth < 3, s[i] == "*", s[i...].hasPrefix("**") {
                let next = s.index(i, offsetBy: 2)
                if let close = s.range(of: "**", range: next..<end) {
                    flushPlain()
                    var b = inlineCore(String(s[next..<close.lowerBound]), fontSize: fontSize, mathColor: mathColor, depth: depth + 1)
                    b.inlinePresentationIntent = .stronglyEmphasized
                    result.append(b)
                    i = close.upperBound
                    continue
                }
            }
            // *italik*
            if depth < 3, s[i] == "*", !s[i...].hasPrefix("**") {
                let next = s.index(after: i)
                if next < end && s[next] != " ",
                   let close = s[next..<end].firstIndex(of: "*") {
                    let inner = String(s[next..<close])
                    if !inner.contains("\n") && !inner.isEmpty {
                        flushPlain()
                        var it = inlineCore(inner, fontSize: fontSize, mathColor: mathColor, depth: depth + 1)
                        it.inlinePresentationIntent = .emphasized
                        result.append(it)
                        i = s.index(after: close)
                        continue
                    }
                }
            }
            plainBuf.append(s[i])
            i = s.index(after: i)
        }
        flushPlain()
        return result
    }
}

// MARK: - Blok Markdown Ayrıştırıcı ve Önbellekli Görünüm

private enum RichBlock: Identifiable {
    case heading(id: Int, level: Int, attr: AttributedString)
    case code(id: Int, lang: String, code: String)
    case math(id: Int, latex: String)
    case table(id: Int, headers: [AttributedString], rows: [[AttributedString]])
    case bullet(id: Int, marker: String, attr: AttributedString, indent: Int)
    case quote(id: Int, attr: AttributedString)
    case divider(id: Int)
    case paragraph(id: Int, attr: AttributedString)

    var id: Int {
        switch self {
        case .heading(let id, _, _), .code(let id, _, _), .math(let id, _),
             .table(let id, _, _), .bullet(let id, _, _, _), .quote(let id, _),
             .divider(let id), .paragraph(let id, _): return id
        }
    }
}

private final class CachedBlocks: NSObject {
    let blocks: [RichBlock]
    init(_ blocks: [RichBlock]) { self.blocks = blocks }
}

private enum RichBlockCache {
    static let store: NSCache<NSString, CachedBlocks> = {
        let c = NSCache<NSString, CachedBlocks>()
        c.countLimit = 40
        return c
    }()

    static func blocks(for raw: String, fontSize: CGFloat) -> [RichBlock] {
        let key = "\(Int(fontSize))|\(raw)" as NSString
        if let hit = store.object(forKey: key) { return hit.blocks }
        let parsed = parseRichBlocks(raw, fontSize: fontSize)
        store.setObject(CachedBlocks(parsed), forKey: key)
        return parsed
    }
}

private func numberedPrefix(_ s: String) -> (marker: String, rest: String)? {
    var i = s.startIndex
    var digits = 0
    while i < s.endIndex && s[i].isNumber { digits += 1; i = s.index(after: i) }
    guard digits > 0 && digits <= 3, i < s.endIndex, (s[i] == "." || s[i] == ")") else { return nil }
    let afterPunct = s.index(after: i)
    guard afterPunct < s.endIndex, s[afterPunct] == " " else { return nil }
    let marker = String(s[..<afterPunct])
    let rest = String(s[s.index(after: afterPunct)...]).trimmingCharacters(in: .whitespaces)
    return (marker, rest)
}

private func parseRichBlocks(_ raw: String, fontSize: CGFloat) -> [RichBlock] {
    let lines = raw.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
    var blocks: [RichBlock] = []
    var idx = 0
    var nextId = 0
    func id() -> Int { defer { nextId += 1 }; return nextId }

    while idx < lines.count {
        let line = lines[idx]
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty { idx += 1; continue }

        if trimmed.hasPrefix("```") {
            let lang = String(trimmed.dropFirst(3)).trimmingCharacters(in: .whitespaces)
            idx += 1
            var buf: [String] = []
            while idx < lines.count && !lines[idx].trimmingCharacters(in: .whitespaces).hasPrefix("```") {
                buf.append(lines[idx]); idx += 1
            }
            if idx < lines.count { idx += 1 }
            blocks.append(.code(id: id(), lang: lang, code: buf.joined(separator: "\n")))
            continue
        }

        if trimmed.hasPrefix("$$") || trimmed.hasPrefix("\\[") {
            let closeTok = trimmed.hasPrefix("$$") ? "$$" : "\\]"
            if trimmed.count > 4 && trimmed.hasSuffix(closeTok) {
                blocks.append(.math(id: id(), latex: String(trimmed.dropFirst(2).dropLast(2))))
                idx += 1
                continue
            }
            var buf: [String] = []
            let firstRest = String(trimmed.dropFirst(2)).trimmingCharacters(in: .whitespaces)
            if !firstRest.isEmpty { buf.append(firstRest) }
            idx += 1
            while idx < lines.count {
                let l = lines[idx].trimmingCharacters(in: .whitespaces)
                if l.hasSuffix(closeTok) {
                    let before = String(l.dropLast(2)).trimmingCharacters(in: .whitespaces)
                    if !before.isEmpty { buf.append(before) }
                    idx += 1
                    break
                }
                buf.append(lines[idx]); idx += 1
            }
            blocks.append(.math(id: id(), latex: buf.joined(separator: "\n")))
            continue
        }

        if trimmed == "---" || trimmed == "***" || trimmed == "___" {
            blocks.append(.divider(id: id())); idx += 1; continue
        }

        if trimmed.hasPrefix("#") {
            let hashes = trimmed.prefix { $0 == "#" }.count
            if hashes <= 4, trimmed.count > hashes, trimmed[trimmed.index(trimmed.startIndex, offsetBy: hashes)] == " " {
                let title = String(trimmed.dropFirst(hashes + 1)).trimmingCharacters(in: .whitespaces)
                let hSize = hashes <= 2 ? fontSize + 2 : fontSize + 1
                blocks.append(.heading(id: id(), level: hashes, attr: RichMarkdown.inline(title, fontSize: hSize)))
                idx += 1; continue
            }
        }

        if trimmed.hasPrefix("|"), idx + 1 < lines.count {
            let sep = lines[idx + 1].trimmingCharacters(in: .whitespaces)
            if sep.hasPrefix("|") && sep.contains("-") {
                func splitRow(_ r: String) -> [AttributedString] {
                    var t = r.trimmingCharacters(in: .whitespaces)
                    if t.hasPrefix("|") { t.removeFirst() }
                    if t.hasSuffix("|") { t.removeLast() }
                    return t.components(separatedBy: "|").map { RichMarkdown.inline($0.trimmingCharacters(in: .whitespaces), fontSize: max(12, fontSize - 2)) }
                }
                let headers = splitRow(trimmed)
                idx += 2
                var rows: [[AttributedString]] = []
                while idx < lines.count {
                    let rl = lines[idx].trimmingCharacters(in: .whitespaces)
                    if !rl.hasPrefix("|") { break }
                    rows.append(splitRow(rl)); idx += 1
                }
                blocks.append(.table(id: id(), headers: headers, rows: rows))
                continue
            }
        }

        if trimmed.hasPrefix(">") {
            var qLines: [String] = []
            while idx < lines.count && lines[idx].trimmingCharacters(in: .whitespaces).hasPrefix(">") {
                var l = lines[idx].trimmingCharacters(in: .whitespaces)
                l.removeFirst()
                qLines.append(l.trimmingCharacters(in: .whitespaces)); idx += 1
            }
            blocks.append(.quote(id: id(), attr: RichMarkdown.inline(qLines.joined(separator: "\n"), fontSize: fontSize - 1)))
            continue
        }

        let indent = line.prefix { $0 == " " }.count / 2
        if trimmed.hasPrefix("• ") || trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") {
            blocks.append(.bullet(id: id(), marker: "•", attr: RichMarkdown.inline(String(trimmed.dropFirst(2)), fontSize: fontSize), indent: indent))
            idx += 1; continue
        }
        if let nm = numberedPrefix(trimmed) {
            blocks.append(.bullet(id: id(), marker: nm.marker, attr: RichMarkdown.inline(nm.rest, fontSize: fontSize), indent: indent))
            idx += 1; continue
        }

        var pLines = [trimmed]
        idx += 1
        while idx < lines.count {
            let nxt = lines[idx].trimmingCharacters(in: .whitespaces)
            if nxt.isEmpty || nxt.hasPrefix("```") || nxt.hasPrefix("$$") || nxt.hasPrefix("\\[")
                || nxt.hasPrefix("#") || nxt.hasPrefix(">") || nxt.hasPrefix("• ") || nxt.hasPrefix("- ")
                || nxt.hasPrefix("* ") || nxt.hasPrefix("|") || nxt == "---" || numberedPrefix(nxt) != nil {
                break
            }
            pLines.append(nxt); idx += 1
        }
        blocks.append(.paragraph(id: id(), attr: RichMarkdown.inline(pLines.joined(separator: "\n"), fontSize: fontSize)))
    }
    return blocks
}

/// Şık Markdown + Matematik + Kod + Tablo görünümü (hızlı önbellekli, akıcı yeniden boyutlandırma).
struct RichMarkdownView: View {
    let text: String
    var fontSize: CGFloat = 17
    @State private var copiedId: Int?

    var body: some View {
        let blocks = RichBlockCache.blocks(for: text, fontSize: fontSize)
        VStack(alignment: .leading, spacing: 10) {
            ForEach(blocks) { block in
                switch block {
                case .heading(_, let level, let attr):
                    Text(attr)
                        .font(.system(size: level <= 2 ? fontSize + 2 : fontSize + 1, weight: .bold))
                        .textSelection(.enabled)
                        .padding(.top, 4)

                case .code(let id, let lang, let code):
                    VStack(alignment: .leading, spacing: 0) {
                        HStack {
                            Text(lang.isEmpty ? "KOD" : lang.uppercased())
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Button {
                                UIPasteboard.general.string = code
                                copiedId = id
                            } label: {
                                Label(copiedId == id ? "Kopyalandı" : "Kopyala", systemImage: copiedId == id ? "checkmark" : "doc.on.doc")
                                    .font(.caption2.weight(.medium))
                            }
                            .buttonStyle(.borderless)
                        }
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(Color.secondary.opacity(0.10))
                        ScrollView(.horizontal, showsIndicators: false) {
                            Text(code)
                                .font(.system(size: max(12, fontSize - 3), design: .monospaced))
                                .textSelection(.enabled)
                                .padding(12)
                        }
                    }
                    .background(Color.secondary.opacity(0.07), in: RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.secondary.opacity(0.18), lineWidth: 1))

                case .math(_, let latex):
                    MathBlockCard(latex: latex, fontSize: fontSize + 2)

                case .table(_, let headers, let rows):
                    ScrollView(.horizontal, showsIndicators: false) {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(alignment: .top, spacing: 14) {
                                ForEach(Array(headers.enumerated()), id: \.offset) { _, h in
                                    Text(h)
                                        .font(.system(size: max(12, fontSize - 2), weight: .semibold))
                                        .frame(minWidth: 72, alignment: .leading)
                                }
                            }
                            Rectangle().fill(Color.secondary.opacity(0.25)).frame(height: 1)
                            ForEach(Array(rows.enumerated()), id: \.offset) { _, r in
                                HStack(alignment: .top, spacing: 14) {
                                    ForEach(0..<headers.count, id: \.self) { c in
                                        Text(c < r.count ? r[c] : AttributedString(""))
                                            .font(.system(size: max(12, fontSize - 2)))
                                            .frame(minWidth: 72, alignment: .leading)
                                    }
                                }
                            }
                        }
                        .padding(12)
                    }
                    .background(Color.secondary.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.secondary.opacity(0.16), lineWidth: 1))

                case .bullet(_, let marker, let attr, let indent):
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(marker)
                            .font(.system(size: fontSize, weight: .semibold))
                            .foregroundStyle(Color.accentColor)
                        Text(attr)
                            .font(.system(size: fontSize))
                            .lineSpacing(5)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.leading, CGFloat(min(indent, 3)) * 14)

                case .quote(_, let attr):
                    HStack(spacing: 10) {
                        RoundedRectangle(cornerRadius: 2)
                            .fill(Color.accentColor.opacity(0.6))
                            .frame(width: 3)
                        Text(attr)
                            .font(.system(size: fontSize - 1))
                            .foregroundStyle(.secondary)
                            .lineSpacing(4)
                            .textSelection(.enabled)
                    }
                    .padding(.vertical, 2)

                case .divider:
                    Divider().padding(.vertical, 4)

                case .paragraph(_, let attr):
                    Text(attr)
                        .font(.system(size: fontSize))
                        .lineSpacing(5)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Blok matematik formül kartı: gerçek kesir çizgisi, 2B matris veya ortalanmış serif formül.
private struct MathBlockCard: View {
    let latex: String
    var fontSize: CGFloat = 19

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            Group {
                if let mat = MathFormatter.extractMatrix(latex) {
                    HStack(alignment: .center, spacing: 8) {
                        if !mat.prefix.isEmpty {
                            Text(mat.prefix).font(.system(size: fontSize, design: .serif).italic())
                        }
                        HStack(spacing: 6) {
                            Text("[").font(.system(size: fontSize + 10, weight: .ultraLight, design: .serif))
                            VStack(alignment: .center, spacing: 4) {
                                ForEach(Array(mat.rows.enumerated()), id: \.offset) { _, row in
                                    HStack(spacing: 14) {
                                        ForEach(Array(row.enumerated()), id: \.offset) { _, cell in
                                            Text(cell)
                                                .font(.system(size: fontSize - 1, design: .serif))
                                                .frame(minWidth: 28)
                                        }
                                    }
                                }
                            }
                            Text("]").font(.system(size: fontSize + 10, weight: .ultraLight, design: .serif))
                        }
                        if !mat.suffix.isEmpty {
                            Text(mat.suffix).font(.system(size: fontSize, design: .serif).italic())
                        }
                    }
                } else if let frac = MathFormatter.extractTopFraction(latex) {
                    let barWidth = min(280, max(48, CGFloat(max(frac.num.count, frac.den.count)) * 10.5))
                    HStack(alignment: .center, spacing: 8) {
                        if !frac.prefix.isEmpty {
                            Text(frac.prefix).font(.system(size: fontSize, design: .serif).italic())
                        }
                        VStack(spacing: 3) {
                            Text(frac.num)
                                .font(.system(size: fontSize - 1, design: .serif).italic())
                                .textSelection(.enabled)
                            Rectangle()
                                .fill(Color.primary.opacity(0.75))
                                .frame(width: barWidth, height: 1)
                            Text(frac.den)
                                .font(.system(size: fontSize - 1, design: .serif).italic())
                                .textSelection(.enabled)
                        }
                        if !frac.suffix.isEmpty {
                            Text(frac.suffix).font(.system(size: fontSize, design: .serif).italic())
                        }
                    }
                } else {
                    Text(MathFormatter.formatLatex(latex))
                        .font(.system(size: fontSize, design: .serif).italic())
                        .textSelection(.enabled)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .frame(maxWidth: .infinity)
        .background(Color.accentColor.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.accentColor.opacity(0.18), lineWidth: 1))
    }
}
