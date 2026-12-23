import SwiftUI

/// Bottom tool bar. Shows clip tools while a clip is selected, otherwise the main tools.
struct EditorToolbar: View {
    @ObservedObject var vm: EditorViewModel

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 0) {
                if vm.selectedClip != nil {
                    Button {
                        vm.selectedClipID = nil
                    } label: {
                        Image(systemName: "chevron.backward")
                            .font(.system(size: 18, weight: .medium))
                            .foregroundStyle(Theme.text)
                            .frame(width: 44, height: 52)
                    }
                    .accessibilityLabel(Text("Back to tools"))

                    Rectangle().fill(Theme.line).frame(width: 1, height: 36)

                    ToolButton(title: "Split", systemImage: "square.split.2x1") { vm.splitAtPlayhead() }
                    ToolButton(title: "Speed", systemImage: "speedometer") { vm.showComingSoon = true }
                    ToolButton(title: "Auto cut", systemImage: "wand.and.stars", tint: Theme.accent) { vm.showComingSoon = true }
                    ToolButton(title: "Beat sync", systemImage: "metronome") { vm.showComingSoon = true }
                    ToolButton(title: "Animate", systemImage: "arrow.right.to.line") { vm.showComingSoon = true }
                    ToolButton(title: "Delete", systemImage: "trash") { vm.deleteSelectedClip() }
                } else {
                    ToolButton(title: "Edit", systemImage: "scissors") { vm.selectClipUnderPlayhead() }
                    ToolButton(title: "Split", systemImage: "square.split.2x1") { vm.splitAtPlayhead() }
                    ToolButton(title: "Music", systemImage: "music.note") { vm.requestAudio(.music) }
                    ToolButton(title: "Voiceover", systemImage: "mic") { vm.requestAudio(.voiceover) }
                    ToolButton(title: "Text", systemImage: "textformat") { vm.addText() }
                    ToolButton(title: "Captions", systemImage: "captions.bubble", tint: Theme.accent) { vm.showComingSoon = true }
                    ToolButton(title: "Effects", systemImage: "sparkles") { vm.showComingSoon = true }
                    ToolButton(title: "Filters", systemImage: "camera.filters") { vm.showComingSoon = true }
                }
            }
            .padding(.horizontal, 6)
        }
        .frame(height: 74)
        .background(Theme.bg)
        .overlay(alignment: .top) {
            Rectangle().fill(Theme.line).frame(height: 1)
        }
    }
}
