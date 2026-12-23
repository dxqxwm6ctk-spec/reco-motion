import Foundation
import CoreTransferable
import UniformTypeIdentifiers

/// Files the user imports are copied into Documents/Media.
/// Projects only store the file name, because the app's folder path can change.
enum MediaLibrary {
    static var mediaDirectory: URL {
        let url = URL.documentsDirectory.appending(path: "Media", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static func url(for fileName: String) -> URL {
        mediaDirectory.appending(path: fileName)
    }

    /// Copies a file into the media folder and returns its new file name.
    static func importFile(from source: URL) throws -> String {
        let ext = source.pathExtension.isEmpty ? "mov" : source.pathExtension
        let name = UUID().uuidString + "." + ext
        try FileManager.default.copyItem(at: source, to: url(for: name))
        return name
    }

    static func delete(_ fileName: String) {
        try? FileManager.default.removeItem(at: url(for: fileName))
    }
}

/// A video picked from Photos, already copied into the media folder.
struct PickedMovie: Transferable {
    let fileName: String

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(contentType: .movie) { movie in
            SentTransferredFile(MediaLibrary.url(for: movie.fileName))
        } importing: { received in
            let name = try MediaLibrary.importFile(from: received.file)
            return PickedMovie(fileName: name)
        }
    }
}
