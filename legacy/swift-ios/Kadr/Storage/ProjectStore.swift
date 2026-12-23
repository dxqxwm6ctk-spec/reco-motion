import Foundation
import AVFoundation

/// Keeps the list of projects and saves it to Documents/projects.json.
@MainActor
final class ProjectStore: ObservableObject {
    @Published private(set) var projects: [Project] = []

    private let fileURL = URL.documentsDirectory.appending(path: "projects.json")

    init() {
        load()
    }

    func load() {
        guard
            let data = try? Data(contentsOf: fileURL),
            let list = try? JSONDecoder().decode([Project].self, from: data)
        else { return }
        projects = list.sorted { $0.updatedAt > $1.updatedAt }
    }

    func save(_ project: Project) {
        var updated = project
        updated.updatedAt = Date()
        if let index = projects.firstIndex(where: { $0.id == updated.id }) {
            projects[index] = updated
        } else {
            projects.insert(updated, at: 0)
        }
        projects.sort { $0.updatedAt > $1.updatedAt }
        persist()
    }

    func delete(_ project: Project) {
        projects.removeAll { $0.id == project.id }
        project.clips.forEach { MediaLibrary.delete($0.fileName) }
        project.audio.forEach { MediaLibrary.delete($0.fileName) }
        persist()
    }

    /// Builds a new project from imported video files and saves it.
    func createProject(fileNames: [String]) async -> Project {
        var clips: [VideoClip] = []
        for name in fileNames {
            let asset = AVURLAsset(url: MediaLibrary.url(for: name))
            let seconds = (try? await asset.load(.duration))?.seconds ?? 0
            if seconds.isFinite, seconds > 0 {
                clips.append(VideoClip(fileName: name, sourceStart: 0, sourceEnd: seconds))
            }
        }
        let number = projects.count + 1
        let project = Project(name: String(localized: "Project") + " \(number)", clips: clips)
        save(project)
        return project
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(projects) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }
}
