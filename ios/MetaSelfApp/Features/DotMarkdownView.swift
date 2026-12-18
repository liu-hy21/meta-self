import SwiftUI
import UIKit

/// Native SwiftUI Markdown renderer for Dots responses:
/// Supports GFM tables, fenced code blocks (with copy), headings, lists, task lists,
/// blockquotes, horizontal rules, inline formatting, and LaTeX math ($...$, $$...$$, \(...\), \[...\]).
struct DotMarkdownView: View {
    let markdown: String

    private var blocks: [MDBlock] {
        MDParser.parse(markdown)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                render(block)
            }
        }
        .textSelection(.enabled)
    }

    @ViewBuilder
    private func render(_ block: MDBlock) -> some View {
        switch block {
        case let .heading(level, text):
            inlineText(text)
                .font(headingFont(level))
                .foregroundStyle(MetaSelfStyle.ink)
                .padding(.top, level <= 2 ? 4 : 2)

        case let .paragraph(text):
            inlineText(text)
                .font(.body)
                .foregroundStyle(MetaSelfStyle.ink)
                .fixedSize(horizontal: false, vertical: true)

        case let .codeBlock(language, code):
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text(language.isEmpty ? "code" : language)
                        .font(.caption2.weight(.semibold).monospaced())
                        .foregroundStyle(MetaSelfStyle.secondary)
                    Spacer()
                    Button {
                        UIPasteboard.general.string = code
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    } label: {
                        Image(systemName: "doc.on.doc")
                            .font(.caption2)
                            .foregroundStyle(MetaSelfStyle.secondary)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                Divider()
                ScrollView(.horizontal, showsIndicators: false) {
                    Text(code)
                        .font(.system(.footnote, design: .monospaced))
                        .foregroundStyle(MetaSelfStyle.ink)
                        .padding(12)
                }
            }
            .background(MetaSelfStyle.surfaceRecessed, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(MetaSelfStyle.border, lineWidth: 0.75)
            )

        case let .mathBlock(latex):
            ScrollView(.horizontal, showsIndicators: false) {
                Text(LaTeXFormatter.format(latex, display: true))
                    .font(.system(.body, design: .serif))
                    .foregroundStyle(MetaSelfStyle.ink)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .frame(minWidth: 120, alignment: .center)
            }
            .frame(maxWidth: .infinity)
            .background(MetaSelfStyle.surfaceRecessed, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(MetaSelfStyle.border, lineWidth: 0.75)
            )

        case let .table(headers, alignments, rows):
            ScrollView(.horizontal, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    // Header row
                    HStack(spacing: 0) {
                        ForEach(Array(headers.enumerated()), id: \.offset) { col, cell in
                            inlineText(cell)
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(MetaSelfStyle.ink)
                                .multilineTextAlignment(textAlignment(alignments, col))
                                .frame(minWidth: 84, maxWidth: 200, alignment: frameAlignment(alignments, col))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 8)
                            if col < headers.count - 1 {
                                Rectangle().fill(MetaSelfStyle.border).frame(width: 0.75)
                            }
                        }
                    }
                    .background(MetaSelfStyle.surfaceRecessed)

                    ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                        Rectangle().fill(MetaSelfStyle.border).frame(height: 0.75)
                        HStack(spacing: 0) {
                            ForEach(0..<headers.count, id: \.self) { col in
                                let cell = col < row.count ? row[col] : ""
                                inlineText(cell)
                                    .font(.footnote)
                                    .foregroundStyle(MetaSelfStyle.ink)
                                    .multilineTextAlignment(textAlignment(alignments, col))
                                    .frame(minWidth: 84, maxWidth: 200, alignment: frameAlignment(alignments, col))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 8)
                                if col < headers.count - 1 {
                                    Rectangle().fill(MetaSelfStyle.border).frame(width: 0.75)
                                }
                            }
                        }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(MetaSelfStyle.border, lineWidth: 0.75)
                )
            }

        case let .blockquote(text):
            HStack(alignment: .top, spacing: 10) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(MetaSelfStyle.muted)
                    .frame(width: 3)
                inlineText(text)
                    .font(.subheadline)
                    .foregroundStyle(MetaSelfStyle.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, 2)

        case let .list(items):
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        switch item.marker {
                        case .bullet:
                            Text("•")
                                .font(.body.weight(.bold))
                                .foregroundStyle(MetaSelfStyle.secondary)
                        case let .number(n):
                            Text("\(n).")
                                .font(.subheadline.weight(.semibold).monospacedDigit())
                                .foregroundStyle(MetaSelfStyle.secondary)
                        case let .task(done):
                            Image(systemName: done ? "checkmark.square.fill" : "square")
                                .font(.subheadline)
                                .foregroundStyle(done ? MetaSelfStyle.mint : MetaSelfStyle.secondary)
                        }
                        inlineText(item.text)
                            .font(.body)
                            .foregroundStyle(MetaSelfStyle.ink)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }

        case .divider:
            Divider().padding(.vertical, 4)
        }
    }

    private func headingFont(_ level: Int) -> Font {
        switch level {
        case 1: .title3.weight(.bold)
        case 2: .headline.weight(.bold)
        default: .subheadline.weight(.bold)
        }
    }

    private func textAlignment(_ alignments: [MDAlignment], _ col: Int) -> TextAlignment {
        guard col < alignments.count else { return .leading }
        switch alignments[col] {
        case .center: return .center
        case .trailing: return .trailing
        case .leading: return .leading
        }
    }

    private func frameAlignment(_ alignments: [MDAlignment], _ col: Int) -> Alignment {
        guard col < alignments.count else { return .leading }
        switch alignments[col] {
        case .center: return .center
        case .trailing: return .trailing
        case .leading: return .leading
        }
    }

    private func inlineText(_ raw: String) -> Text {
        let withMath = LaTeXFormatter.replaceInlineMath(in: raw)
        if let attr = try? AttributedString(
            markdown: withMath,
            options: AttributedString.MarkdownParsingOptions(
                interpretedSyntax: .inlineOnlyPreservingWhitespace,
                failurePolicy: .returnPartiallyParsedIfPossible
            )
        ) {
            return Text(attr)
        }
        return Text(withMath)
    }
}

// MARK: - Block Markdown Parser

private enum MDAlignment { case leading, center, trailing }

private struct MDListItem {
    enum Marker { case bullet, number(Int), task(Bool) }
    let marker: Marker
    let text: String
}

private enum MDBlock {
    case heading(Int, String)
    case paragraph(String)
    case codeBlock(String, String)
    case mathBlock(String)
    case table([String], [MDAlignment], [[String]])
    case blockquote(String)
    case list([MDListItem])
    case divider
}

private enum MDParser {
    static func parse(_ source: String) -> [MDBlock] {
        let lines = source.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
        var blocks: [MDBlock] = []
        var i = 0

        while i < lines.count {
            let line = lines[i]
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            if trimmed.isEmpty {
                i += 1
                continue
            }

            // 1. Fenced code block ```
            if trimmed.hasPrefix("```") {
                let lang = String(trimmed.dropFirst(3)).trimmingCharacters(in: .whitespaces)
                var codeLines: [String] = []
                i += 1
                while i < lines.count && !lines[i].trimmingCharacters(in: .whitespaces).hasPrefix("```") {
                    codeLines.append(lines[i])
                    i += 1
                }
                if i < lines.count { i += 1 }
                blocks.append(.codeBlock(lang, codeLines.joined(separator: "\n")))
                continue
            }

            // 2. Display math $$ ... $$ or \[ ... \]
            if trimmed.hasPrefix("$$") {
                let rest = String(trimmed.dropFirst(2))
                if rest.hasSuffix("$$") && rest.count >= 2 {
                    blocks.append(.mathBlock(String(rest.dropLast(2)).trimmingCharacters(in: .whitespaces)))
                    i += 1
                    continue
                }
                var mathLines: [String] = []
                if !rest.isEmpty { mathLines.append(rest) }
                i += 1
                while i < lines.count {
                    let cur = lines[i].trimmingCharacters(in: .whitespaces)
                    if cur.hasSuffix("$$") {
                        let before = String(cur.dropLast(2))
                        if !before.isEmpty { mathLines.append(before) }
                        i += 1
                        break
                    }
                    mathLines.append(lines[i])
                    i += 1
                }
                blocks.append(.mathBlock(mathLines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)))
                continue
            }

            if trimmed.hasPrefix("\\[") {
                let rest = String(trimmed.dropFirst(2))
                if rest.hasSuffix("\\]") && rest.count >= 2 {
                    blocks.append(.mathBlock(String(rest.dropLast(2)).trimmingCharacters(in: .whitespaces)))
                    i += 1
                    continue
                }
                var mathLines: [String] = []
                if !rest.isEmpty { mathLines.append(rest) }
                i += 1
                while i < lines.count {
                    let cur = lines[i].trimmingCharacters(in: .whitespaces)
                    if cur.hasSuffix("\\]") {
                        let before = String(cur.dropLast(2))
                        if !before.isEmpty { mathLines.append(before) }
                        i += 1
                        break
                    }
                    mathLines.append(lines[i])
                    i += 1
                }
                blocks.append(.mathBlock(mathLines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)))
                continue
            }

            // 3. Horizontal rule
            if isHorizontalRule(trimmed) {
                blocks.append(.divider)
                i += 1
                continue
            }

            // 4. Heading #..######
            if let (level, title) = parseHeading(trimmed) {
                blocks.append(.heading(level, title))
                i += 1
                continue
            }

            // 5. GFM Table
            if trimmed.contains("|"), i + 1 < lines.count, let alignments = parseTableSeparator(lines[i + 1]) {
                let headers = splitTableRow(trimmed)
                var rows: [[String]] = []
                i += 2
                while i < lines.count {
                    let rowTrimmed = lines[i].trimmingCharacters(in: .whitespaces)
                    guard !rowTrimmed.isEmpty, rowTrimmed.contains("|") else { break }
                    rows.append(splitTableRow(rowTrimmed))
                    i += 1
                }
                blocks.append(.table(headers, alignments, rows))
                continue
            }

            // 6. Blockquote
            if trimmed.hasPrefix(">") {
                var quoteLines: [String] = []
                while i < lines.count {
                    let t = lines[i].trimmingCharacters(in: .whitespaces)
                    guard t.hasPrefix(">") else { break }
                    let body = String(t.dropFirst()).trimmingCharacters(in: .whitespaces)
                    quoteLines.append(body)
                    i += 1
                }
                blocks.append(.blockquote(quoteLines.joined(separator: "\n")))
                continue
            }

            // 7. Lists (bullet / ordered / task)
            if parseListItem(trimmed) != nil {
                var items: [MDListItem] = []
                while i < lines.count {
                    let t = lines[i].trimmingCharacters(in: .whitespaces)
                    guard let item = parseListItem(t) else { break }
                    items.append(item)
                    i += 1
                }
                blocks.append(.list(items))
                continue
            }

            // 8. Paragraph (collect until blank line or next block starter)
            var paraLines: [String] = [line]
            i += 1
            while i < lines.count {
                let next = lines[i]
                let nextTrim = next.trimmingCharacters(in: .whitespaces)
                if nextTrim.isEmpty ||
                    nextTrim.hasPrefix("```") ||
                    nextTrim.hasPrefix("$$") ||
                    nextTrim.hasPrefix("\\[") ||
                    nextTrim.hasPrefix(">") ||
                    isHorizontalRule(nextTrim) ||
                    parseHeading(nextTrim) != nil ||
                    parseListItem(nextTrim) != nil ||
                    (nextTrim.contains("|") && i + 1 < lines.count && parseTableSeparator(lines[i + 1]) != nil) {
                    break
                }
                paraLines.append(next)
                i += 1
            }
            blocks.append(.paragraph(paraLines.joined(separator: "\n")))
        }

        return blocks
    }

    private static func isHorizontalRule(_ s: String) -> Bool {
        let stripped = s.replacingOccurrences(of: " ", with: "")
        return stripped.count >= 3 && (stripped.allSatisfy { $0 == "-" } || stripped.allSatisfy { $0 == "*" } || stripped.allSatisfy { $0 == "_" })
    }

    private static func parseHeading(_ s: String) -> (Int, String)? {
        var level = 0
        for ch in s {
            if ch == "#" { level += 1 } else { break }
        }
        guard (1...6).contains(level) else { return nil }
        let rest = s.dropFirst(level)
        guard rest.first == " " else { return nil }
        return (level, String(rest.dropFirst()).trimmingCharacters(in: .whitespaces))
    }

    private static func splitTableRow(_ line: String) -> [String] {
        var s = line.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("|") { s.removeFirst() }
        if s.hasSuffix("|") { s.removeLast() }
        return s.components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }
    }

    private static func parseTableSeparator(_ line: String) -> [MDAlignment]? {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard trimmed.contains("|") && trimmed.contains("-") else { return nil }
        let cells = splitTableRow(trimmed)
        guard !cells.isEmpty else { return nil }
        var alignments: [MDAlignment] = []
        for cell in cells {
            let clean = cell.trimmingCharacters(in: .whitespaces)
            guard !clean.isEmpty, clean.allSatisfy({ $0 == "-" || $0 == ":" }), clean.contains("-") else {
                return nil
            }
            let left = clean.hasPrefix(":")
            let right = clean.hasSuffix(":")
            if left && right { alignments.append(.center) }
            else if right { alignments.append(.trailing) }
            else { alignments.append(.leading) }
        }
        return alignments
    }

    private static func parseListItem(_ s: String) -> MDListItem? {
        if s.hasPrefix("- [x] ") || s.hasPrefix("- [X] ") {
            return MDListItem(marker: .task(true), text: String(s.dropFirst(6)))
        }
        if s.hasPrefix("- [ ] ") {
            return MDListItem(marker: .task(false), text: String(s.dropFirst(6)))
        }
        if s.hasPrefix("- ") || s.hasPrefix("* ") || s.hasPrefix("+ ") {
            return MDListItem(marker: .bullet, text: String(s.dropFirst(2)))
        }
        if let dotIdx = s.firstIndex(of: "."), dotIdx > s.startIndex {
            let prefix = s[..<dotIdx]
            if let num = Int(prefix) {
                let after = s.index(after: dotIdx)
                if after < s.endIndex && s[after] == " " {
                    return MDListItem(marker: .number(num), text: String(s[s.index(after: after)...]))
                }
            }
        }
        return nil
    }
}

// MARK: - LaTeX Math Typography Formatter (100% Offline, Fast)

private enum LaTeXFormatter {
    private static let symbols: [(String, String)] = [
        ("\\Leftrightarrow", "⇔"), ("\\Rightarrow", "⇒"), ("\\Leftarrow", "⇐"),
        ("\\leftrightarrow", "↔"), ("\\rightarrow", "→"), ("\\leftarrow", "←"), ("\\to", "→"),
        ("\\neq", "≠"), ("\\leq", "≤"), ("\\geq", "≥"), ("\\le", "≤"), ("\\ge", "≥"),
        ("\\approx", "≈"), ("\\equiv", "≡"), ("\\sim", "∼"), ("\\propto", "∝"),
        ("\\times", "×"), ("\\div", "÷"), ("\\cdot", "·"), ("\\pm", "±"), ("\\mp", "∓"),
        ("\\infty", "∞"), ("\\partial", "∂"), ("\\nabla", "∇"),
        ("\\sum", "∑"), ("\\prod", "∏"), ("\\int", "∫"), ("\\oint", "∮"),
        ("\\forall", "∀"), ("\\exists", "∃"), ("\\notin", "∉"), ("\\in", "∈"),
        ("\\subseteq", "⊆"), ("\\subset", "⊂"), ("\\cup", "∪"), ("\\cap", "∩"), ("\\emptyset", "∅"),
        ("\\angle", "∠"), ("\\perp", "⊥"), ("\\parallel", "∥"), ("\\degree", "°"),
        ("\\alpha", "α"), ("\\beta", "β"), ("\\gamma", "γ"), ("\\delta", "δ"),
        ("\\epsilon", "ε"), ("\\varepsilon", "ε"), ("\\zeta", "ζ"), ("\\eta", "η"),
        ("\\theta", "θ"), ("\\lambda", "λ"), ("\\mu", "μ"), ("\\nu", "ν"),
        ("\\xi", "ξ"), ("\\pi", "π"), ("\\rho", "ρ"), ("\\sigma", "σ"),
        ("\\tau", "τ"), ("\\phi", "φ"), ("\\varphi", "φ"), ("\\chi", "χ"),
        ("\\psi", "ψ"), ("\\omega", "ω"),
        ("\\Gamma", "Γ"), ("\\Delta", "Δ"), ("\\Theta", "Θ"), ("\\Lambda", "Λ"),
        ("\\Pi", "Π"), ("\\Sigma", "Σ"), ("\\Phi", "Φ"), ("\\Psi", "Ψ"), ("\\Omega", "Ω"),
        ("\\ldots", "…"), ("\\cdots", "⋯"), ("\\dots", "…"),
        ("\\left", ""), ("\\right", ""), ("\\,", " "), ("\\;", " "), ("\\quad", "  "), ("\\qquad", "    "),
    ]

    private static let supMap: [Character: Character] = [
        "0": "⁰", "1": "¹", "2": "²", "3": "³", "4": "⁴", "5": "⁵", "6": "⁶", "7": "⁷", "8": "⁸", "9": "⁹",
        "+": "⁺", "-": "⁻", "=": "⁼", "(": "⁽", ")": "⁾", "n": "ⁿ", "i": "ⁱ", "x": "ˣ", "y": "ʸ", "t": "ᵗ",
    ]
    private static let subMap: [Character: Character] = [
        "0": "₀", "1": "₁", "2": "₂", "3": "₃", "4": "₄", "5": "₅", "6": "₆", "7": "₇", "8": "₈", "9": "₉",
        "+": "₊", "-": "₋", "=": "₌", "(": "₍", ")": "₎", "a": "ₐ", "e": "ₑ", "i": "ᵢ", "j": "ⱼ",
        "k": "ₖ", "m": "ₘ", "n": "ₙ", "o": "ₒ", "p": "ₚ", "r": "ᵣ", "s": "ₛ", "t": "ₜ", "u": "ᵤ", "v": "ᵥ", "x": "ₓ",
    ]

    static func replaceInlineMath(in text: String) -> String {
        var result = text
        // Replace \( ... \)
        if let regex = try? NSRegularExpression(pattern: #"\\\((.+?)\\\)"#) {
            result = replaceMatches(regex, in: result) { format($0, display: false) }
        }
        // Replace $ ... $ (avoiding $$ and currency like $100)
        if let regex = try? NSRegularExpression(pattern: #"(?<!\$)\$(?!\$|\s)([^\$\n]+?)(?<!\s)\$(?!\$)"#) {
            result = replaceMatches(regex, in: result) { format($0, display: false) }
        }
        return result
    }

    static func format(_ raw: String, display: Bool) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)

        // Strip common environments
        s = s.replacingOccurrences(of: "\\begin{aligned}", with: "")
            .replacingOccurrences(of: "\\end{aligned}", with: "")
            .replacingOccurrences(of: "\\begin{cases}", with: "{ ")
            .replacingOccurrences(of: "\\end{cases}", with: " }")
            .replacingOccurrences(of: "\\begin{pmatrix}", with: "(")
            .replacingOccurrences(of: "\\end{pmatrix}", with: ")")
            .replacingOccurrences(of: "\\begin{bmatrix}", with: "[")
            .replacingOccurrences(of: "\\end{bmatrix}", with: "]")
            .replacingOccurrences(of: "\\\\", with: display ? "\n" : " ; ")
            .replacingOccurrences(of: "&", with: " ")

        // Unwrap \text{...}, \mathrm{...}, \mathbf{...}
        for cmd in ["\\text", "\\mathrm", "\\mathbf", "\\mathit", "\\operatorname", "\\mathbb"] {
            s = replaceSingleBraceCmd(cmd, in: s) { $0 }
        }

        // \frac{a}{b} -> (a)/(b) or a/b
        s = replaceFrac(in: s)

        // \sqrt{x} -> √(x)
        s = replaceSingleBraceCmd("\\sqrt", in: s) { inner in
            inner.count <= 2 ? "√\(inner)" : "√(\(inner))"
        }

        // Symbols
        for (k, v) in symbols {
            s = s.replacingOccurrences(of: k, with: v)
        }

        // Superscripts ^{...} and ^x
        s = applyScripts(in: s, trigger: "^", map: supMap)
        // Subscripts _{...} and _x
        s = applyScripts(in: s, trigger: "_", map: subMap)

        // Clean leftover stray braces
        s = s.replacingOccurrences(of: "{", with: "").replacingOccurrences(of: "}", with: "")
        return s.trimmingCharacters(in: .whitespaces)
    }

    private static func replaceMatches(_ regex: NSRegularExpression, in text: String, transform: (String) -> String) -> String {
        let ns = text as NSString
        let matches = regex.matches(in: text, range: NSRange(location: 0, length: ns.length))
        guard !matches.isEmpty else { return text }
        var out = text
        for match in matches.reversed() {
            guard match.numberOfRanges >= 2,
                  let fullRange = Range(match.range(at: 0), in: out),
                  let innerRange = Range(match.range(at: 1), in: out) else { continue }
            let replacement = transform(String(out[innerRange]))
            out.replaceSubrange(fullRange, with: replacement)
        }
        return out
    }

    private static func replaceSingleBraceCmd(_ cmd: String, in input: String, transform: (String) -> String) -> String {
        var s = input
        while let range = s.range(of: cmd + "{") {
            let start = range.upperBound
            guard let end = findClosingBrace(in: s, from: start) else { break }
            let inner = String(s[start..<end])
            let fullRange = range.lowerBound..<s.index(after: end)
            s.replaceSubrange(fullRange, with: transform(inner))
        }
        return s
    }

    private static func replaceFrac(in input: String) -> String {
        var s = input
        while let range = s.range(of: "\\frac{") {
            let numStart = range.upperBound
            guard let numEnd = findClosingBrace(in: s, from: numStart) else { break }
            let afterNum = s.index(after: numEnd)
            guard afterNum < s.endIndex, s[afterNum] == "{" else { break }
            let denStart = s.index(after: afterNum)
            guard let denEnd = findClosingBrace(in: s, from: denStart) else { break }
            let num = String(s[numStart..<numEnd])
            let den = String(s[denStart..<denEnd])
            let nText = num.count > 2 && num.contains(" ") ? "(\(num))" : num
            let dText = den.count > 2 && den.contains(" ") ? "(\(den))" : den
            let fullRange = range.lowerBound..<s.index(after: denEnd)
            s.replaceSubrange(fullRange, with: "\(nText)/\(dText)")
        }
        return s
    }

    private static func findClosingBrace(in s: String, from start: String.Index) -> String.Index? {
        var depth = 1
        var idx = start
        while idx < s.endIndex {
            if s[idx] == "{" { depth += 1 }
            else if s[idx] == "}" {
                depth -= 1
                if depth == 0 { return idx }
            }
            idx = s.index(after: idx)
        }
        return nil
    }

    private static func applyScripts(in input: String, trigger: Character, map: [Character: Character]) -> String {
        var out = ""
        var i = input.startIndex
        while i < input.endIndex {
            if input[i] == trigger {
                let next = input.index(after: i)
                if next < input.endIndex {
                    if input[next] == "{", let end = findClosingBrace(in: input, from: input.index(after: next)) {
                        let content = String(input[input.index(after: next)..<end])
                        if content.allSatisfy({ map[$0] != nil }) {
                            out.append(contentsOf: content.compactMap { map[$0] })
                        } else {
                            out.append(trigger)
                            out.append("(")
                            out.append(content)
                            out.append(")")
                        }
                        i = input.index(after: end)
                        continue
                    } else if let mapped = map[input[next]] {
                        out.append(mapped)
                        i = input.index(after: next)
                        continue
                    }
                }
            }
            out.append(input[i])
            i = input.index(after: i)
        }
        return out
    }
}
