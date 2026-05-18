import Foundation

/// A single subtitle cue from an SRT file
struct SubtitleCue: Identifiable, Equatable {
    let index: Int
    let startTime: TimeInterval
    let endTime: TimeInterval
    let text: String

    var id: Int { index }
}

/// Parses .srt subtitle files
enum SRTParser {
    /// Parse SRT file content into an array of SubtitleCue
    static func parse(_ content: String) -> [SubtitleCue] {
        var cues: [SubtitleCue] = []
        let blocks = content
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .components(separatedBy: "\n\n")

        for block in blocks {
            let lines = block.components(separatedBy: "\n")
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
            guard lines.count >= 3,
                  let index = Int(lines[0]) else { continue }

            let timeParts = lines[1].components(separatedBy: " --> ")
            guard timeParts.count == 2 else { continue }

            let start = parseTime(timeParts[0])
            let end = parseTime(timeParts[1])
            let text = lines[2...].joined(separator: "\n")
                .replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)

            cues.append(SubtitleCue(index: index, startTime: start, endTime: end, text: text))
        }

        return cues.sorted { $0.startTime < $1.startTime }
    }

    /// Find the active cue at a given time
    static func findCue(at time: TimeInterval, in cues: [SubtitleCue]) -> SubtitleCue? {
        for cue in cues {
            if time >= cue.startTime && time <= cue.endTime {
                return cue
            }
            if cue.startTime > time {
                break
            }
        }
        return nil
    }

    /// Parse SRT timestamp "HH:MM:SS,mmm" to TimeInterval
    private static func parseTime(_ str: String) -> TimeInterval {
        let parts = str.replacingOccurrences(of: ",", with: ".").components(separatedBy: ":")
        guard parts.count == 3,
              let h = Double(parts[0]),
              let m = Double(parts[1]),
              let s = Double(parts[2]) else {
            return 0
        }
        return h * 3600 + m * 60 + s
    }
}
