import AVFoundation

// Runs the app's exporter on clips like the ones an iPhone records.
// Usage: export_cases MEDIA_DIR
let dir = URL(fileURLWithPath: CommandLine.arguments[1])
typealias X = VideoExporter

func seconds(_ name: String) async -> Double {
  let t = (try? await AVURLAsset(url: dir.appendingPathComponent(name)).load(.duration).seconds) ?? 0
  return (t * 1000).rounded(.down) / 1000  // the app only knows whole milliseconds
}

func describe(_ error: Error) -> String {
  var e: NSError? = error as NSError
  var parts: [String] = []
  while let x = e {
    parts.append("\(x.domain) \(x.code) \(x.localizedDescription) \(x.localizedFailureReason ?? "")")
    e = x.userInfo[NSUnderlyingErrorKey] as? NSError
  }
  return parts.joined(separator: " <- ")
}

let sizes: [(String, Int, Int)] = [("720p", 720, 1280), ("1080p", 1080, 1920), ("2K", 1440, 2560), ("4K", 2160, 3840)]
let cases: [(String, [String], String?)] = [
  ("simple", ["h264.mp4"], nil),
  ("hevc sdr", ["hevc.mov"], nil),
  ("hdr rotated", ["hdr.mov"], nil),
  ("hdr + music", ["hdr.mov"], "music.mp3"),
  ("mixed", ["hdr.mov", "h264.mp4", "hevc.mov", "hdr.mov"], "music.mp3"),
  ("short sound", ["shortsound.mov", "hdr.mov"], nil),
]
var failed = 0
for (label, files, music) in cases {
  for (name, w, h) in sizes where name == "1080p" || label == "hdr rotated" || label == "mixed" {
    let out = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).mp4")
    let began = Date()
    var clips: [X.Clip] = []
    var total = 0.0
    for f in files {
      let end = await seconds(f)
      // Cut in the middle, like the Split button does.
      let cut = end * 0.4137
      clips.append(.init(url: dir.appendingPathComponent(f), start: 0, end: cut))
      clips.append(.init(url: dir.appendingPathComponent(f), start: cut, end: end))
      total += end
    }
    let audio: [X.Audio] = music.map { [.init(url: dir.appendingPathComponent($0), start: 0.337, duration: total - 0.337)] } ?? []
    do {
      let session = try await X.makeSession(.init(output: out, size: CGSize(width: w, height: h), clips: clips, audio: audio, overlays: []))
      if let v = session.videoComposition, let last = v.instructions.last {
        let end = try await session.asset.load(.duration)
        print("   instructions end \(last.timeRange.end.seconds), composition ends \(end.seconds)")
      }
      try await X.run(session)
      let done = AVURLAsset(url: out)
      let track = try await done.loadTracks(withMediaType: .video).first!
      let size = try await track.load(.naturalSize)
      let length = try await done.load(.duration).seconds
      print("OK   \(label) \(name): \(Int(size.width))x\(Int(size.height)) \(length)s of \(total)s, took \(Int(Date().timeIntervalSince(began)))s")
    } catch {
      failed += 1
      print("FAIL \(label) \(name): \(describe(error))")
    }
    try? FileManager.default.removeItem(at: out)
  }
}
print("failed: \(failed)")
exit(failed == 0 ? 0 : 1)
