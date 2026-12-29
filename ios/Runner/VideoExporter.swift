import AVFoundation
import Flutter
import Photos

#if canImport(UIKit)
  import UIKit
#endif

/// Writes what VideoComposer makes to an MP4 and saves it to Photos.
final class VideoExporter {
  struct Job {
    let output: URL
    let spec: VideoComposer.Spec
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

  private static func parse(_ arguments: Any?) -> Job? {
    guard let a = arguments as? [String: Any], let output = a["output"] as? String, let spec = VideoComposer.parse(a)
    else { return nil }
    return Job(output: URL(fileURLWithPath: output), spec: spec)
  }

  static func makeSession(_ job: Job) async throws -> AVAssetExportSession {
    let made = try await VideoComposer.compose(job.spec, workFolder: job.output.deletingLastPathComponent())
    guard let session = AVAssetExportSession(asset: made.composition, presetName: AVAssetExportPresetHighestQuality)
    else { throw ExportError.noVideo }
    session.outputURL = job.output
    session.outputFileType = .mp4
    session.shouldOptimizeForNetworkUse = true
    session.videoComposition = made.video
    session.audioTimePitchAlgorithm = .spectral
    session.audioMix = made.mix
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
