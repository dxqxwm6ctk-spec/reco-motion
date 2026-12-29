import AVFoundation
import Flutter
import ImageIO
import UIKit

/// Plays the project in the editor with the same VideoComposer the exporter uses.
final class PreviewPlayer: NSObject, FlutterTexture {
  private let channel: FlutterMethodChannel
  private let textures: FlutterTextureRegistry
  private var textureID: Int64?
  private var player: AVPlayer?
  private var link: CADisplayLink?
  private var watchers: [Any] = []

  /// Counts the loads, so an older one that ends late is dropped.
  private var newest = 0
  /// Where the picture should go. Nil once it is there.
  private var target: CMTime?
  private var seeking = false
  private var ended = false

  /// Flutter takes the picture on its own thread.
  private let lock = NSLock()
  private var output: AVPlayerItemVideoOutput?
  private var picture: CVPixelBuffer?

  init(messenger: FlutterBinaryMessenger, textures: FlutterTextureRegistry) {
    channel = FlutterMethodChannel(name: "recomotion/player", binaryMessenger: messenger)
    self.textures = textures
    super.init()
    channel.setMethodCallHandler { [weak self] call, result in self?.handle(call, result) }
  }

  private func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    let arguments = call.arguments as? [String: Any] ?? [:]
    let at = CMTime(seconds: max(0, (arguments["at"] as? NSNumber)?.doubleValue ?? 0), preferredTimescale: 60_000)
    switch call.method {
    case "open":
      close()
      let id = textures.register(self)
      textureID = id
      let link = CADisplayLink(target: self, selector: #selector(tick))
      link.add(to: .main, forMode: .common)
      self.link = link
      result(id)
    case "load":
      guard let raw = arguments["spec"] as? [String: Any], let spec = VideoComposer.parse(raw) else {
        result(FlutterError(code: "failed", message: "Bad arguments", details: nil))
        return
      }
      newest += 1
      let load = newest
      player?.pause()
      target = at
      Task { @MainActor in
        do {
          let made = try await VideoComposer.compose(spec, workFolder: Self.workFolder())
          if load == self.newest, self.textureID != nil { self.show(made) }
          result(nil)
        } catch {
          // Nobody waits for the picture of an older load.
          result(
            load == self.newest
              ? FlutterError(code: "failed", message: VideoExporter.describe(error), details: nil) : nil)
        }
      }
    case "play":
      let muted = arguments["muted"] as? Bool ?? false
      if !muted {
        // Heard also with the ring switch on silent, like every video app. A recording sets its own.
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        try? AVAudioSession.sharedInstance().setActive(true)
      }
      player?.isMuted = muted
      player?.play()
      result(nil)
    case "pause":
      player?.pause()
      result(nil)
    case "seek":
      target = at
      seek()
      result(nil)
    case "position":
      result(player.map { ["at": (target ?? $0.currentTime()).seconds, "ended": ended] as [String: Any] })
    case "size":
      let path = call.arguments as? String ?? ""
      Task { @MainActor in result(await Self.size(URL(fileURLWithPath: path))) }
    case "close":
      close()
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private static func workFolder() throws -> URL {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("preview")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    return folder
  }

  private func show(_ made: VideoComposer.Made) {
    let item = AVPlayerItem(asset: made.composition)
    #if targetEnvironment(simulator)
      // The iOS 27.1 simulator refuses every video composition, also Apple's own (error -12784),
      // so it only shows the clips. tool/preview_cases tests the real thing on a Mac.
    #else
      item.videoComposition = made.video
    #endif
    item.audioMix = made.mix
    item.audioTimePitchAlgorithm = .spectral
    let output = AVPlayerItemVideoOutput(pixelBufferAttributes: [
      kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
      kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any](),
      kCVPixelBufferMetalCompatibilityKey as String: true,
    ])
    item.add(output)
    // The last picture stays until the new video has one.
    lock.lock()
    self.output = output
    lock.unlock()

    ended = false
    seeking = false
    stopWatching()
    let center = NotificationCenter.default
    watchers = [
      center.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main) { [weak self] _ in
        self?.ended = true
      },
      item.observe(\.status) { [weak self] item, _ in
        DispatchQueue.main.async {
          guard let self, self.player?.currentItem === item else { return }
          if item.status == .failed {
            self.channel.invokeMethod("error", arguments: item.error.map(VideoExporter.describe) ?? "Unknown")
          } else {
            self.seek()
          }
        }
      },
    ]
    if let player {
      player.replaceCurrentItem(with: item)
    } else {
      player = AVPlayer(playerItem: item)
      player?.actionAtItemEnd = .pause
      // Files on the phone need no waiting.
      player?.automaticallyWaitsToMinimizeStalling = false
    }
  }

  /// A finger moves faster than a decoder, so places it already left are skipped.
  private func seek() {
    guard !seeking, let target, let player, let item = player.currentItem, item.status == .readyToPlay else { return }
    seeking = true
    ended = false
    player.seek(to: target, toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
      DispatchQueue.main.async {
        guard let self, self.player?.currentItem === item else { return }
        self.seeking = false
        if self.target == target { self.target = nil } else { self.seek() }
      }
    }
  }

  @objc private func tick() {
    guard let textureID, let output else { return }
    if output.hasNewPixelBuffer(forItemTime: output.itemTime(forHostTime: CACurrentMediaTime())) {
      textures.textureFrameAvailable(textureID)
    }
  }

  func copyPixelBuffer() -> Unmanaged<CVPixelBuffer>? {
    lock.lock()
    defer { lock.unlock() }
    if let output {
      let time = output.itemTime(forHostTime: CACurrentMediaTime())
      if output.hasNewPixelBuffer(forItemTime: time),
        let new = output.copyPixelBuffer(forItemTime: time, itemTimeForDisplay: nil)
      {
        picture = new
      }
    }
    return picture.map { Unmanaged.passRetained($0) }
  }

  /// Width and height of a video or photo as it is seen, after its rotation.
  private static func size(_ url: URL) async -> [Int]? {
    if let track = try? await AVURLAsset(url: url).loadTracks(withMediaType: .video).first,
      let (natural, transform) = try? await track.load(.naturalSize, .preferredTransform)
    {
      let box = CGRect(origin: .zero, size: natural).applying(transform)
      return [Int(box.width.rounded()), Int(box.height.rounded())]
    }
    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
      let p = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
      let width = p[kCGImagePropertyPixelWidth] as? Int, let height = p[kCGImagePropertyPixelHeight] as? Int
    else { return nil }
    return [width, height]
  }

  private func stopWatching() {
    for w in watchers {
      if let kvo = w as? NSKeyValueObservation { kvo.invalidate() } else { NotificationCenter.default.removeObserver(w) }
    }
    watchers = []
  }

  private func close() {
    newest += 1
    stopWatching()
    link?.invalidate()
    link = nil
    player?.pause()
    player?.replaceCurrentItem(with: nil)
    player = nil
    target = nil
    seeking = false
    lock.lock()
    output = nil
    picture = nil
    lock.unlock()
    if let textureID { textures.unregisterTexture(textureID) }
    textureID = nil
  }
}
