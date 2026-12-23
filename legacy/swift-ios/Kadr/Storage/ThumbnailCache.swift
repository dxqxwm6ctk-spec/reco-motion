import UIKit
import AVFoundation

/// Makes and remembers small frames from video files for the timeline and project cards.
actor ThumbnailCache {
    static let shared = ThumbnailCache()

    private var images: [String: UIImage] = [:]
    private var generators: [String: AVAssetImageGenerator] = [:]

    func image(fileName: String, at seconds: Double, maxSize: CGSize = CGSize(width: 160, height: 160)) async -> UIImage? {
        let key = "\(fileName)@\(Int(seconds * 4))"
        if let cached = images[key] { return cached }

        let generator = generator(for: fileName, maxSize: maxSize)
        let time = CMTime(seconds: max(0, seconds), preferredTimescale: 600)
        guard let result = try? await generator.image(at: time) else { return nil }

        let image = UIImage(cgImage: result.image)
        images[key] = image
        return image
    }

    private func generator(for fileName: String, maxSize: CGSize) -> AVAssetImageGenerator {
        if let existing = generators[fileName] { return existing }
        let asset = AVURLAsset(url: MediaLibrary.url(for: fileName))
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = maxSize
        let tolerance = CMTime(seconds: 0.4, preferredTimescale: 600)
        generator.requestedTimeToleranceBefore = tolerance
        generator.requestedTimeToleranceAfter = tolerance
        generators[fileName] = generator
        return generator
    }
}
