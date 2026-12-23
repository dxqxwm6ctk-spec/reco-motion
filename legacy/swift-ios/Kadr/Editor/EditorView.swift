import SwiftUI
import UniformTypeIdentifiers

/// The main editor: preview on top, multi-track timeline in the middle, tools at the bottom.
struct EditorView: View {
    @EnvironmentObject private var store: ProjectStore
    @Environment(\.dismiss) private var dismiss
    @StateObject private var vm: EditorViewModel
    @State private var resolution = "1080p"

    init(project: Project) {
        _vm = StateObject(wrappedValue: EditorViewModel(project: project))
    }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            preview
            transportBar
            TimelineView(vm: vm)
                .frame(maxHeight: .infinity)
            EditorToolbar(vm: vm)
        }
        .background(Theme.bg)
        .task { await vm.rebuild() }
        .onDisappear {
            store.save(vm.project)
            vm.tearDown()
        }
        .fileImporter(isPresented: $vm.isImportingAudio, allowedContentTypes: [.audio]) { result in
            vm.handleAudioImport(result)
        }
        .sheet(item: $vm.editingText) { item in
            TextEditSheet(item: item) { updated in
                vm.updateText(updated)
            } onDelete: {
                vm.deleteText(item)
            }
            .presentationDetents([.height(260)])
        }
        .alert("Coming soon", isPresented: $vm.showComingSoon) {
            Button("OK", role: .cancel) {}
        }
    }

    // MARK: Top bar

    private var topBar: some View {
        HStack {
            Button {
                store.save(vm.project)
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(Theme.text)
                    .frame(width: 40, height: 40)
            }
            .accessibilityLabel(Text("Close"))

            Spacer()

            Menu {
                ForEach(["720p", "1080p", "2K", "4K"], id: \.self) { option in
                    Button(option) { resolution = option }
                }
            } label: {
                HStack(spacing: 4) {
                    Text(verbatim: resolution)
                    Image(systemName: "chevron.down").font(.system(size: 11, weight: .semibold))
                }
                .font(.system(size: 13))
                .foregroundStyle(Theme.text)
                .padding(.horizontal, 12)
                .frame(height: 32)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: 8))
            }

            Spacer()

            Button {
                vm.showComingSoon = true
            } label: {
                Text("Export")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Theme.onAccent)
                    .padding(.horizontal, 16)
                    .frame(height: 34)
                    .background(Theme.accent, in: RoundedRectangle(cornerRadius: 9))
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 50)
    }

    // MARK: Preview

    private var preview: some View {
        ZStack {
            Color.black
            PlayerPreview(player: vm.player)

            if vm.project.clips.isEmpty {
                Text("Add a video to start")
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
            }

            VStack {
                ForEach(vm.visibleTexts) { item in
                    Text(item.text)
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.6), radius: 3, y: 1)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)
                }
                Spacer()
                ForEach(vm.visibleCaptions) { item in
                    Text(item.text)
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.6), radius: 3, y: 1)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)
                }
            }
            .padding(.vertical, 28)
            .allowsHitTesting(false)
        }
        .frame(height: 330)
        .onTapGesture { vm.togglePlay() }
    }

    // MARK: Transport

    private var transportBar: some View {
        ZStack {
            HStack {
                HStack(spacing: 4) {
                    Text(verbatim: timecode(vm.currentTime))
                        .foregroundStyle(Theme.text)
                    Text(verbatim: "/ " + timecode(vm.duration))
                        .foregroundStyle(Theme.textSecondary)
                }
                .font(.system(size: 12).monospacedDigit())
                .environment(\.layoutDirection, .leftToRight)

                Spacer()

                IconButton(systemImage: "arrow.uturn.backward", label: "Undo", enabled: vm.canUndo) { vm.undo() }
                IconButton(systemImage: "arrow.uturn.forward", label: "Redo", enabled: vm.canRedo) { vm.redo() }
            }

            Button {
                vm.togglePlay()
            } label: {
                Image(systemName: vm.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 24))
                    .foregroundStyle(Theme.text)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel(vm.isPlaying ? Text("Pause") : Text("Play"))
        }
        .padding(.horizontal, 14)
        .frame(height: 48)
    }
}

/// Small sheet to edit or delete a text item.
struct TextEditSheet: View {
    @State var item: TextItem
    let onSave: (TextItem) -> Void
    let onDelete: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Button(role: .destructive) {
                    onDelete()
                    dismiss()
                } label: {
                    Image(systemName: "trash")
                }
                .accessibilityLabel(Text("Delete"))

                Spacer()
                Text("Text").font(.headline)
                Spacer()

                Button {
                    onSave(item)
                    dismiss()
                } label: {
                    Image(systemName: "checkmark").fontWeight(.semibold)
                }
                .accessibilityLabel(Text("Done"))
            }

            TextField("Text", text: $item.text, axis: .vertical)
                .font(.system(size: 18, weight: .semibold))
                .padding(12)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: 12))

            HStack {
                Text("Duration")
                    .foregroundStyle(Theme.textSecondary)
                Slider(value: $item.duration, in: 0.5...10, step: 0.5)
                Text(verbatim: String(format: "%.1fs", item.duration))
                    .font(.system(size: 13).monospacedDigit())
                    .frame(width: 44)
            }
            .font(.subheadline)
        }
        .padding(20)
        .presentationBackground(Theme.sheet)
    }
}
