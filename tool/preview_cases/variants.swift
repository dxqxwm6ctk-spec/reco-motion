import AVFoundation
import CoreImage

// Which part of a video composition does a player refuse? Each variant changes one thing.
class Plain: NSObject, AVVideoCompositing {
  var sourcePixelBufferAttributes: [String: Any]? { [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA] }
  var requiredPixelBufferAttributesForRenderContext: [String: Any] { [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA] }
  func renderContextChanged(_ newRenderContext: AVVideoCompositionRenderContext) {}
  func startRequest(_ request: AVAsynchronousVideoCompositionRequest) {
    let id = request.sourceTrackIDs.first!.int32Value
    if let b = request.sourceFrame(byTrackID: id) { request.finish(withComposedVideoFrame: b) } else { request.finishCancelledRequest() }
  }
}
final class Surfaces: Plain {
  private func with(_ format: OSType) -> [String: Any] {
    [kCVPixelBufferPixelFormatTypeKey as String: format, kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any](),
     kCVPixelBufferMetalCompatibilityKey as String: true]
  }
  override var sourcePixelBufferAttributes: [String: Any]? { with(kCVPixelFormatType_32BGRA) }
  override var requiredPixelBufferAttributesForRenderContext: [String: Any] { with(kCVPixelFormatType_32BGRA) }
}
final class Planes: Plain {
  override var sourcePixelBufferAttributes: [String: Any]? { [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange] }
  override var requiredPixelBufferAttributesForRenderContext: [String: Any] { [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange] }
}

@MainActor func variants(_ raw: [String: Any]) async throws {
  let made = try await VideoComposer.compose(VideoComposer.parse(raw)!, workFolder: FileManager.default.temporaryDirectory)
  let track = try await made.composition.loadTracks(withMediaType: .video)[0]
  let whole = CMTimeRange(start: .zero, duration: made.composition.duration)

  func ours(_ change: (AVMutableVideoComposition) -> Void) -> AVVideoComposition {
    let v = made.video.mutableCopy() as! AVMutableVideoComposition
    change(v)
    return v
  }
  func noColor(_ v: AVMutableVideoComposition) {
    v.colorPrimaries = nil
    v.colorTransferFunction = nil
    v.colorYCbCrMatrix = nil
  }
  func apples(_ v: AVMutableVideoComposition) {
    v.customVideoCompositorClass = nil
    let i = AVMutableVideoCompositionInstruction()
    i.timeRange = whole
    i.layerInstructions = [AVMutableVideoCompositionLayerInstruction(assetTrack: track)]
    v.instructions = [i]
  }
  let source = try await test("no composition", made.composition, nil)
  let app = try await test("as in the app", made.composition, ours { _ in })
  #if !targetEnvironment(simulator)
    let far = zip(source ?? [], app ?? [255, 255, 255]).map { abs($0 - $1) }.max() ?? 255
    check("our drawing keeps the colours", far <= 6, "\(source ?? []) and \(app ?? [])")
  #endif
  try await test("without colours", made.composition, ours(noColor))
  try await test("Apple's compositor", made.composition, ours(apples))
  try await test("Apple's, without colours", made.composition, ours { apples($0); noColor($0) })
  try await test("plain compositor", made.composition, ours { $0.customVideoCompositorClass = Plain.self })
  try await test("plain, without colours", made.composition, ours { $0.customVideoCompositorClass = Plain.self; noColor($0) })
  try await test("plain with surfaces", made.composition, ours { $0.customVideoCompositorClass = Surfaces.self; noColor($0) })
  try await test("plain in 420v", made.composition, ours { $0.customVideoCompositorClass = Planes.self; noColor($0) })
  try await test("plain in 420v, colours", made.composition, ours { $0.customVideoCompositorClass = Planes.self })
  let filtered = try await AVMutableVideoComposition.videoComposition(with: made.composition) { r in
    r.finish(with: r.sourceImage, context: nil)
  }
  try await test("Core Image handler", made.composition, filtered)
}

@discardableResult
@MainActor private func test(_ name: String, _ asset: AVAsset, _ video: AVVideoComposition?) async throws -> [Int]? {
  let item = AVPlayerItem(asset: asset)
  item.videoComposition = video
  let output = AVPlayerItemVideoOutput(pixelBufferAttributes: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA])
  item.add(output)
  let player = AVPlayer(playerItem: item)
  let began = Date()
  while item.status == .unknown, Date().timeIntervalSince(began) < 5 { await wait(0.02) }
  var picture: CVPixelBuffer?
  if item.status == .readyToPlay {
    // Not awaited: a player without a picture never answers.
    player.seek(to: CMTime(seconds: 1, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero) { _ in }
    while picture == nil, item.status != .failed, Date().timeIntervalSince(began) < 5 {
      picture = output.copyPixelBuffer(forItemTime: item.currentTime(), itemTimeForDisplay: nil)
      await wait(0.02)
    }
  }
  let code = ((item.error as NSError?)?.userInfo[NSUnderlyingErrorKey] as? NSError)?.code
  print("   variant \(name): \(picture == nil ? "NO PICTURE" : "picture \(color(picture, 0.5, 0.05)!)") status \(item.status.rawValue) error \(code.map(String.init) ?? "-") \(Int(Date().timeIntervalSince(began) * 1000)) ms")
  return color(picture, 0.5, 0.05)
}
