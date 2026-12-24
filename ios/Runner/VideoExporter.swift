import AVFoundation
import CoreImage
import Flutter
import Photos

#if canImport(UIKit)
  import UIKit
#endif

/// Joins clips, mixes audio, draws text images on top and saves the MP4 to Photos.
final class VideoExporter {
  struct Clip { let url: URL; let start: Double; let end: Double }
  struct Audio { let url: URL; let start: Double; let duration: Double }
  struct Overlay { let url: URL; let start: Double; let end: Double }
  struct Job {
    let output: URL
    let size: CGSize
    let clips: [Clip]
    let audio: [Audio]
    let overlays: [Overlay]
  }

  enum ExportError: LocalizedError {
    case badArguments, noVideo, cancelled, photosDenied

    var errorDescription: String? {
      switch self {
      case .badArguments: return "Bad arguments"
      case .noVideo: return "No video track"
      case .cancelled: return "Cancelled"
      case .photosDenied: return "No permission to add to Photos"
      }
    }
  }

  private let channel: FlutterMethodChannel
  private var session: AVAssetExportSession?
  private var running = false
  private var cancelled = false

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "recomotion/export", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in self?.handle(call, result) }
  }

  private func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    switch call.method {
    case "export":
      guard !running else {
        result(FlutterError(code: "busy", message: "An export is already running", details: nil))
        return
      }
      guard let job = Self.parse(call.arguments) else {
        result(FlutterError(code: "failed", message: "Bad arguments", details: nil))
        return
      }
      running = true
      cancelled = false
      keepAwake(true)
      Task { @MainActor in
        do {
          let session = try await Self.makeSession(job)
          self.session = session
          if self.cancelled { throw ExportError.cancelled }
          try await Self.run(session)
          try await Self.saveToPhotos(job.output)
          self.end()
          result(nil)
        } catch {
          var code = self.cancelled ? "cancelled" : "failed"
          if case ExportError.photosDenied = error { code = "photosDenied" }
          self.end()
          result(FlutterError(code: code, message: Self.describe(error), details: nil))
        }
      }
    case "progress":
      result(session.map { Double($0.progress) })
    case "cancel":
      cancelled = true
      session?.cancelExport()
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  /// The error and what caused it, with codes, because AVFoundation's text alone says very little.
  static func describe(_ error: Error) -> String {
    if let known = error as? ExportError { return known.localizedDescription }
    var parts: [String] = []
    var next: NSError? = error as NSError
    while let e = next {
      parts.append("\(e.domain) \(e.code)")
      next = e.userInfo[NSUnderlyingErrorKey] as? NSError
    }
    return "\(error.localizedDescription) (\(parts.joined(separator: ", ")))"
  }

  private func end() {
    session = nil
    running = false
    keepAwake(false)
  }

  #if canImport(UIKit)
    private var background = UIBackgroundTaskIdentifier.invalid

    /// iOS stops an export when the screen locks or the app is left, so the screen stays on,
    /// and a short stay in the background is allowed.
    private func keepAwake(_ on: Bool) {
      UIApplication.shared.isIdleTimerDisabled = on
      if background != .invalid {
        UIApplication.shared.endBackgroundTask(background)
        background = .invalid
      }
      guard on else { return }
      background = UIApplication.shared.beginBackgroundTask { [weak self] in
        guard let self, self.background != .invalid else { return }
        UIApplication.shared.endBackgroundTask(self.background)
        self.background = .invalid
      }
    }
  #else
    private func keepAwake(_ on: Bool) {}
  #endif

  /// The first sound track that can be decoded. Newer iPhones add a second, spatial one.
  private static func soundTrack(_ asset: AVURLAsset) async throws -> AVAssetTrack? {
    for track in try await asset.loadTracks(withMediaType: .audio) {
      if try await track.load(.isDecodable) { return track }
    }
    return nil
  }

  private static func parse(_ arguments: Any?) -> Job? {
    guard let a = arguments as? [String: Any],
      let output = a["output"] as? String,
      let width = a["width"] as? Int,
      let height = a["height"] as? Int,
      let clips = a["clips"] as? [[String: Any]],
      let audio = a["audio"] as? [[String: Any]],
      let overlays = a["overlays"] as? [[String: Any]]
    else { return nil }
    func url(_ m: [String: Any]) -> URL { URL(fileURLWithPath: m["path"] as? String ?? "") }
    func number(_ m: [String: Any], _ key: String) -> Double { (m[key] as? NSNumber)?.doubleValue ?? 0 }
    return Job(
      output: URL(fileURLWithPath: output),
      size: CGSize(width: width, height: height),
      clips: clips.map { Clip(url: url($0), start: number($0, "start"), end: number($0, "end")) },
      audio: audio.map { Audio(url: url($0), start: number($0, "start"), duration: number($0, "duration")) },
      overlays: overlays.map { Overlay(url: url($0), start: number($0, "start"), end: number($0, "end")) }
    )
  }

  private static func time(_ seconds: Double) -> CMTime {
    CMTime(seconds: seconds, preferredTimescale: 60_000)
  }

  static func makeSession(_ job: Job) async throws -> AVAssetExportSession {
    let composition = AVMutableComposition()
    guard let videoTrack = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid)
    else { throw ExportError.noVideo }
    var clipAudio: AVMutableCompositionTrack?

    let overlays = job.overlays.compactMap { o -> (start: Double, end: Double, image: CIImage)? in
      CIImage(contentsOf: o.url).map { (o.start, o.end, $0) }
    }

    var instructions: [ComposeInstruction] = []
    var cursor = CMTime.zero
    for clip in job.clips {
      let asset = AVURLAsset(url: clip.url)
      guard let source = try await asset.loadTracks(withMediaType: .video).first else { throw ExportError.noVideo }
      let available = try await source.load(.timeRange)
      let wanted = CMTimeRange(start: time(clip.start), end: time(clip.end))
      let range = wanted.intersection(available)
      guard range.duration > .zero else { continue }
      try videoTrack.insertTimeRange(range, of: source, at: cursor)

      if let sound = try await soundTrack(asset) {
        let soundRange = range.intersection(try await sound.load(.timeRange))
        if soundRange.duration > .zero {
          if clipAudio == nil {
            clipAudio = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
          }
          try clipAudio?.insertTimeRange(soundRange, of: sound, at: cursor + (soundRange.start - range.start))
        }
      }

      instructions.append(
        ComposeInstruction(
          timeRange: CMTimeRange(start: cursor, duration: range.duration),
          trackID: videoTrack.trackID,
          transform: try await source.load(.preferredTransform),
          overlays: overlays))
      cursor = cursor + range.duration
    }
    guard !instructions.isEmpty else { throw ExportError.noVideo }

    for item in job.audio {
      let asset = AVURLAsset(url: item.url)
      guard let source = try await soundTrack(asset) else { continue }
      let start = time(item.start)
      let length = min(time(item.duration), cursor - start)
      let range = CMTimeRange(start: .zero, duration: length).intersection(try await source.load(.timeRange))
      guard length > .zero, range.duration > .zero,
        let track = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
      else { continue }
      try track.insertTimeRange(range, of: source, at: start + range.start)
    }

    let video = AVMutableVideoComposition()
    video.customVideoCompositorClass = FrameCompositor.self
    video.renderSize = job.size
    video.frameDuration = CMTime(value: 1, timescale: 30)
    video.instructions = instructions
    // SDR output; AVFoundation converts HDR sources.
    video.colorPrimaries = AVVideoColorPrimaries_ITU_R_709_2
    video.colorTransferFunction = AVVideoTransferFunction_ITU_R_709_2
    video.colorYCbCrMatrix = AVVideoYCbCrMatrix_ITU_R_709_2

    guard let session = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetHighestQuality)
    else { throw ExportError.noVideo }
    session.outputURL = job.output
    session.outputFileType = .mp4
    session.shouldOptimizeForNetworkUse = true
    session.videoComposition = video
    return session
  }

  static func run(_ session: AVAssetExportSession) async throws {
    await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
      session.exportAsynchronously { done.resume() }
    }
    if session.status != .completed { throw session.error ?? ExportError.cancelled }
  }

  private static func saveToPhotos(_ url: URL) async throws {
    let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
    guard status == .authorized || status == .limited else { throw ExportError.photosDenied }
    try await PHPhotoLibrary.shared().performChanges {
      PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: url)
    }
  }
}

/// What to draw during one clip.
final class ComposeInstruction: NSObject, AVVideoCompositionInstructionProtocol {
  let timeRange: CMTimeRange
  let enablePostProcessing = false
  let containsTweening = true
  let requiredSourceTrackIDs: [NSValue]?
  let passthroughTrackID = kCMPersistentTrackID_Invalid

  let trackID: CMPersistentTrackID
  let transform: CGAffineTransform
  let overlays: [(start: Double, end: Double, image: CIImage)]

  init(
    timeRange: CMTimeRange, trackID: CMPersistentTrackID, transform: CGAffineTransform,
    overlays: [(start: Double, end: Double, image: CIImage)]
  ) {
    self.timeRange = timeRange
    self.trackID = trackID
    self.transform = transform
    self.overlays = overlays
    requiredSourceTrackIDs = [NSNumber(value: trackID)]
  }
}

/// Fits each source frame into the output frame and puts the text on top.
final class FrameCompositor: NSObject, AVVideoCompositing {
  let sourcePixelBufferAttributes: [String: Any]? = [
    kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
  ]
  let requiredPixelBufferAttributesForRenderContext: [String: Any] = [
    kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
  ]
  private let context = CIContext(options: [.cacheIntermediates: false])

  func renderContextChanged(_ newRenderContext: AVVideoCompositionRenderContext) {}

  func startRequest(_ request: AVAsynchronousVideoCompositionRequest) {
    guard let instruction = request.videoCompositionInstruction as? ComposeInstruction,
      let output = request.renderContext.newPixelBuffer()
    else {
      request.finish(with: VideoExporter.ExportError.noVideo)
      return
    }
    let size = request.renderContext.size
    let frame = CGRect(origin: .zero, size: size)
    var image = CIImage(color: .black).cropped(to: frame)

    if let buffer = request.sourceFrame(byTrackID: instruction.trackID) {
      image = Self.fit(CIImage(cvPixelBuffer: buffer), instruction.transform, into: size).composited(over: image)
    }
    let now = request.compositionTime.seconds
    if let text = instruction.overlays.first(where: { now >= $0.start && now < $0.end }) {
      image = text.image.composited(over: image)
    }
    context.render(
      image.cropped(to: frame), to: output, bounds: frame, colorSpace: CGColorSpace(name: CGColorSpace.itur_709))
    request.finish(withComposedVideoFrame: output)
  }

  /// Applies the track's rotation, then scales and centres the frame.
  /// Track transforms have y pointing down, Core Image has y pointing up.
  static func fit(_ image: CIImage, _ transform: CGAffineTransform, into size: CGSize) -> CIImage {
    let flip = CGAffineTransform(scaleX: 1, y: -1)
    let turned = image.transformed(by: flip.concatenating(transform).concatenating(flip))
    let box = turned.extent
    let scale = min(size.width / box.width, size.height / box.height)
    return turned
      .transformed(by: CGAffineTransform(translationX: -box.minX, y: -box.minY))
      .transformed(by: CGAffineTransform(scaleX: scale, y: scale))
      .transformed(
        by: CGAffineTransform(
          translationX: (size.width - box.width * scale) / 2, y: (size.height - box.height * scale) / 2))
  }
}
