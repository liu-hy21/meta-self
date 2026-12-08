import Foundation

/// Human-readable sections round-trip through the existing recipe text fields.
public struct KitchenRecipe: Sendable {
    public struct Section: Sendable {
        public let title: String?
        public let lines: [String]
    }

    public let duration: String?
    public let process: String
    public let ingredients: [Section]
    public let steps: [Section]

    public init(ingredients: String?, cookingProcess: String?) {
        let original = (cookingProcess ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let lines = original.components(separatedBy: "\n")
        if let first = lines.first, first.hasPrefix("用时：") {
            let value = String(first.dropFirst("用时：".count)).trimmingCharacters(in: .whitespaces)
            duration = value.isEmpty ? nil : value
            process = lines.dropFirst().joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        } else {
            duration = nil
            process = original
        }
        self.ingredients = Self.sections(ingredients ?? "")
        steps = Self.sections(process)
    }

    public var hasNamedSteps: Bool { steps.contains { $0.title != nil } }

    public func content(for step: Section) -> (lines: [String], ingredients: [Section]) {
        var text: [String] = []
        var groups: [Section] = []
        for line in step.lines {
            if let references = references(in: line) {
                groups.append(contentsOf: references)
            } else {
                text.append(line)
            }
        }
        return (text, groups)
    }

    public var standaloneIngredients: [Section] {
        let linked = Set(steps.flatMap { content(for: $0).ingredients }.compactMap(\.title))
        return ingredients.filter { section in
            guard let title = section.title else { return true }
            return !linked.contains(title)
        }
    }

    public static func cookingProcess(duration: String, steps: String) -> String {
        let duration = duration.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = [duration.isEmpty ? "" : "用时：" + duration, steps.trimmingCharacters(in: .whitespacesAndNewlines)]
        return parts.filter { !$0.isEmpty }.joined(separator: "\n\n")
    }

    private func references(in line: String) -> [Section]? {
        guard line.hasPrefix("用料：") else { return nil }
        let names = line.dropFirst("用料：".count).split(separator: "、").map { $0.trimmingCharacters(in: .whitespaces) }
        let matches = names.compactMap { name in ingredients.first { $0.title == name } }
        return !names.isEmpty && matches.count == names.count ? matches : nil
    }

    private static func sections(_ text: String) -> [Section] {
        var sections: [Section] = []
        var title: String?
        var lines: [String] = []

        func appendSection() {
            if let title, lines.isEmpty {
                // Keep standalone legacy labels visible.
                sections.append(Section(title: nil, lines: ["【\(title)】"]))
            } else if !lines.isEmpty {
                sections.append(Section(title: title, lines: lines))
            }
            lines.removeAll()
        }

        for raw in text.components(separatedBy: "\n") {
            let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.first == "【", line.last == "】", line.count > 2 {
                appendSection()
                title = String(line.dropFirst().dropLast())
            } else if !line.isEmpty {
                lines.append(line)
            }
        }
        appendSection()
        return sections
    }
}
