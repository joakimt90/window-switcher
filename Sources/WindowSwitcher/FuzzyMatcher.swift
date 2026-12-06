import Foundation

/// Pure fuzzy subsequence matcher with word-boundary and consecutive-run scoring (WS-036).
struct FuzzyMatchResult: Equatable {
    let score: Int
    let matchedIndices: [Int]
}

enum FuzzyMatcher {
    /// Returns a score and matched character offsets (0-based in `text`) if every
    /// non-whitespace character of `query` appears in order in `text`.
    static func match(query rawQuery: String, in text: String) -> FuzzyMatchResult? {
        let queryChars = Array(rawQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
        guard !queryChars.isEmpty else { return FuzzyMatchResult(score: 0, matchedIndices: []) }

        let textChars = Array(text)
        let lowerChars = Array(text.lowercased())
        guard lowerChars.count >= queryChars.count else { return nil }

        // Fast-path exact contiguous substring boost
        var matchedIndices: [Int] = []
        matchedIndices.reserveCapacity(queryChars.count)

        var qIdx = 0
        var score = 0
        var prevMatch = -2

        for (tIdx, ch) in lowerChars.enumerated() {
            if qIdx < queryChars.count, ch == queryChars[qIdx] {
                matchedIndices.append(tIdx)
                var charScore = 10
                if tIdx == 0 {
                    charScore += 25 // prefix match
                } else {
                    let prev = textChars[tIdx - 1]
                    if prev == " " || prev == "-" || prev == "_" || prev == "/" || prev == "."
                        || (prev.isLowercase && textChars[tIdx].isUppercase) {
                        charScore += 18 // word boundary or camelCase start
                    }
                }
                if tIdx == prevMatch + 1 {
                    charScore += 15 // consecutive run bonus
                }
                score += charScore
                prevMatch = tIdx
                qIdx += 1
                if qIdx == queryChars.count { break }
            }
        }

        guard qIdx == queryChars.count else { return nil }

        // Prefer tighter spans and shorter targets on ties
        if let first = matchedIndices.first, let last = matchedIndices.last {
            let spanPenalty = (last - first + 1) - queryChars.count
            score -= min(spanPenalty, 20)
        }
        return FuzzyMatchResult(score: max(1, score), matchedIndices: matchedIndices)
    }

    /// Best fuzzy match score across window title and app name.
    static func score(query: String, title: String, appName: String) -> Int? {
        let titleScore = match(query: query, in: title)?.score
        let appScore = match(query: query, in: appName)?.score
        switch (titleScore, appScore) {
        case let (t?, a?): return max(t + 4, a)
        case let (t?, nil): return t + 4
        case let (nil, a?): return a
        case (nil, nil): return nil
        }
    }
}
