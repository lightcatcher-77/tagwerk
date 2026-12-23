import Foundation

/// „#“ startet die Quest-Suche auch mitten im Wort, nur nicht direkt vor einem Leerzeichen („C# lernen“).
/// „/“ zählt nach „#“ überall, sonst nur am Wortanfang, damit „A/B“ Titeltext bleibt.
struct TaskInputQuery {
    enum Kind { case quest, deliverable }

    let title: String
    let kind: Kind?
    let query: String
    let questName: String?

    init(_ text: String, hasQuest: Bool) {
        let hash = text.lastIndex(of: "#").flatMap { index in
            let next = text.index(after: index)
            return next == text.endIndex || !text[next].isWhitespace ? index : nil
        }
        let slash = text.lastIndex(of: "/").flatMap { index -> String.Index? in
            if let hash { return index > hash ? index : nil }
            let wordStart = index == text.startIndex || text[text.index(before: index)].isWhitespace
            return hasQuest && wordStart ? index : nil
        }
        if let hash {
            let end = slash ?? text.endIndex
            let name = text[text.index(after: hash)..<end].trimmingCharacters(in: .whitespacesAndNewlines)
            questName = name.isEmpty ? nil : name
        } else {
            questName = nil
        }

        if let slash, hash == nil || questName != nil {
            kind = .deliverable
            title = text[..<(hash ?? slash)].trimmingCharacters(in: .whitespacesAndNewlines)
            query = text[text.index(after: slash)...].trimmingCharacters(in: .whitespacesAndNewlines)
        } else if let hash {
            kind = .quest
            title = text[..<hash].trimmingCharacters(in: .whitespacesAndNewlines)
            query = questName ?? ""
        } else {
            kind = nil
            title = text.trimmingCharacters(in: .whitespacesAndNewlines)
            query = ""
        }
    }

    /// Der erste Treffer ist vorausgewählt. Bei gleichem Rang bleibt die Listenreihenfolge erhalten.
    func matches<Item>(_ items: [Item], by name: KeyPath<Item, String>) -> [Item] {
        guard !query.isEmpty else { return items }
        var exact: [Item] = [], prefixes: [Item] = [], other: [Item] = []
        for item in items {
            let value = item[keyPath: name]
            guard let match = value.range(of: query, options: .caseInsensitive, locale: .current) else { continue }
            if match == value.startIndex..<value.endIndex { exact.append(item) }
            else if match.lowerBound == value.startIndex { prefixes.append(item) }
            else { other.append(item) }
        }
        return exact + prefixes + other
    }
}
