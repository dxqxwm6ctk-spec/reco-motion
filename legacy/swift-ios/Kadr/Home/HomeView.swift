import SwiftUI
import PhotosUI

struct HomeView: View {
    @EnvironmentObject private var store: ProjectStore

    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var isImporting = false
    @State private var openProject: Project?
    @State private var showComingSoon = false

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 3)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header
                newProjectButton
                quickTools
                projectsSection
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .background(Theme.bg)
        .overlay {
            if isImporting {
                ZStack {
                    Color.black.opacity(0.55).ignoresSafeArea()
                    VStack(spacing: 12) {
                        ProgressView().tint(Theme.accent)
                        Text("Importing videos…")
                            .font(.subheadline)
                            .foregroundStyle(Theme.text)
                    }
                    .padding(24)
                    .background(Theme.surface, in: RoundedRectangle(cornerRadius: 18))
                }
            }
        }
        .onChange(of: pickerItems) { _, items in
            guard !items.isEmpty else { return }
            Task { await importVideos(items) }
        }
        .fullScreenCover(item: $openProject) { project in
            EditorView(project: project)
                .environmentObject(store)
        }
        .alert("Coming soon", isPresented: $showComingSoon) {
            Button("OK", role: .cancel) {}
        }
    }

    // MARK: Sections

    private var header: some View {
        HStack {
            HStack(spacing: 8) {
                LogoMark(size: 32)
                Text("Kadr")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(Theme.text)
            }
            Spacer()
            Text("PRO")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Theme.onAccent)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Theme.accent, in: Capsule())
            IconButton(systemImage: "gearshape", label: "Settings") { showComingSoon = true }
        }
        .padding(.top, 8)
    }

    private var newProjectButton: some View {
        PhotosPicker(
            selection: $pickerItems,
            maxSelectionCount: 30,
            selectionBehavior: .ordered,
            matching: .videos,
            photoLibrary: .shared()
        ) {
            VStack(spacing: 10) {
                Image(systemName: "plus")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(Theme.onAccent)
                    .frame(width: 48, height: 48)
                    .background(Theme.accent, in: Circle())
                Text("New project")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.text)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 120)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private var quickTools: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                ToolButton(title: "Auto cut", systemImage: "scissors", tint: Theme.accent, boxed: true) { showComingSoon = true }
                ToolButton(title: "Auto captions", systemImage: "captions.bubble", tint: Theme.accent, boxed: true) { showComingSoon = true }
                ToolButton(title: "Text to video", systemImage: "text.below.photo", tint: Theme.accent, boxed: true) { showComingSoon = true }
                ToolButton(title: "Beat sync", systemImage: "metronome", tint: Theme.accent, boxed: true) { showComingSoon = true }
                ToolButton(title: "Remove BG", systemImage: "person.crop.rectangle", tint: Theme.accent, boxed: true) { showComingSoon = true }
                ToolButton(title: "Clean audio", systemImage: "waveform", tint: Theme.accent, boxed: true) { showComingSoon = true }
            }
        }
        .scrollClipDisabled()
    }

    private var projectsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 4) {
                Text("Projects")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Theme.text)
                Text("(\(store.projects.count))")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.textSecondary)
            }

            if store.projects.isEmpty {
                Text("Your projects will appear here.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
                    .frame(maxWidth: .infinity, minHeight: 120)
            } else {
                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(store.projects) { project in
                        ProjectCard(project: project)
                            .onTapGesture { openProject = project }
                            .contextMenu {
                                Button(role: .destructive) {
                                    store.delete(project)
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                    }
                }
            }
        }
    }

    // MARK: Import

    private func importVideos(_ items: [PhotosPickerItem]) async {
        isImporting = true
        var names: [String] = []
        for item in items {
            if let movie = try? await item.loadTransferable(type: PickedMovie.self) {
                names.append(movie.fileName)
            }
        }
        pickerItems = []
        if names.isEmpty {
            isImporting = false
            return
        }
        let project = await store.createProject(fileNames: names)
        isImporting = false
        openProject = project
    }
}

struct ProjectCard: View {
    let project: Project
    @State private var thumbnail: UIImage?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack(alignment: .bottomLeading) {
                Rectangle()
                    .fill(Theme.surface)
                    .overlay {
                        if let thumbnail {
                            Image(uiImage: thumbnail)
                                .resizable()
                                .scaledToFill()
                        }
                    }
                    .clipped()

                Text(timecode(project.duration))
                    .font(.system(size: 10).monospacedDigit())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(.black.opacity(0.7), in: RoundedRectangle(cornerRadius: 5))
                    .padding(6)
                    .environment(\.layoutDirection, .leftToRight)
            }
            .frame(height: 138)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

            Text(project.name)
                .font(.system(size: 12))
                .foregroundStyle(Theme.text)
                .lineLimit(1)
        }
        .contentShape(Rectangle())
        .task(id: project.clips.first?.fileName) {
            guard let first = project.clips.first else { return }
            thumbnail = await ThumbnailCache.shared.image(
                fileName: first.fileName,
                at: first.sourceStart + 0.5,
                maxSize: CGSize(width: 240, height: 240)
            )
        }
    }
}
