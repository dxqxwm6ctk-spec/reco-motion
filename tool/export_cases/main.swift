import AVFoundation
import CoreImage

// Runs the app's exporter on clips like the ones an iPhone records.
// Usage: export_cases MEDIA_DIR
let dir = URL(fileURLWithPath: CommandLine.arguments[1])
typealias X = VideoComposer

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
      let session = try await VideoExporter.makeSession(
        .init(output: out, spec: .init(size: CGSize(width: w, height: h), clips: clips, audio: audio)))
      if let v = session.videoComposition, let last = v.instructions.last {
        let end = try await session.asset.load(.duration)
        print("   instructions end \(last.timeRange.end.seconds), composition ends \(end.seconds)")
      }
      try await VideoExporter.run(session)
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
// Every editing feature in one video: a photo, speed, volume, a filter and the three transitions.
do {
  let photo = dir.appendingPathComponent("photo.png")
  let green = CIImage(color: CIColor(red: 0, green: 1, blue: 0)).cropped(to: CGRect(x: 0, y: 0, width: 600, height: 300))
  try CIContext().writePNGRepresentation(of: green, to: photo, format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!)
  let out = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).mp4")
  func clip(_ f: String, _ a: Double, _ b: Double) -> X.Clip { .init(url: dir.appendingPathComponent(f), start: a, end: b) }
  var slow = clip("hdr.mov", 0, 1)
  slow.speed = 0.5
  slow.volume = 0.3
  slow.matrix = [0.2126, 0.7152, 0.0722, 0, 0.2126, 0.7152, 0.0722, 0, 0.2126, 0.7152, 0.0722, 0]
  var fast = clip("h264.mp4", 0, 2)
  fast.speed = 2
  var still = clip("photo.png", 0, 1.5)
  still.isImage = true
  // Photo 0-1.5, slow 1.5-3.5, fast 3.5-4.5, photo 4.5-6.
  // Over the last photo: a video on the left and a red photo, half visible, on the right.
  let red = dir.appendingPathComponent("red.png")
  try CIContext().writePNGRepresentation(
    of: CIImage(color: CIColor(red: 1, green: 0, blue: 0)).cropped(to: CGRect(x: 0, y: 0, width: 300, height: 300)),
    to: red, format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!)
  var sticker = clip("red.png", 0, 0.6)
  sticker.isImage = true
  var mono = clip("h264.mp4", 0, 0.6)
  mono.matrix = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1]
  let session = try await VideoExporter.makeSession(
    .init(
      output: out,
      spec: .init(
      size: CGSize(width: 1080, height: 1080), clips: [still, slow, fast, still],
      layers: [
        .init(clip: mono, at: 5.2, place: .init(x: 0.25, y: 0.75, scale: 0.4)),
        .init(clip: sticker, at: 5.2, place: .init(x: 0.75, y: 0.25, scale: 0.3, rotation: 45, opacity: 0.5)),
      ],
      audio: [.init(url: dir.appendingPathComponent("music.mp3"), start: 1, duration: 2, from: 0.5, volume: 0.4)],
      fill: true,
      transitions: [
        .init(kind: "fade", start: 1.1, cut: 1.5, end: 1.9), .init(kind: "flash", start: 3.1, cut: 3.5, end: 3.9),
        .init(kind: "zoom", start: 4.1, cut: 4.5, end: 4.9),
      ])))
  try await VideoExporter.run(session)
  let done = AVURLAsset(url: out)
  let length = try await done.load(.duration).seconds
  let generator = AVAssetImageGenerator(asset: done)
  generator.requestedTimeToleranceBefore = .zero
  generator.requestedTimeToleranceAfter = .zero
  /// x and y from 0 to 1, y pointing down. Normally near the top, which is only covered because the photo fills the frame.
  func pixel(_ t: Double, _ x: Double = 0.5, _ y: Double = 0.05) async throws -> [Int] {
    let image = try await generator.image(at: CMTime(seconds: t, preferredTimescale: 600)).image
    var p = [UInt8](repeating: 0, count: 4)
    let c = CGContext(
      data: &p, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.draw(image, in: CGRect(x: -CGFloat(image.width) * x, y: -CGFloat(image.height) * (1 - y), width: CGFloat(image.width), height: CGFloat(image.height)))
    return p[0..<3].map(Int.init)
  }
  func check(_ name: String, _ ok: Bool, _ value: Any) {
    print("\(ok ? "OK  " : "FAIL") features: \(name) \(value)")
    if !ok { failed += 1 }
  }
  check("length", abs(length - 6) < 0.1, length)
  let still1 = try await pixel(0.5)
  check("photo is green and fills", still1[1] > 200 && still1[0] < 90 && still1[2] < 90, still1)
  let half = try await pixel(1.3)
  check("half faded", half[1] > 90 && half[1] < 165, half)
  let dark = try await pixel(1.5)
  check("black at the cut", dark.max()! < 25, dark)
  let gray = try await pixel(2.5)
  check("filter is gray", gray.max()! - gray.min()! < 12, gray)
  let white = try await pixel(3.5)
  check("white at the cut", white.min()! > 230, white)
  let last = try await pixel(5.5)
  check("last photo", last[1] > 200 && last[0] < 90, last)
  let blue = try await pixel(5.5, 0.25, 0.75)
  check("layer with its filter", blue[2] > 200 && blue[1] < 90, blue)
  let mixed = try await pixel(5.5, 0.75, 0.25)
  check("half visible photo on top", mixed[0] > 100 && mixed[1] > 100 && mixed[2] < 90, mixed)
  // Outside the turned square, but inside it if it were not turned.
  let corner = try await pixel(5.5, 0.62, 0.12)
  check("layer is turned", corner[1] > 200 && corner[0] < 90, corner)
  let gone = try await pixel(5.9, 0.25, 0.75)
  check("layer ends", gone[1] > 200 && gone[2] < 90, gone)
} catch {
  failed += 1
  print("FAIL features: \(describe(error))")
}
print("failed: \(failed)")
exit(failed == 0 ? 0 : 1)
