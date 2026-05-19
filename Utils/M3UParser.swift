import Foundation

struct M3UChannel: Identifiable, Hashable {
    let id = UUID()
    let name: String
    let url: String
    let groupTitle: String?
    let tvgLogo: String?

    func hash(into hasher: inout Hasher) {
        hasher.combine(name)
        hasher.combine(url)
    }
    static func == (lhs: M3UChannel, rhs: M3UChannel) -> Bool {
        lhs.name == rhs.name && lhs.url == rhs.url
    }
}

enum M3UParser {
    /// Parse M3U/M3U8 content into channel list
    static func parse(_ content: String) -> [M3UChannel] {
        var channels: [M3UChannel] = []
        var currentName: String?
        var currentGroup: String?
        var currentLogo: String?

        let lines = content.components(separatedBy: .newlines)

        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            if trimmed.hasPrefix("#EXTINF:") {
                // Extract name (after last comma)
                if let commaIdx = trimmed.lastIndex(of: ",") {
                    let namePart = String(trimmed[trimmed.index(after: commaIdx)]).trimmingCharacters(in: .whitespaces)
                    // Remove tvg-name if present in name
                    currentName = namePart
                }

                // Extract group-title
                if let groupRange = trimmed.range(of: "group-title=\"") {
                    let afterGroup = trimmed[groupRange.upperBound...]
                    if let endQuote = afterGroup.firstIndex(of: "\"") {
                        currentGroup = String(afterGroup[..<endQuote])
                    }
                }

                // Extract tvg-logo
                if let logoRange = trimmed.range(of: "tvg-logo=\"") {
                    let afterLogo = trimmed[logoRange.upperBound...]
                    if let endQuote = afterLogo.firstIndex(of: "\"") {
                        currentLogo = String(afterLogo[..<endQuote])
                    }
                }
            } else if !trimmed.isEmpty && !trimmed.hasPrefix("#") {
                // URL line
                if let name = currentName, trimmed.hasPrefix("http") || trimmed.hasPrefix("https") {
                    let channel = M3UChannel(name: name, url: trimmed, groupTitle: currentGroup, tvgLogo: currentLogo)
                    if !channels.contains(where: { $0.name == channel.name }) {
                        channels.append(channel)
                    }
                }
                currentName = nil
                currentGroup = nil
                currentLogo = nil
            }
        }

        return channels
    }

    /// Fetch and parse remote M3U
    static func fetch(from url: URL) async throws -> [M3UChannel] {
        let session = URLSession(configuration: .default)
        var request = URLRequest(url: url)
        request.timeoutInterval = 10

        let (data, response) = try await session.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse,
              (200...399).contains(httpResponse.statusCode) else {
            throw NSError(domain: "M3UParser", code: -1, userInfo: [NSLocalizedDescriptionKey: "HTTP error"])
        }

        guard let content = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .init(rawValue: CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue)))) else {
            throw NSError(domain: "M3UParser", code: -2, userInfo: [NSLocalizedDescriptionKey: "Encoding error"])
        }

        return parse(content)
    }

    // Built-in M3U source URLs from gaotianliuyun/gao and qist/tvbox
    static let builtInSources: [(name: String, url: String)] = [
        ("范明明 IPv6", "https://live.fanmingming.com/tv/m3u/ipv6.m3u"),
        ("YueChan 综合", "https://github.moeyy.xyz/https://raw.githubusercontent.com/YueChan/Live/main/IPTV.m3u"),
        ("Yoursmile 综合", "https://agit.ai/Yoursmile7/TVBox/raw/branch/master/live.txt"),
        ("肥猫 综合", "http://我不是.肥猫.live/TV/tvzb.txt"),
        ("Ray 综合", "https://github.moeyy.xyz/https://raw.githubusercontent.com/dxawi/0/main/tvlive.txt"),
        ("MemoryC 综合", "https://ghp.ci/raw.githubusercontent.com/MemoryCollection/IPTV/refs/heads/main/itvlist.m3u"),
        ("YanG 直播", "https://tv.iill.top/m3u/Live"),
        ("YanG 综合", "https://tv.iill.top/m3u/Gather"),
    ]
}
