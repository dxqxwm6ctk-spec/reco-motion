import Foundation

/// A video project. Everything is stored as plain data so it can be saved as JSON.
struct Project: Identifiable, Codable, Equatable {
    var id = UUID()
    var name: String
    var createdAt = Date()
    var updatedAt = Date()

    /// Main video track, played one after another.
    var clips: [VideoClip] = []
    /// Voiceover and music items, placed freely on their own tracks.
    var audio: [AudioItem] = []
    /// Text overlays.
    var texts: [TextItem] = []
    /// Captions (auto captions will fill this later).
    var captions: [TextItem] = []

    /// Total length of the main video track in seconds.
    var duration: Double { clips.reduce(0) { $0 + $1.duration } }

    /// Start time of each clip on the timeline, in the same order as `clips`.
    var clipStarts: [Double] {
        var result: [Double] = []
        var cursor = 0.0
        for clip in clips {
            result.append(cursor)
            cursor += clip.duration
        }
        return result
    }

    /// Index of the clip that is playing at `time`.
    func clipIndex(at time: Double) -> Int? {
        for (index, start) in clipStarts.enumerated() where time >= start && time < start + clips[index].duration {
            return index
        }
        return clips.isEmpty ? nil : (time >= duration ? clips.count - 1 : nil)
    }
}

struct VideoClip: Identifiable, Codable, Equatable {
    var id = UUID()
    /// File name inside the app's Media folder.
    var fileName: String
    /// Part of the source file that is used, in seconds.
    var sourceStart: Double
    var sourceEnd: Double

    var duration: Double { max(0, sourceEnd - sourceStart) }
}

enum AudioKind: String, Codable {
    case voiceover
    case music
}

struct AudioItem: Identifiable, Codable, Equatable {
    var id = UUID()
    var kind: AudioKind
    var fileName: String
    var name: String
    /// Position on the timeline, in seconds.
    var start: Double
    var duration: Double
}

struct TextItem: Identifiable, Codable, Equatable {
    var id = UUID()
    var text: String
    var start: Double
    var duration: Double

    func isVisible(at time: Double) -> Bool {
        time >= start && time < start + duration
    }
}
