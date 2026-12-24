import AVFoundation
import CoreImage
import Flutter
import Photos

#if canImport(UIKit)
  import UIKit
#endif

/// Joins clips, mixes audio, draws text images on top and saves the MP4 to Photos.
final class VideoExporter {
  struct Clip {
    let url: URL
    let start: Double
    let end: Double
    var isImage = false
    var speed = 1.0
    var volume = 1.0
    /// Rows of red, green, blue and offset.
    var matrix: [Double]?
  }
  struct Audio {
    let url: URL
    let start: Double
    let duration: Double
    var from = 0.0
    var volume = 1.0
  }
  struct Transition { let kind: String; let start: Double; let cut: Double; let end: Double }
  struct Overlay { let url: URL; let start: Double; let end: Double }
  struct Job {
    let output: URL
    let size: CGSize
    let clips: [Clip]
    let audio: [Audio]
    let overlays: [Overlay]
    var fill = false
    var transitions: [Transition] = []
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
    case "keepAwake":
      if !running { keepAwake(call.arguments as? Bool ?? false) }
      result(nil)
    case "keepOutOfBackup":
      // Files that can be downloaded again do not belong in the user's iCloud backup.
      var url = URL(fileURLWithPath: call.arguments as? String ?? "")
      var values = URLResourceValues()
      values.isExcludedFromBackup = true
      try? url.setResourceValues(values)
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
    func number(_ m: [String: Any], _ key: String, _ missing: Double = 0) -> Double {
      (m[key] as? NSNumber)?.doubleValue ?? missing
    }
    return Job(
      output: URL(fileURLWithPath: output),
      size: CGSize(width: width, height: height),
      clips: clips.map {
        Clip(
          url: url($0), start: number($0, "start"), end: number($0, "end"),
          isImage: $0["image"] as? Bool ?? false, speed: number($0, "speed", 1), volume: number($0, "volume", 1),
          matrix: ($0["matrix"] as? [NSNumber])?.map(\.doubleValue))
      },
      audio: audio.map {
        Audio(
          url: url($0), start: number($0, "start"), duration: number($0, "duration"),
          from: number($0, "from"), volume: number($0, "volume", 1))
      },
      overlays: overlays.map { Overlay(url: url($0), start: number($0, "start"), end: number($0, "end")) },
      fill: a["fill"] as? Bool ?? false,
      transitions: (a["transitions"] as? [[String: Any]] ?? []).map {
        Transition(
          kind: $0["kind"] as? String ?? "", start: number($0, "start"), cut: number($0, "cut"), end: number($0, "end"))
      }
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
    var clipVolumes: [(at: CMTime, volume: Double)] = []
    var mix: [AVMutableAudioMixInputParameters] = []
    var blank: AVURLAsset?
    var cursor = CMTime.zero
    for clip in job.clips {
      var photo: CIImage?
      if clip.isImage {
        photo = CIImage(contentsOf: clip.url)
        if photo == nil { throw ExportError.noVideo }
        if blank == nil {
          blank = AVURLAsset(url: try await blankVideo(in: job.output.deletingLastPathComponent()))
        }
      }
      // A photo needs a video under it, because a composition has no length without one.
      let asset = photo == nil ? AVURLAsset(url: clip.url) : blank!
      guard let source = try await asset.loadTracks(withMediaType: .video).first else { throw ExportError.noVideo }
      let available = try await source.load(.timeRange)
      let wanted = photo == nil ? CMTimeRange(start: time(clip.start), end: time(clip.end)) : available
      let range = wanted.intersection(available)
      guard range.duration > .zero else { continue }
      try videoTrack.insertTimeRange(range, of: source, at: cursor)
      let speed = clip.speed > 0 ? clip.speed : 1
      var length = range.duration
      if photo != nil {
        length = time(clip.end - clip.start)
      } else if speed != 1 {
        length = CMTimeMultiplyByFloat64(range.duration, multiplier: 1 / speed)
      }
      if length != range.duration {
        videoTrack.scaleTimeRange(CMTimeRange(start: cursor, duration: range.duration), toDuration: length)
      }
      clipVolumes.append((cursor, clip.volume))

      if photo == nil, let sound = try await soundTrack(asset) {
        let soundRange = range.intersection(try await sound.load(.timeRange))
        if soundRange.duration > .zero {
          if clipAudio == nil {
            clipAudio = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
          }
          let late = CMTimeMultiplyByFloat64(soundRange.start - range.start, multiplier: 1 / speed)
          try clipAudio?.insertTimeRange(soundRange, of: sound, at: cursor + late)
          if speed != 1 {
            clipAudio?.scaleTimeRange(
              CMTimeRange(start: cursor + late, duration: soundRange.duration),
              toDuration: CMTimeMultiplyByFloat64(soundRange.duration, multiplier: 1 / speed))
          }
        }
      }

      instructions.append(
        ComposeInstruction(
          timeRange: CMTimeRange(start: cursor, duration: length),
          trackID: videoTrack.trackID,
          transform: try await source.load(.preferredTransform),
          overlays: overlays,
          photo: photo,
          matrix: clip.matrix,
          fill: job.fill,
          transitions: job.transitions))
      cursor = cursor + length
    }
    guard !instructions.isEmpty else { throw ExportError.noVideo }
    if let clipAudio, clipVolumes.contains(where: { $0.volume != 1 }) {
      let parameters = AVMutableAudioMixInputParameters(track: clipAudio)
      for v in clipVolumes { parameters.setVolume(Float(v.volume), at: v.at) }
      mix.append(parameters)
    }

    for item in job.audio {
      let asset = AVURLAsset(url: item.url)
      guard let source = try await soundTrack(asset) else { continue }
      let start = time(item.start)
      let length = min(time(item.duration), cursor - start)
      let from = time(item.from)
      let range = CMTimeRange(start: from, duration: length).intersection(try await source.load(.timeRange))
      guard length > .zero, range.duration > .zero,
        let track = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
      else { continue }
      try track.insertTimeRange(range, of: source, at: start + (range.start - from))
      if item.volume != 1 {
        let parameters = AVMutableAudioMixInputParameters(track: track)
        parameters.setVolume(Float(item.volume), at: .zero)
        mix.append(parameters)
      }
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
    session.audioTimePitchAlgorithm = .spectral
    if !mix.isEmpty {
      let audioMix = AVMutableAudioMix()
      audioMix.inputParameters = mix
      session.audioMix = audioMix
    }
    return session
  }

  /// One second of black, stretched under photos.
  private static func blankVideo(in folder: URL) async throws -> URL {
    let url = folder.appendingPathComponent("blank-\(UUID().uuidString).mp4")
    let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
    let side = 128
    let input = AVAssetWriterInput(
      mediaType: .video,
      outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: side, AVVideoHeightKey: side])
    let adaptor = AVAssetWriterInputPixelBufferAdaptor(
      assetWriterInput: input,
      sourcePixelBufferAttributes: [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        kCVPixelBufferWidthKey as String: side,
        kCVPixelBufferHeightKey as String: side,
        kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any](),
      ])
    writer.add(input)
    guard writer.startWriting() else { throw writer.error ?? ExportError.noVideo }
    writer.startSession(atSourceTime: .zero)
    for i in 0..<30 {
      while !input.isReadyForMoreMediaData {
        if writer.status != .writing { throw writer.error ?? ExportError.noVideo }
        try await Task.sleep(nanoseconds: 2_000_000)
      }
      var buffer: CVPixelBuffer?
      if let pool = adaptor.pixelBufferPool { CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer) }
      guard let buffer else { throw ExportError.noVideo }
      CVPixelBufferLockBaseAddress(buffer, [])
      if let base = CVPixelBufferGetBaseAddress(buffer) { memset(base, 0, CVPixelBufferGetDataSize(buffer)) }
      CVPixelBufferUnlockBaseAddress(buffer, [])
      if !adaptor.append(buffer, withPresentationTime: CMTime(value: Int64(i), timescale: 30)) {
        throw writer.error ?? ExportError.noVideo
      }
    }
    input.markAsFinished()
    writer.endSession(atSourceTime: CMTime(value: 1, timescale: 1))
    await writer.finishWriting()
    guard writer.status == .completed else { throw writer.error ?? ExportError.noVideo }
    return url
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
  /// Shown instead of the video track.
  let photo: CIImage?
  let matrix: [Double]?
  let fill: Bool
  let transitions: [VideoExporter.Transition]

  init(
    timeRange: CMTimeRange, trackID: CMPersistentTrackID, transform: CGAffineTransform,
    overlays: [(start: Double, end: Double, image: CIImage)], photo: CIImage?, matrix: [Double]?, fill: Bool,
    transitions: [VideoExporter.Transition]
  ) {
    self.timeRange = timeRange
    self.trackID = trackID
    self.transform = transform
    self.overlays = overlays
    self.photo = photo
    self.matrix = matrix
    self.fill = fill
    self.transitions = transitions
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

    var picture: CIImage?
    if let photo = instruction.photo {
      picture = Self.fit(photo, .identity, into: size, fill: instruction.fill)
    } else if let buffer = request.sourceFrame(byTrackID: instruction.trackID) {
      picture = Self.fit(CIImage(cvPixelBuffer: buffer), instruction.transform, into: size, fill: instruction.fill)
    }
    if let picture {
      image = (instruction.matrix.map { Self.color(picture, $0) } ?? picture).composited(over: image)
    }
    let now = request.compositionTime.seconds
    image = Self.transition(image.cropped(to: frame), instruction.transitions, at: now, in: frame)
    if let text = instruction.overlays.first(where: { now >= $0.start && now < $0.end }) {
      image = text.image.composited(over: image)
    }
    context.render(
      image.cropped(to: frame), to: output, bounds: frame, colorSpace: CGColorSpace(name: CGColorSpace.itur_709))
    request.finish(withComposedVideoFrame: output)
  }

  /// Rows of red, green, blue and offset, on the same (not linear) colours the preview uses.
  static func color(_ image: CIImage, _ m: [Double]) -> CIImage {
    guard m.count == 12 else { return image }
    func row(_ i: Int) -> CIVector { CIVector(x: m[i * 4], y: m[i * 4 + 1], z: m[i * 4 + 2], w: 0) }
    return image
      .applyingFilter("CILinearToSRGBToneCurve")
      .applyingFilter(
        "CIColorMatrix",
        parameters: [
          "inputRVector": row(0), "inputGVector": row(1), "inputBVector": row(2),
          "inputBiasVector": CIVector(x: m[3], y: m[7], z: m[11], w: 0),
        ])
      .applyingFilter("CIColorClamp")
      .applyingFilter("CISRGBToneCurveToLinear")
  }

  /// The same formulas as TransitionSpan in Dart.
  static func transition(
    _ image: CIImage, _ transitions: [VideoExporter.Transition], at now: Double, in frame: CGRect
  ) -> CIImage {
    guard let t = transitions.first(where: { now > $0.start && now < $0.end }) else { return image }
    let amount = now < t.cut ? (now - t.start) / (t.cut - t.start) : (t.end - now) / (t.end - t.cut)
    switch t.kind {
    case "zoom":
      let scale = 1 + 0.5 * amount * amount
      return image
        .transformed(by: CGAffineTransform(translationX: -frame.midX, y: -frame.midY))
        .transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        .transformed(by: CGAffineTransform(translationX: frame.midX, y: frame.midY))
    case "fade", "flash":
      let keep = 1 - amount
      let white = t.kind == "flash" ? amount : 0
      return color(image, [keep, 0, 0, white, 0, keep, 0, white, 0, 0, keep, white])
    default:
      return image
    }
  }

  /// Applies the track's rotation, then scales and centres the frame.
  /// Track transforms have y pointing down, Core Image has y pointing up.
  static func fit(_ image: CIImage, _ transform: CGAffineTransform, into size: CGSize, fill: Bool = false) -> CIImage {
    let flip = CGAffineTransform(scaleX: 1, y: -1)
    let turned = image.transformed(by: flip.concatenating(transform).concatenating(flip))
    let box = turned.extent
    let scales = (size.width / box.width, size.height / box.height)
    let scale = fill ? max(scales.0, scales.1) : min(scales.0, scales.1)
    return turned
      .transformed(by: CGAffineTransform(translationX: -box.minX, y: -box.minY))
      .transformed(by: CGAffineTransform(scaleX: scale, y: scale))
      .transformed(
        by: CGAffineTransform(
          translationX: (size.width - box.width * scale) / 2, y: (size.height - box.height * scale) / 2))
  }
}
