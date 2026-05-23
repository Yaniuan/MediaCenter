import Foundation
import Observation
import SwiftUI

@MainActor
@Observable
final class PlayerViewModel {
    enum PlaybackPresentation {
        case video
        case browser
    }

    nonisolated static let browserPlaybackSourceKeys: Set<String> = ["fqdm_public"]
    nonisolated private static let directMediaExtensions = [".m3u8", ".mp4", ".mkv", ".flv", ".ts", ".mp3", ".m4a"]

    var playUrl: String?
    var playbackPresentation: PlaybackPresentation = .video
    var isPlaying = false
    var currentTime: Double = 0
    var totalTime: Double = 1
    var volume: Float = Float(UserDefaults.standard.double(forKey: "playbackVolume"))
    var rate: Float = Float(UserDefaults.standard.double(forKey: "playbackRate"))
    var currentItem: MediaItem?
    var currentSource: PlaySource?
    var currentEpisode: Episode?

    // Auto-switch support
    var allSources: [PlaySource] = []
    var triedSourceKeys: Set<String> = []
    var failedDomains: Set<String> = []
    var currentEpisodeName: String = ""

    let availableRates: [Float] = [0.5, 0.75, 1.0, 1.25, 1.5, 2.0, 3.0]

    var isControlsVisible = true
    var pendingSeek: Double?

    var isPresentingPlayer: Bool {
        get { playUrl != nil }
        set { if !newValue { stop() } }
    }

    init() {
        // Apply saved defaults if they exist, otherwise keep parsed values
        let savedVol = UserDefaults.standard.double(forKey: "playbackVolume")
        let savedRate = UserDefaults.standard.double(forKey: "playbackRate")
        if savedVol > 0 { volume = Float(savedVol) }
        if savedRate > 0 { rate = Float(savedRate) }
    }

    func play(item: MediaItem, source: PlaySource, episode: Episode, url: String, allSources: [PlaySource] = [], presentation: PlaybackPresentation = .video) {
        // Apply current settings
        volume = Float(UserDefaults.standard.double(forKey: "playbackVolume"))
        rate = Float(UserDefaults.standard.double(forKey: "playbackRate"))

        currentItem = item
        currentSource = source
        currentEpisode = episode
        currentEpisodeName = episode.name
        self.allSources = allSources
        triedSourceKeys = []
        failedDomains = []
        playbackPresentation = presentation
        if let sourceKey = source.sourceKey, !sourceKey.isEmpty {
            triedSourceKeys.insert(sourceKey)
        }
        playUrl = url
        currentTime = 0
        totalTime = 1
        isPlaying = true
    }

    func updateResolvedPlayback(url: String, source: PlaySource? = nil, episode: Episode? = nil, presentation: PlaybackPresentation? = nil) {
        if let source {
            currentSource = source
        }
        if let episode {
            currentEpisode = episode
            currentEpisodeName = episode.name
        }
        if let presentation {
            playbackPresentation = presentation
        }
        playUrl = url
    }

    func stop() {
        isPlaying = false
        playUrl = nil
        playbackPresentation = .video
        currentTime = 0
        totalTime = 1
        allSources = []
        triedSourceKeys = []
    }

    func togglePlayPause() { isPlaying.toggle() }
    func seek(to time: Double) { pendingSeek = time }

    func setRate(_ newRate: Float) {
        rate = newRate
        UserDefaults.standard.set(Double(newRate), forKey: "playbackRate")
    }

    func setVolume(_ newVolume: Float) {
        volume = max(0, min(1, newVolume))
        UserDefaults.standard.set(Double(volume), forKey: "playbackVolume")
    }

    func toggleControls() { isControlsVisible.toggle() }

    func requiresBrowserPlayback(for url: String?) -> Bool {
        guard let url else { return false }
        if playbackPresentation == .browser {
            return true
        }
        let sourceKey = currentSource?.sourceKey ?? currentItem?.sourceKey ?? ""
        if Self.browserPlaybackSourceKeys.contains(sourceKey) {
            return true
        }
        if Self.looksLikeBrowserPageURL(url) && !Self.looksLikeDirectMediaURL(url) {
            return true
        }
        return false
    }

    nonisolated static func determinePlaybackPresentation(for resolvedURL: String, provider: (any ResourceProvider)? = nil) async -> PlaybackPresentation {
        let sourceKey = provider?.sourceKey ?? ""
        if browserPlaybackSourceKeys.contains(sourceKey) {
            return .browser
        }
        if looksLikeDirectMediaURL(resolvedURL) {
            return .video
        }

        let lower = resolvedURL.lowercased()
        if let parserURL = provider?.parserURL?.lowercased(), !parserURL.isEmpty,
           lower.hasPrefix(parserURL) {
            return .browser
        }
        if looksLikeBrowserPageURL(resolvedURL) {
            return .browser
        }

        guard let url = URL(string: resolvedURL),
              let contentType = await NetworkService.shared.probeContentType(for: url) else {
            return .video
        }
        if contentType.contains("text/html") || contentType.contains("application/xhtml+xml") {
            return .browser
        }
        if contentType.contains("application/vnd.apple.mpegurl")
            || contentType.contains("application/x-mpegurl")
            || contentType.contains("video/")
            || contentType.contains("audio/") {
            return .video
        }
        return .video
    }

    nonisolated static func isResolvedPlaybackTargetReachable(_ resolvedURL: String, presentation: PlaybackPresentation) async -> Bool {
        guard presentation == .video else { return true }
        guard looksLikeDirectMediaURL(resolvedURL) else { return true }
        guard let url = URL(string: resolvedURL) else { return false }
        guard let contentType = await NetworkService.shared.probeContentType(for: url) else {
            return false
        }
        return contentType.contains("application/vnd.apple.mpegurl")
            || contentType.contains("application/x-mpegurl")
            || contentType.contains("video/")
            || contentType.contains("audio/")
    }

    nonisolated static func looksLikeDirectMediaURL(_ url: String) -> Bool {
        let lower = url.lowercased()
        return directMediaExtensions.contains(where: { lower.contains($0) })
    }

    nonisolated static func looksLikeBrowserPageURL(_ url: String) -> Bool {
        let lower = url.lowercased()
        let browserMarkers = [
            "/index.php/vod/play/",
            ".html",
            "url=",
            "jx=",
            "/parse",
            "/player/",
            "player.php",
            "parser"
        ]
        return browserMarkers.contains(where: { lower.contains($0) })
    }
}
