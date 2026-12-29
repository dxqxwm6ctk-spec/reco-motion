import AVFoundation
import Flutter

// Drives the app's PreviewPlayer like the editor does, and looks at the pictures it gives.
// Usage: preview_cases MEDIA_DIR
setvbuf(stdout, nil, _IOLBF, 0)
let dir = CommandLine.arguments[1]
var failed = 0

final class Messenger: FlutterBinaryMessenger {}
final class Textures: FlutterTextureRegistry {
  var texture: FlutterTexture?
  var frames = 0
  var picture: CVPixelBuffer?
  func register(_ texture: FlutterTexture) -> Int64 {
    self.texture = texture
    return 1
  }
  func textureFrameAvailable(_ textureId: Int64) {
    frames += 1
    // Like Flutter, which takes the picture a moment later on another thread.
    DispatchQueue.global(qos: .userInteractive).async { [self] in
      let new = texture?.copyPixelBuffer()?.takeRetainedValue()
      DispatchQueue.main.async { self.picture = new }
    }
  }
  func unregisterTexture(_ textureId: Int64) { texture = nil }
}

let textures = Textures()
let preview = PreviewPlayer(messenger: Messenger(), textures: textures)

@MainActor func call(_ method: String, _ arguments: Any? = nil) async -> Any? {
  await withCheckedContinuation { done in
    FlutterMethodChannel.handlers["recomotion/player"]!(FlutterMethodCall(method, arguments)) { done.resume(returning: $0) }
  }
}
func wait(_ seconds: Double) async { try? await Task.sleep(nanoseconds: UInt64(seconds * 1e9)) }
func cpu() -> Double {
  var u = rusage()
  getrusage(RUSAGE_SELF, &u)
  return Double(u.ru_utime.tv_sec + u.ru_stime.tv_sec) + Double(u.ru_utime.tv_usec + u.ru_stime.tv_usec) / 1e6
}
/// Red, green and blue at a place from 0 to 1.
func color(_ b: CVPixelBuffer?, _ x: Double, _ y: Double) -> [Int]? {
  guard let b else { return nil }
  CVPixelBufferLockBaseAddress(b, .readOnly)
  defer { CVPixelBufferUnlockBaseAddress(b, .readOnly) }
  let p = CVPixelBufferGetBaseAddress(b)!.assumingMemoryBound(to: UInt8.self)
  let i = Int(y * Double(CVPixelBufferGetHeight(b))) * CVPixelBufferGetBytesPerRow(b) + Int(x * Double(CVPixelBufferGetWidth(b))) * 4
  return [Int(p[i + 2]), Int(p[i + 1]), Int(p[i])]
}
func check(_ name: String, _ ok: Bool, _ value: Any) {
  print("\(ok ? "OK  " : "FAIL") \(name): \(value)")
  if !ok { failed += 1 }
}

func clip(_ file: String, _ start: Double, _ end: Double, _ more: [String: Any] = [:]) -> [String: Any] {
  ["path": "\(dir)/\(file)", "start": start, "end": end, "speed": 1.0, "volume": 1.0].merging(more) { $1 }
}
func spec(_ clips: [[String: Any]], _ more: [String: Any] = [:]) -> [String: Any] {
  ["width": 720, "height": 1280, "clips": clips, "audio": [[String: Any]]()].merging(more) { $1 }
}
let gray = [Double](repeating: 0, count: 0) + [0.2126, 0.7152, 0.0722, 0, 0.2126, 0.7152, 0.0722, 0, 0.2126, 0.7152, 0.0722, 0]
let one = spec([clip("scene1.mp4", 0, 3)])
let layers: [[String: Any]] = [
  clip("scene3.mp4", 0, 4, ["speed": 2.0, "at": 0.5, "x": 0.7, "y": 0.35, "scale": 0.4, "rotation": 15.0, "opacity": 0.8]),
  clip("scene2.mp4", 0, 1.5, ["at": 1.5, "x": 0.3, "y": 0.7, "scale": 0.3, "rotation": -20.0]),
]
let full = spec(
  [clip("scene1.mp4", 0, 3), clip("scene2.mp4", 0, 4, ["speed": 2.0]), clip("scene1.mp4", 1, 2, ["matrix": gray])],
  [
    "layers": layers, "transitions": [["kind": "fade", "start": 2.7, "cut": 3.0, "end": 3.3]],
    "audio": [["path": "\(dir)/music.m4a", "start": 1.0, "duration": 4.0, "volume": 0.5]],
  ])

/// The same video in a bare player, to see which part gives no picture.
@MainActor func bare(_ name: String, _ raw: [String: Any], composed: Bool) async throws {
  let made = try await VideoComposer.compose(VideoComposer.parse(raw)!, workFolder: FileManager.default.temporaryDirectory)
  let item = AVPlayerItem(asset: made.composition)
  if composed { item.videoComposition = made.video }
  let output = AVPlayerItemVideoOutput(pixelBufferAttributes: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA])
  item.add(output)
  let player = AVPlayer(playerItem: item)
  let began = Date()
  while item.status == .unknown, Date().timeIntervalSince(began) < 8 { await wait(0.05) }
  let ready = Date().timeIntervalSince(began)
  let sought = await player.seek(to: CMTime(seconds: 1, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
  var picture: CVPixelBuffer?
  while picture == nil, Date().timeIntervalSince(began) < 8 {
    picture = output.copyPixelBuffer(forItemTime: item.currentTime(), itemTimeForDisplay: nil)
    await wait(0.05)
  }
  print(
    "   \(name): status \(item.status.rawValue) after \(ready) s, seek \(sought), error \(item.error.map(String.init(describing:)) ?? "none"), "
      + "picture \(color(picture, 0.5, 0.05).map(String.init(describing:)) ?? "none") after \(Date().timeIntervalSince(began)) s")
}

@MainActor func run() async throws {
  try await bare("bare, one clip", one, composed: false)
  try await bare("own drawing, one clip", one, composed: true)
  try await bare("own drawing, everything", full, composed: true)

  for (name, raw, length) in [("one clip", one, 3.0), ("everything", full, 6.0)] {
    print("== \(name)")
    textures.picture = nil
    textures.frames = 0
    _ = await call("open")
    if let e = await call("load", ["spec": raw, "at": 1.0]) as? FlutterError { check("load", false, e.message ?? "") }
    for t in [1.0, 1.8, 0.2] {
      let before = textures.frames
      let began = Date()
      _ = await call("seek", ["at": t])
      while textures.frames == before, Date().timeIntervalSince(began) < 6 { await wait(0.02) }
      let took = Date().timeIntervalSince(began)
      await wait(0.4)
      let c = color(textures.picture, 0.5, 0.05)
      check("picture at \(t)", (c?.reduce(0, +) ?? 0) > 60, "\(c.map(String.init(describing:)) ?? "none"), first after \((took * 1000).rounded()) ms")
    }
    _ = await call("seek", ["at": 0.0])
    let began = Date()
    let cpuBefore = cpu()
    let framesBefore = textures.frames
    _ = await call("play", ["muted": true])
    var last: [String: Any] = [:]
    while Date().timeIntervalSince(began) < length * 3 {
      await wait(0.5)
      last = await call("position") as? [String: Any] ?? [:]
      print("   \(Int(Date().timeIntervalSince(began) * 1000)) ms: \(last), \(textures.frames - framesBefore) frames, cpu \(cpu() - cpuBefore) s")
      if last["ended"] as? Bool == true { break }
    }
    check("reaches the end", last["ended"] as? Bool == true, "\(Date().timeIntervalSince(began)) s for \(length) s")
    _ = await call("close")
  }
  print("failed: \(failed)")
  exit(failed == 0 ? 0 : 1)
}

Task { @MainActor in
  do { try await run() } catch {
    print("FAIL \(error)")
    exit(1)
  }
}
RunLoop.main.run()
