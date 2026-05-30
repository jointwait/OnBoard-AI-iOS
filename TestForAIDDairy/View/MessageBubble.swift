//
//  MessageBubble.swift
//  TestForAIDDairy
//
//  Created by Anatolii Kvasov on 22.05.2026.
//

import SwiftUI


private enum MessageSegment: Hashable {
    case prose(String)
    case code(String, language: String?)
}


struct MessageBubble: View {
    let message: ChatMessage

    var body: some View {
        HStack {
            if message.role == .user {
                Spacer(minLength: 40)
                bubble
                    .background(Color.accentColor.opacity(0.85))
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .contextMenu { copyButton }
            } else {
                bubble
                    .background(Color.gray.opacity(0.15))
                    .foregroundStyle(.primary)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .contextMenu { copyButton }
                Spacer(minLength: 40)
            }
        }
    }

    private var bubble: some View {
        VStack(alignment: .leading, spacing: 6) {
            if message.hasImage {
                Label("Зображення", systemImage: "photo")
                    .font(.caption)
                    .opacity(0.8)
            }
            if message.hasAudio {
                Label("Аудіо", systemImage: "waveform")
                    .font(.caption)
                    .opacity(0.8)
            }
            if message.usedWebSearch {
                Label("Веб", systemImage: "globe")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .opacity(0.8)
            }
            if message.text.isEmpty && message.role == .assistant {
                ProgressView()
                    .scaleEffect(0.7)
            } else {
                ForEach(Array(parseSegments(message.text).enumerated()), id: \.offset) { _, segment in
                    switch segment {
                    case .prose(let text):
                        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !trimmed.isEmpty {
                            Text(attributedProse(trimmed))
                                .textSelection(.enabled)
                        }
                    case .code(let code, let lang):
                        CodeBlockView(code: code, language: lang)
                    }
                }
            }
            if let stats = message.stats {
                statsFooter(stats)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    // Renders prose as AttributedString so inline code (`...`) gets a visible
    // background. Falls back to plain markdown parsing on any error.
    private func attributedProse(_ raw: String) -> AttributedString {
        let rendered = renderChemistry(raw)
        guard var attributed = try? AttributedString(
            markdown: rendered,
            options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        ) else {
            return AttributedString(rendered)
        }
        let codeBackground: Color = message.role == .user
            ? Color.white.opacity(0.25)
            : Color.gray.opacity(0.25)
        for run in attributed.runs {
            if let intent = run.inlinePresentationIntent, intent.contains(.code) {
                attributed[run.range].backgroundColor = codeBackground
            }
        }
        return attributed
    }

    // Splits the message into prose and fenced ```code``` blocks. Streams gracefully:
    // an unclosed opening fence is treated as code-until-end.
    private func parseSegments(_ text: String) -> [MessageSegment] {
        var segments: [MessageSegment] = []
        var prose = ""
        var code = ""
        var language: String? = nil
        var inCode = false

        for line in text.components(separatedBy: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("```") {
                if inCode {
                    segments.append(.code(code.trimmingCharacters(in: .newlines),
                                          language: language))
                    code = ""
                    language = nil
                    inCode = false
                } else {
                    if !prose.isEmpty {
                        segments.append(.prose(prose))
                        prose = ""
                    }
                    let lang = String(trimmed.dropFirst(3))
                        .trimmingCharacters(in: .whitespaces)
                    language = lang.isEmpty ? nil : lang
                    inCode = true
                }
            } else if inCode {
                code += line + "\n"
            } else {
                prose += line + "\n"
            }
        }
        // Unclosed block (mid-stream) — show what we have so far.
        if inCode, !code.isEmpty {
            segments.append(.code(code.trimmingCharacters(in: .newlines), language: language))
        }
        if !prose.isEmpty {
            segments.append(.prose(prose))
        }
        return segments
    }

    private var copyButton: some View {
        Button {
            UIPasteboard.general.string = message.text
        } label: {
            Label("Копіювати", systemImage: "doc.on.doc")
        }
    }

    // Converts LaTeX-style notation and common symbols to Unicode for display.
    private func renderChemistry(_ input: String) -> String {
        // --- Pass 0: convert markdown tables to plain text ---
        // Text(.init(markdown)) doesn't render `| a | b |` tables. We drop separator rows
        // ( `|---|---|` ) entirely and replace `|` between cells with ` · ` so info survives.
        let stripped = flattenMarkdownTables(input)

        // --- Pass 1: simple string replacements (longest patterns first) ---
        let replacements: [(String, String)] = [
            // Arrows (multi-char first to avoid partial matches)
            ("<=>", "⇔"), ("==>", "⇒"), ("-->", "→"), ("<--", "←"),
            // Greek lowercase
            ("\\alpha", "α"), ("\\beta", "β"), ("\\gamma", "γ"), ("\\delta", "δ"),
            ("\\epsilon", "ε"), ("\\zeta", "ζ"), ("\\eta", "η"), ("\\theta", "θ"),
            ("\\lambda", "λ"), ("\\mu", "μ"), ("\\nu", "ν"), ("\\xi", "ξ"),
            ("\\pi", "π"), ("\\rho", "ρ"), ("\\sigma", "σ"), ("\\tau", "τ"),
            ("\\phi", "φ"), ("\\chi", "χ"), ("\\psi", "ψ"), ("\\omega", "ω"),
            // Greek uppercase
            ("\\Gamma", "Γ"), ("\\Delta", "Δ"), ("\\Theta", "Θ"), ("\\Lambda", "Λ"),
            ("\\Pi", "Π"), ("\\Sigma", "Σ"), ("\\Phi", "Φ"), ("\\Psi", "Ψ"), ("\\Omega", "Ω"),
            // Math symbols
            ("\\pm", "±"), ("\\mp", "∓"), ("\\times", "×"), ("\\div", "÷"),
            ("\\approx", "≈"), ("\\neq", "≠"), ("\\leq", "≤"), ("\\geq", "≥"),
            ("\\ll", "≪"), ("\\gg", "≫"), ("\\infty", "∞"), ("\\sqrt", "√"),
            ("\\sum", "∑"), ("\\prod", "∏"), ("\\int", "∫"), ("\\partial", "∂"),
            ("\\nabla", "∇"), ("\\degree", "°"), ("\\cdot", "·"),
            // Chemistry / biology
            ("\\rightarrow", "→"), ("\\leftarrow", "←"),
            // Music — accidentals (standard LaTeX, models know these)
            ("\\flat", "♭"), ("\\natural", "♮"), ("\\sharp", "♯"),
            // Note durations — specific multi-word LaTeX commands (unambiguous)
            ("\\quarternote", "♩"), ("\\crotchet", "♩"),
            ("\\eighthnote", "♪"), ("\\quaver", "♪"),
            ("\\twonotes", "♫"), ("\\beamedeighth", "♫"),
            ("\\sixteenthnote", "♬"), ("\\semiquaver", "♬"),
            ("\\wholenote", "○"), ("\\semibreve", "○"),
            // LaTeX spacing commands that appear as garbage in model output
            ("\\!", ""), ("\\,", ""), ("\\;", " "), ("\\:", " "), ("\\ ", " "),
        ]
        var text = stripped
        for (from, to) in replacements {
            text = text.replacingOccurrences(of: from, with: to)
        }

        // --- Pass 1b: inject Unicode symbols next to standard music notation terms ---
        // Model writes "(Quarter note)", "(G-clef)" etc. as English labels — we prepend the symbol.
        // Case-insensitive; reads from original stored text so no double-injection on re-renders.
        let musicInjections: [(String, String)] = [
            // Clefs
            ("G-clef",           "𝄞"), ("Treble clef",       "𝄞"),
            ("F-clef",           "𝄢"), ("Bass clef",         "𝄢"),
            ("C-clef",           "𝄡"),
            // Note durations (longest first to avoid partial matches)
            ("Sixteenth note",   "♬"), ("Semiquaver",        "♬"),
            ("Eighth note",      "♪"), ("Quaver",            "♪"),
            ("Beamed eighth",    "♫"),
            ("Quarter note",     "♩"), ("Crotchet",          "♩"),
            ("Whole note",       "○"), ("Semibreve",         "○"),
            // Accidentals (as English labels alongside LaTeX)
            ("sharp sign",       "♯"), ("flat sign",         "♭"), ("natural sign", "♮"),
        ]
        for (term, symbol) in musicInjections {
            // Only inject if symbol not immediately preceding the term already
            let combined = "\(symbol) \(term)"
            if !text.localizedCaseInsensitiveContains(combined) {
                text = text.replacingOccurrences(of: term, with: combined, options: .caseInsensitive)
            }
        }

        // --- Pass 1c: unwrap \text{X}, \mathrm{X}, \mathit{X} → X (brace-aware) ---
        // Models often wrap formulas in \text{...} so subscripts behave; we just take the content.
        // Done before fractions so nested \text inside \frac{...}{...} doesn't confuse the parser.
        for cmd in ["\\text", "\\mathrm", "\\mathit", "\\mathbf"] {
            text = unwrapLatexWrapper(text, command: cmd)
        }

        // --- Pass 1d: LaTeX fractions ---
        // Known Unicode fraction characters first
        let unicodeFractions: [(String, String)] = [
            ("\\frac{1}{2}", "½"), ("\\frac{1}{3}", "⅓"), ("\\frac{2}{3}", "⅔"),
            ("\\frac{1}{4}", "¼"), ("\\frac{3}{4}", "¾"),
            ("\\frac{1}{5}", "⅕"), ("\\frac{2}{5}", "⅖"), ("\\frac{3}{5}", "⅗"), ("\\frac{4}{5}", "⅘"),
            ("\\frac{1}{6}", "⅙"), ("\\frac{5}{6}", "⅚"),
            ("\\frac{1}{8}", "⅛"), ("\\frac{3}{8}", "⅜"), ("\\frac{5}{8}", "⅝"), ("\\frac{7}{8}", "⅞"),
        ]
        for (from, to) in unicodeFractions {
            text = text.replacingOccurrences(of: from, with: to)
        }
        // Generic \frac{X}{Y} → X⁄Y (fraction slash U+2044)
        text = convertGenericFractions(text)

        // --- Pass 2: character-by-character sub/superscript conversion ---
        // Includes BMP Unicode subscript letters used in chemistry/physics (e.g. Hₐ, kₓ).
        // Letters without BMP subscript forms (b, c, d, f, g, q, w, y, z) are not converted.
        let subscriptMap: [Character: Character] = [
            "0": "₀", "1": "₁", "2": "₂", "3": "₃", "4": "₄",
            "5": "₅", "6": "₆", "7": "₇", "8": "₈", "9": "₉",
            "a": "ₐ", "e": "ₑ", "h": "ₕ", "i": "ᵢ", "j": "ⱼ",
            "k": "ₖ", "l": "ₗ", "m": "ₘ", "n": "ₙ", "o": "ₒ",
            "p": "ₚ", "r": "ᵣ", "s": "ₛ", "t": "ₜ", "u": "ᵤ",
            "v": "ᵥ", "x": "ₓ",
            "+": "₊", "-": "₋"
        ]
        let superscriptMap: [Character: Character] = [
            "0": "⁰", "1": "¹", "2": "²", "3": "³", "4": "⁴",
            "5": "⁵", "6": "⁶", "7": "⁷", "8": "⁸", "9": "⁹",
            "+": "⁺", "-": "⁻", "n": "ⁿ"
        ]

        var result = ""
        var i = text.startIndex

        while i < text.endIndex {
            let c = text[i]
            let next = text.index(after: i)

            if c == "_", next < text.endIndex, subscriptMap[text[next]] != nil {
                i = next
                while i < text.endIndex, let mapped = subscriptMap[text[i]] {
                    result.append(mapped)
                    i = text.index(after: i)
                }
            } else if c == "^", next < text.endIndex {
                if text[next] == "{" {
                    // ^{2+} style
                    let afterBrace = text.index(after: next)
                    var j = afterBrace
                    var converted = ""
                    var valid = true
                    while j < text.endIndex, text[j] != "}" {
                        if let mapped = superscriptMap[text[j]] {
                            converted.append(mapped)
                        } else { valid = false; break }
                        j = text.index(after: j)
                    }
                    if valid, j < text.endIndex {
                        result.append(contentsOf: converted)
                        i = text.index(after: j)
                    } else {
                        result.append(c); i = next
                    }
                } else if superscriptMap[text[next]] != nil {
                    i = next
                    while i < text.endIndex, let mapped = superscriptMap[text[i]] {
                        result.append(mapped)
                        i = text.index(after: i)
                    }
                } else {
                    result.append(c); i = next
                }
            } else {
                result.append(c)
                i = text.index(after: i)
            }
        }
        // Pass 3: remove remaining unknown LaTeX commands and bare { }
        result = result.replacingOccurrences(of: #"\\[a-zA-Z]+"#, with: "", options: .regularExpression)
        result = result.replacingOccurrences(of: "{", with: "")
        result = result.replacingOccurrences(of: "}", with: "")
        return result
    }

    // Converts remaining \frac{X}{Y} patterns to X⁄Y (typographic fraction slash).
    // Brace-aware: handles nested {} inside numerator/denominator.
    private func convertGenericFractions(_ input: String) -> String {
        var result = ""
        var i = input.startIndex
        let prefix = "\\frac{"
        while i < input.endIndex {
            guard input[i...].hasPrefix(prefix) else {
                result.append(input[i])
                i = input.index(after: i)
                continue
            }
            let numStart = input.index(i, offsetBy: prefix.count)
            guard let numEnd = matchingBrace(in: input, from: numStart) else {
                result.append(input[i]); i = input.index(after: i); continue
            }
            let afterNum = input.index(after: numEnd)
            guard afterNum < input.endIndex, input[afterNum] == "{" else {
                result.append(input[i]); i = input.index(after: i); continue
            }
            let denStart = input.index(after: afterNum)
            guard let denEnd = matchingBrace(in: input, from: denStart) else {
                result.append(input[i]); i = input.index(after: i); continue
            }
            let num = String(input[numStart..<numEnd])
            let den = String(input[denStart..<denEnd])
            result += "\(num)⁄\(den)"
            i = input.index(after: denEnd)
        }
        return result
    }

    // Unwraps `\cmd{X}` to `X` with brace-aware matching (handles nested {}).
    private func unwrapLatexWrapper(_ input: String, command: String) -> String {
        let prefix = command + "{"
        var result = ""
        var i = input.startIndex
        while i < input.endIndex {
            guard input[i...].hasPrefix(prefix) else {
                result.append(input[i])
                i = input.index(after: i)
                continue
            }
            let contentStart = input.index(i, offsetBy: prefix.count)
            guard let contentEnd = matchingBrace(in: input, from: contentStart) else {
                result.append(input[i]); i = input.index(after: i); continue
            }
            result += input[contentStart..<contentEnd]
            i = input.index(after: contentEnd)
        }
        return result
    }

    // Converts markdown tables to plain text. Drops separator rows (|---|---|); on data rows
    // strips leading/trailing `|` and joins cells with ` · `.
    private func flattenMarkdownTables(_ input: String) -> String {
        let separatorPattern = #"^\s*\|?[\s\-:|]+\|[\s\-:|]*$"#
        let lines = input.components(separatedBy: "\n")
        var output: [String] = []
        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            // Drop separator rows like `|---|---|` or `| :--- | ---: |`
            if trimmed.contains("|"),
               trimmed.range(of: separatorPattern, options: .regularExpression) != nil,
               trimmed.contains("-") {
                continue
            }
            // Data row: starts and ends with `|` (with possible whitespace).
            if trimmed.hasPrefix("|"), trimmed.hasSuffix("|"), trimmed.count > 2 {
                let inner = trimmed.dropFirst().dropLast()
                let cells = inner.split(separator: "|", omittingEmptySubsequences: false)
                    .map { $0.trimmingCharacters(in: .whitespaces) }
                output.append(cells.joined(separator: " · "))
            } else {
                output.append(line)
            }
        }
        return output.joined(separator: "\n")
    }

    // Returns the index of the `}` that matches the implicit opening `{` just before `start`.
    // Counts nested braces. Returns nil if unmatched.
    private func matchingBrace(in text: String, from start: String.Index) -> String.Index? {
        var depth = 1
        var i = start
        while i < text.endIndex {
            switch text[i] {
            case "{": depth += 1
            case "}":
                depth -= 1
                if depth == 0 { return i }
            default: break
            }
            i = text.index(after: i)
        }
        return nil
    }

    private func statsFooter(_ stats: GenerationStats) -> some View {
        HStack(spacing: 8) {
            Label(String(format: "%.1f ток/с", stats.decodeTokensPerSecond), systemImage: "speedometer")
            Text("·")
            Text("\(stats.decodeTokenCount) ток")
            Text("·")
            Label(formattedDuration(stats.totalTimeSec), systemImage: "clock")
        }
        .font(.caption2)
        .opacity(0.65)
        .padding(.top, 2)
    }

    private func formattedDuration(_ seconds: Double) -> String {
        if seconds < 60 {
            return String(format: "%.1f с", seconds)
        }
        let minutes = Int(seconds) / 60
        let remainingSeconds = Int(seconds) % 60
        return "\(minutes) хв \(remainingSeconds) с"
    }
}


// MARK: - Code block

private struct CodeBlockView: View {
    let code: String
    let language: String?

    @State private var didCopy = false
    @Environment(\.colorScheme) private var colorScheme

    private var backgroundColor: Color {
        colorScheme == .dark
            ? Color(white: 0.12)
            : Color(white: 0.94)
    }

    private var headerColor: Color {
        colorScheme == .dark
            ? Color(white: 0.18)
            : Color(white: 0.87)
    }

    private var textColor: Color {
        colorScheme == .dark ? .white : Color(white: 0.10)
    }

    private var buttonBackground: Color {
        colorScheme == .dark
            ? Color.white.opacity(0.15)
            : Color.black.opacity(0.10)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                if let language, !language.isEmpty {
                    Text(language)
                        .font(.caption2.monospaced())
                        .foregroundStyle(textColor.opacity(0.7))
                }
                Spacer()
                Button {
                    UIPasteboard.general.string = code
                    didCopy = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { didCopy = false }
                } label: {
                    Label(didCopy ? "Скопійовано" : "Копіювати",
                          systemImage: didCopy ? "checkmark" : "doc.on.doc")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(textColor)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(buttonBackground)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(headerColor)

            ScrollView(.horizontal, showsIndicators: true) {
                Text(code)
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(textColor)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(10)
            }
        }
        .background(backgroundColor)
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}




