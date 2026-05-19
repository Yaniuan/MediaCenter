import Foundation
import Observation
import SwiftUI

@MainActor
@Observable
final class PlayerViewModel {
    var playUrl: String?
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

    func play(item: MediaItem, source: PlaySource, episode: Episode, url: String, allSources: [PlaySource] = []) {
        // Apply current settings
        volume = Float(UserDefaults.standard.double(forKey: "playbackVolume"))
        rate = Float(UserDefaults.standard.double(forKey: "playbackRate"))

        currentItem = item
        currentSource = source
        currentEpisode = episode
        currentEpisodeName = episode.name
        self.allSources = allSources
        triedSourceKeys = []
        playUrl = url
        currentTime = 0
        totalTime = 1
        isPlaying = true
    }

    func stop() {
        isPlaying = false
        playUrl = nil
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
}
