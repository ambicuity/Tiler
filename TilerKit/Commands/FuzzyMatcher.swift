import Foundation

/// Small, predictable fuzzy matcher for the command palette and settings search.
///
/// Every whitespace-separated query token must appear in the candidate as an ordered
/// subsequence. Scores reward exact and word-prefix hits and consecutive characters.
public enum FuzzyMatcher {
    public static func score(query: String, candidate: String, keywords: [String] = []) -> Int? {
        let tokens = normalize(query).split(separator: " ").map(String.init)
        guard !tokens.isEmpty else { return 0 }
        let haystack = normalize(([candidate] + keywords).joined(separator: " "))
        let title = normalize(candidate)
        var total = 0
        for token in tokens {
            guard let tokenScore = score(token: token, in: haystack, title: title) else { return nil }
            total += tokenScore
        }
        return total
    }

    /// Filters and sorts, best first; ties keep the original order.
    public static func rank<T>(_ items: [T], query: String, text: (T) -> (title: String, keywords: [String])) -> [T] {
        guard !query.trimmingCharacters(in: .whitespaces).isEmpty else { return items }
        return items.enumerated()
            .compactMap { index, item -> (Int, Int, T)? in
                let (title, keywords) = text(item)
                return score(query: query, candidate: title, keywords: keywords).map { ($0, index, item) }
            }
            .sorted { $0.0 != $1.0 ? $0.0 > $1.0 : $0.1 < $1.1 }
            .map(\.2)
    }

    private static func normalize(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
            .replacingOccurrences(of: "%", with: " ")
    }

    private static func score(token: String, in haystack: String, title: String) -> Int? {
        if title == token { return 1000 }
        if title.hasPrefix(token) { return 600 + token.count }
        let words = title.split(separator: " ")
        if words.contains(where: { $0.hasPrefix(token) }) { return 400 + token.count }
        if haystack.split(separator: " ").contains(where: { $0.hasPrefix(token) }) { return 250 + token.count }
        return subsequenceScore(token: Array(token), in: Array(haystack))
    }

    private static func subsequenceScore(token: [Character], in text: [Character]) -> Int? {
        var score = 0
        var ti = 0
        var previousMatch = -2
        for (index, character) in text.enumerated() where ti < token.count {
            guard character == token[ti] else { continue }
            score += index == previousMatch + 1 ? 8 : 2
            previousMatch = index
            ti += 1
        }
        return ti == token.count ? score : nil
    }
}
