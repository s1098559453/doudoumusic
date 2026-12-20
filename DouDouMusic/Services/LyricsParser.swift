import Foundation

struct LyricLine: Identifiable, Equatable {
    let id = UUID()
    let time: TimeInterval
    let text: String
}

enum LyricsParser {
    /// [mm:ss.xx] / [mm:ss.xxx] / [mm:ss]
    private static let timeTagPattern = "\\[(\\d{1,3}):(\\d{1,2})(?:[.:](\\d{1,3}))?\\]"

    static func parse(_ raw: String) -> [LyricLine] {
        guard let regex = try? NSRegularExpression(pattern: timeTagPattern) else { return [] }
        var lines: [LyricLine] = []

        for rawLine in raw.components(separatedBy: .newlines) {
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty else { continue }
            let range = NSRange(trimmed.startIndex..<trimmed.endIndex, in: trimmed)
            let matches = regex.matches(in: trimmed, range: range)
            guard !matches.isEmpty else { continue }

            let lyricText = regex.stringByReplacingMatches(in: trimmed, range: range, withTemplate: "")
                .trimmingCharacters(in: .whitespaces)
            guard !lyricText.isEmpty else { continue }

            for match in matches {
                guard let minuteRange = Range(match.range(at: 1), in: trimmed),
                      let secondRange = Range(match.range(at: 2), in: trimmed) else { continue }
                let minutes = Double(trimmed[minuteRange]) ?? 0
                let seconds = Double(trimmed[secondRange]) ?? 0
                var fraction = 0.0
                if match.range(at: 3).location != NSNotFound,
                   let fractionRange = Range(match.range(at: 3), in: trimmed) {
                    let fractionText = String(trimmed[fractionRange])
                    if let value = Double(fractionText) {
                        fraction = value / pow(10, Double(fractionText.count))
                    }
                }
                lines.append(LyricLine(time: minutes * 60 + seconds + fraction, text: lyricText))
            }
        }
        return lines.sorted { $0.time < $1.time }
    }
}
