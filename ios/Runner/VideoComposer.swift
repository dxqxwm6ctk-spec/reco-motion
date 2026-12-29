import AVFoundation
import CoreImage

/// Turns what Dart's renderSpec describes into one composition: clips, layers, sound, filters,
/// transitions and text images. The exporter and the preview both use it, so they look the same.
enum VideoComposer {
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
  /// A clip over the main video. `at` is its place on the timeline.
  struct Layer {
    var clip: Clip
    let at: Double
    var place = Place()
    var length: Double { (clip.end - clip.start) / clip.speed }
  }
  /// x and y are the centre, from 0 to 1 with y pointing down. Rotation is in degrees, clockwise.
  struct Place {
    var x = 0.5
    var y = 0.5
    var scale = 1.0
    var rotation = 0.0
    var opacity = 1.0

    /// For a picture that is already fitted into the frame. Core Image has y pointing up.
    func transform(in size: CGSize) -> CGAffineTransform {
      CGAffineTransform(translationX: -size.width / 2, y: -size.height / 2)
        .concatenating(CGAffineTransform(scaleX: scale, y: scale))
        .concatenating(CGAffineTransform(rotationAngle: -rotation * .pi / 180))
        .concatenating(CGAffineTransform(translationX: size.width * x, y: size.height * (1 - y)))
    }
  }
  struct Transition { let kind: String; let start: Double; let cut: Double; let end: Double }
  struct Overlay { let url: URL; let start: Double; let end: Double }
  struct Spec {
    let size: CGSize
    let clips: [Clip]
    /// From the lowest to the highest.
    var layers: [Layer] = []
    var audio: [Audio] = []
    var overlays: [Overlay] = []
    var fill = false
    var transitions: [Transition] = []
  }
  struct Made {
    let composition: AVMutableComposition
    let video: AVMutableVideoComposition
    let mix: AVMutableAudioMix?
  }

  static func parse(_ a: [String: Any]) -> Spec? {
    guard let width = a["width"] as? Int,
      let height = a["height"] as? Int,
      let clips = a["clips"] as? [[String: Any]],
      let audio = a["audio"] as? [[String: Any]]
    else { return nil }
    func url(_ m: [String: Any]) -> URL { URL(fileURLWithPath: m["path"] as? String ?? "") }
    func number(_ m: [String: Any], _ key: String, _ missing: Double = 0) -> Double {
      (m[key] as? NSNumber)?.doubleValue ?? missing
    }
    func list(_ key: String) -> [[String: Any]] { a[key] as? [[String: Any]] ?? [] }
    func clip(_ m: [String: Any]) -> Clip {
      Clip(
        url: url(m), start: number(m, "start"), end: number(m, "end"),
        isImage: m["image"] as? Bool ?? false, speed: number(m, "speed", 1), volume: number(m, "volume", 1),
        matrix: (m["matrix"] as? [NSNumber])?.map(\.doubleValue))
    }
    return Spec(
      size: CGSize(width: width, height: height),
      clips: clips.map(clip),
      layers: list("layers").map {
        Layer(
          clip: clip($0), at: number($0, "at"),
          place: Place(
            x: number($0, "x", 0.5), y: number($0, "y", 0.5), scale: number($0, "scale", 1),
            rotation: number($0, "rotation"), opacity: number($0, "opacity", 1)))
      },
      audio: audio.map {
        Audio(
          url: url($0), start: number($0, "start"), duration: number($0, "duration"),
          from: number($0, "from"), volume: number($0, "volume", 1))
      },
      overlays: list("overlays").map { Overlay(url: url($0), start: number($0, "start"), end: number($0, "end")) },
      fill: a["fill"] as? Bool ?? false,
      transitions: list("transitions").map {
        Transition(
          kind: $0["kind"] as? String ?? "", start: number($0, "start"), cut: number($0, "cut"), end: number($0, "end"))
      })
  }

  fileprivate static func time(_ seconds: Double) -> CMTime {
    CMTime(seconds: seconds, preferredTimescale: 60_000)
  }

  /// The first sound track that can be decoded. Newer iPhones add a second, spatial one.
  fileprivate static func soundTrack(_ asset: AVURLAsset) async throws -> AVAssetTrack? {
    for track in try await asset.loadTracks(withMediaType: .audio) {
      if try await track.load(.isDecodable) { return track }
    }
    return nil
  }

  /// A video track with the sound of the same clips. Clips are added in the order of time.
  private final class Track {
    let video: AVMutableCompositionTrack
    private let composition: AVMutableComposition
    private var audio: AVMutableCompositionTrack?
    private var volumes: [(at: CMTime, volume: Double)] = []
    private(set) var end = CMTime.zero

    init(_ composition: AVMutableComposition) throws {
      guard let video = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid)
      else { throw VideoExporter.ExportError.noVideo }
      self.composition = composition
      self.video = video
    }

    /// Returns where the clip is on the timeline and how it is turned, or nil if nothing is left of it.
    /// With `blank`, that video is stretched under a photo, because a composition has no length without one.
    func add(_ clip: Clip, at wanted: CMTime, blank: AVURLAsset?) async throws -> (CMTimeRange, CGAffineTransform)? {
      let start = max(wanted, end)
      let asset = blank ?? AVURLAsset(url: clip.url)
      guard let source = try await asset.loadTracks(withMediaType: .video).first else {
        throw VideoExporter.ExportError.noVideo
      }
      let available = try await source.load(.timeRange)
      let range =
        blank == nil ? CMTimeRange(start: time(clip.start), end: time(clip.end)).intersection(available) : available
      guard range.duration > .zero else { return nil }
      try video.insertTimeRange(range, of: source, at: start)
      let speed = clip.speed > 0 ? clip.speed : 1
      var length = range.duration
      if blank != nil {
        length = time(clip.end - clip.start)
      } else if speed != 1 {
        length = CMTimeMultiplyByFloat64(range.duration, multiplier: 1 / speed)
      }
      if length != range.duration {
        video.scaleTimeRange(CMTimeRange(start: start, duration: range.duration), toDuration: length)
      }
      volumes.append((start, clip.volume))
      end = start + length

      if blank == nil, let sound = try await soundTrack(asset) {
        let soundRange = range.intersection(try await sound.load(.timeRange))
        if soundRange.duration > .zero {
          if audio == nil {
            audio = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
          }
          let late = CMTimeMultiplyByFloat64(soundRange.start - range.start, multiplier: 1 / speed)
          try audio?.insertTimeRange(soundRange, of: sound, at: start + late)
          if speed != 1 {
            audio?.scaleTimeRange(
              CMTimeRange(start: start + late, duration: soundRange.duration),
              toDuration: CMTimeMultiplyByFloat64(soundRange.duration, multiplier: 1 / speed))
          }
        }
      }
      return (CMTimeRange(start: start, duration: length), try await source.load(.preferredTransform))
    }

    /// Nil when nothing changes the volume.
    var mix: AVMutableAudioMixInputParameters? {
      guard let audio, volumes.contains(where: { $0.volume != 1 }) else { return nil }
      let parameters = AVMutableAudioMixInputParameters(track: audio)
      for v in volumes { parameters.setVolume(Float(v.volume), at: v.at) }
      return parameters
    }
  }

  /// `workFolder` gets a small helper file when there are photos.
  static func compose(_ spec: Spec, workFolder: URL) async throws -> Made {
    let composition = AVMutableComposition()
    let main = try Track(composition)
    var pieces: [(range: CMTimeRange, picture: Picture)] = []
    for clip in spec.clips {
      let photo = clip.isImage ? try loadPhoto(clip.url) : nil
      let blank = photo == nil ? nil : AVURLAsset(url: try await blankVideo(in: workFolder))
      guard let (range, transform) = try await main.add(clip, at: main.end, blank: blank) else { continue }
      pieces.append(
        (range, Picture(trackID: main.video.trackID, transform: transform, photo: photo, matrix: clip.matrix)))
    }
    guard !pieces.isEmpty else { throw VideoExporter.ExportError.noVideo }
    let whole = CMTimeRange(start: .zero, duration: main.end)

    // Videos that never overlap share a track, because each track needs a decoder. Photos need none.
    var lanes: [Track] = []
    var layers: [(order: Int, range: CMTimeRange, picture: Picture)] = []
    for (order, layer) in spec.layers.enumerated().sorted(by: { $0.element.at < $1.element.at }) {
      let start = time(layer.at)
      let clip = layer.clip
      if clip.isImage {
        let range = CMTimeRange(start: start, duration: time(layer.length))
        layers.append(
          (order, range, Picture(photo: try loadPhoto(clip.url), matrix: clip.matrix, place: layer.place)))
        continue
      }
      // Times are rounded, so a clip may seem to begin a moment before the last one ends.
      let lane: Track
      if let free = lanes.first(where: { $0.end <= start + time(0.001) }) {
        lane = free
      } else {
        lane = try Track(composition)
        lanes.append(lane)
      }
      guard let (range, transform) = try await lane.add(clip, at: start, blank: nil) else { continue }
      layers.append(
        (order, range, Picture(trackID: lane.video.trackID, transform: transform, matrix: clip.matrix, place: layer.place)))
    }

    let overlays = spec.overlays.compactMap { o -> (start: Double, end: Double, image: CIImage)? in
      CIImage(contentsOf: o.url).map { (o.start, o.end, $0) }
    }
    // One instruction for every stretch with the same pictures.
    var cuts = Set(pieces.map(\.range.start) + [whole.end])
    for l in layers {
      for t in [l.range.start, l.range.end] where t > .zero && t < whole.end { cuts.insert(t) }
    }
    let times = cuts.sorted()
    var instructions: [ComposeInstruction] = []
    for (start, end) in zip(times, times.dropFirst()) {
      guard let piece = pieces.last(where: { $0.range.start <= start }) else { continue }
      instructions.append(
        ComposeInstruction(
          timeRange: CMTimeRange(start: start, end: end),
          main: piece.picture,
          layers: layers.filter { $0.range.start <= start && $0.range.end >= end }.sorted { $0.order < $1.order }.map(\.picture),
          overlays: overlays,
          fill: spec.fill,
          transitions: spec.transitions))
    }

    var inputs = ([main] + lanes).compactMap(\.mix)
    for item in spec.audio {
      let asset = AVURLAsset(url: item.url)
      guard let source = try await soundTrack(asset) else { continue }
      let start = time(item.start)
      let length = min(time(item.duration), whole.end - start)
      let from = time(item.from)
      let range = CMTimeRange(start: from, duration: length).intersection(try await source.load(.timeRange))
      guard length > .zero, range.duration > .zero,
        let track = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
      else { continue }
      try track.insertTimeRange(range, of: source, at: start + (range.start - from))
      if item.volume != 1 {
        let parameters = AVMutableAudioMixInputParameters(track: track)
        parameters.setVolume(Float(item.volume), at: .zero)
        inputs.append(parameters)
      }
    }

    let video = AVMutableVideoComposition()
    video.customVideoCompositorClass = FrameCompositor.self
    video.renderSize = spec.size
    video.frameDuration = CMTime(value: 1, timescale: 30)
    video.instructions = instructions
    // SDR output; AVFoundation converts HDR sources.
    video.colorPrimaries = AVVideoColorPrimaries_ITU_R_709_2
    video.colorTransferFunction = AVVideoTransferFunction_ITU_R_709_2
    video.colorYCbCrMatrix = AVVideoYCbCrMatrix_ITU_R_709_2

    var mix: AVMutableAudioMix?
    if !inputs.isEmpty {
      mix = AVMutableAudioMix()
      mix?.inputParameters = inputs
    }
    return Made(composition: composition, video: video, mix: mix)
  }

  private static func loadPhoto(_ url: URL) throws -> CIImage {
    guard let photo = CIImage(contentsOf: url) else { throw VideoExporter.ExportError.noVideo }
    return photo
  }

  /// One second of black, stretched under photos.
  private static func blankVideo(in folder: URL) async throws -> URL {
    let made = folder.appendingPathComponent("blank.mp4")
    if FileManager.default.fileExists(atPath: made.path) { return made }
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
    guard writer.startWriting() else { throw writer.error ?? VideoExporter.ExportError.noVideo }
    writer.startSession(atSourceTime: .zero)
    for i in 0..<30 {
      while !input.isReadyForMoreMediaData {
        if writer.status != .writing { throw writer.error ?? VideoExporter.ExportError.noVideo }
        try await Task.sleep(nanoseconds: 2_000_000)
      }
      var buffer: CVPixelBuffer?
      if let pool = adaptor.pixelBufferPool { CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer) }
      guard let buffer else { throw VideoExporter.ExportError.noVideo }
      CVPixelBufferLockBaseAddress(buffer, [])
      if let base = CVPixelBufferGetBaseAddress(buffer) { memset(base, 0, CVPixelBufferGetDataSize(buffer)) }
      CVPixelBufferUnlockBaseAddress(buffer, [])
      if !adaptor.append(buffer, withPresentationTime: CMTime(value: Int64(i), timescale: 30)) {
        throw writer.error ?? VideoExporter.ExportError.noVideo
      }
    }
    input.markAsFinished()
    writer.endSession(atSourceTime: CMTime(value: 1, timescale: 1))
    await writer.finishWriting()
    guard writer.status == .completed else { throw writer.error ?? VideoExporter.ExportError.noVideo }
    // Another run may have made it in the meantime.
    try? FileManager.default.moveItem(at: url, to: made)
    return FileManager.default.fileExists(atPath: made.path) ? made : url
  }
}

/// One clip or layer in a frame.
struct Picture {
  var trackID = kCMPersistentTrackID_Invalid
  var transform = CGAffineTransform.identity
  /// Shown instead of the video track.
  var photo: CIImage?
  var matrix: [Double]?
  /// Nil for the main video, which covers the frame.
  var place: VideoComposer.Place?
}

/// What to draw while the same pictures are visible.
final class ComposeInstruction: NSObject, AVVideoCompositionInstructionProtocol {
  let timeRange: CMTimeRange
  let enablePostProcessing = false
  let containsTweening = true
  let requiredSourceTrackIDs: [NSValue]?
  let passthroughTrackID = kCMPersistentTrackID_Invalid

  let main: Picture
  let layers: [Picture]
  let overlays: [(start: Double, end: Double, image: CIImage)]
  let fill: Bool
  let transitions: [VideoComposer.Transition]

  init(
    timeRange: CMTimeRange, main: Picture, layers: [Picture],
    overlays: [(start: Double, end: Double, image: CIImage)], fill: Bool, transitions: [VideoComposer.Transition]
  ) {
    self.timeRange = timeRange
    self.main = main
    self.layers = layers
    self.overlays = overlays
    self.fill = fill
    self.transitions = transitions
    requiredSourceTrackIDs = [NSNumber(value: main.trackID)] + layers.filter { $0.photo == nil }.map { NSNumber(value: $0.trackID) }
  }
}

/// Draws the clip, the layers over it, the transition and the text.
final class FrameCompositor: NSObject, AVVideoCompositing {
  let sourcePixelBufferAttributes: [String: Any]? = [
    kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
  ]
  let requiredPixelBufferAttributesForRenderContext: [String: Any] = [
    kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
  ]
  private static let bt709 = CGColorSpace(name: CGColorSpace.itur_709)!
  /// Works on the colours as they are stored, not on amounts of light, so that see-through layers,
  /// fades and filters look the same as on Android.
  private let context = CIContext(options: [.cacheIntermediates: false, .workingColorSpace: FrameCompositor.bt709])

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

    for picture in [instruction.main] + instruction.layers {
      if let drawn = Self.draw(picture, request, size: size, fill: instruction.fill) {
        image = drawn.composited(over: image)
      }
    }
    let now = request.compositionTime.seconds
    image = Self.transition(image.cropped(to: frame), instruction.transitions, at: now, in: frame)
    if let text = instruction.overlays.first(where: { now >= $0.start && now < $0.end }) {
      image = text.image.composited(over: image)
    }
    context.render(
      image.cropped(to: frame), to: output, bounds: frame, colorSpace: Self.bt709)
    request.finish(withComposedVideoFrame: output)
  }

  private static func draw(
    _ picture: Picture, _ request: AVAsynchronousVideoCompositionRequest, size: CGSize, fill: Bool
  ) -> CIImage? {
    var image: CIImage
    if let photo = picture.photo {
      image = photo
    } else if let buffer = request.sourceFrame(byTrackID: picture.trackID) {
      // The composition asks for BT.709. Said again here, because Core Image takes a video that
      // does not name its colours for sRGB and makes it brighter.
      image = CIImage(cvPixelBuffer: buffer, options: [.colorSpace: Self.bt709])
    } else {
      return nil
    }
    if let matrix = picture.matrix { image = color(image, matrix) }
    image = fit(image, picture.transform, into: size, fill: fill && picture.place == nil)
    guard let place = picture.place else { return image }
    image = image.transformed(by: place.transform(in: size))
    if place.opacity < 1 {
      image = image.applyingFilter("CIColorMatrix", parameters: ["inputAVector": CIVector(x: 0, y: 0, z: 0, w: place.opacity)])
    }
    return image
  }

  /// Rows of red, green, blue and offset.
  static func color(_ image: CIImage, _ m: [Double]) -> CIImage {
    guard m.count == 12 else { return image }
    func row(_ i: Int) -> CIVector { CIVector(x: m[i * 4], y: m[i * 4 + 1], z: m[i * 4 + 2], w: 0) }
    return image
      .applyingFilter(
        "CIColorMatrix",
        parameters: [
          "inputRVector": row(0), "inputGVector": row(1), "inputBVector": row(2),
          "inputBiasVector": CIVector(x: m[3], y: m[7], z: m[11], w: 0),
        ])
      .applyingFilter("CIColorClamp")
  }

  /// The same formulas as VideoComposer on Android.
  static func transition(
    _ image: CIImage, _ transitions: [VideoComposer.Transition], at now: Double, in frame: CGRect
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
