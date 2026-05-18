#if !canImport(VLCKit)

import Foundation
import AppKit

final class VLCMediaPlayer {
    var drawable: AnyObject?
    var media: VLCMedia?
    var delegate: AnyObject?
    var isPlaying: Bool = false
    var time: VLCTime = VLCTime()
    var audio: VLCAudio = VLCAudio()
    var rate: Float = 1.0
    var subtitleDelay: Double = 0.0
    var currentVideoSubTitleIndex: Int32 = -1
    var state: VLCMediaPlayerState = .stopped
    func play() {}
    func pause() {}
    func stop() {}
    func trackDescriptions(for type: Any) -> [VLCTrackDescription] { [] }
    func addPlaybackSlave(_ slave: VLCMediaPlaybackSlave, enforce: Bool) {}
}

final class VLCMedia {
    var length: VLCTime = VLCTime()
    init(url: URL) {}
}

final class VLCTime { var doubleValue: Double = 0.0 }
final class VLCAudio { var volume: Int32 = 100 }
final class VLCVideoView: NSView {}

final class VLCTrackDescription {
    let id: Int
    let name: String
    init(id: Int, name: String) { self.id = id; self.name = name }
}

final class VLCMediaPlaybackSlave {
    enum SlaveType { case subtitle }
    init(type: SlaveType, uri: URL) {}
}

enum VLCMediaPlayerState { case stopped, playing, paused }
let VLCMediaPlayerStateChanged = "VLCMediaPlayerStateChanged"

#endif
